import "@fontsource-variable/fraunces";
import "@fontsource-variable/archivo";
import "./styles.css";
import { Ai2048 } from "./wasm/ai2048";
import { Game, type Turn } from "./game/game";
import { AIController, type PositionAnalysis } from "./game/ai-controller";
import { DIRS, DIR_NAME, type Dir } from "./game/board";
import { loadSettings, saveSettings, SPEEDS, SPEED_LABEL, type Speed } from "./game/settings";
import { BoardView } from "./ui/board-view";
import * as icon from "./ui/icons";

const $ = <T extends HTMLElement = HTMLElement>(id: string): T => {
  const el = document.getElementById(id);
  if (!el) throw new Error(`missing #${id}`);
  return el as T;
};
const fmt = (n: number) => Math.round(n).toLocaleString("en-US");
const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)");
/** Slide length per pace; manual moves use the "normal" length. */
const SLIDE_MS: Record<Speed, number> = { slow: 170, normal: 120, fast: 75, turbo: 0 };

function fmtTime(sec: number): string {
  const s = Math.floor(sec);
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const ss = String(s % 60).padStart(2, "0");
  return h ? `${h}:${String(m).padStart(2, "0")}:${ss}` : `${m}:${ss}`;
}

/** Bar length for a move `gap` (fraction below the best) on a log scale: 0.01% → long, 100% → a stub. */
function inlayLength(gap: number): number {
  const l = Math.log10(Math.min(1, Math.max(gap, 1e-4))); // -4 .. 0
  return 0.94 - ((l + 4) / 4) * 0.88;
}

function fmtGap(gap: number): string {
  const pct = gap * 100;
  if (pct < 0.01) return "<0.01%";
  return `−${pct < 1 ? pct.toFixed(2) : pct < 10 ? pct.toFixed(1) : pct.toFixed(0)}%`;
}

// ---------------------------------------------------------------- fatal state

function showFatal(title: string, text: string): void {
  $("veil-title").textContent = title;
  $("veil-text").textContent = text;
  $("veil-actions").hidden = false;
  $("veil-new").hidden = true;
  $("veil-reload").hidden = false;
  $("veil-reload").addEventListener("click", () => location.reload());
  $("board").dataset.loading = "false";
  $("board").dataset.veil = "error";
  $("engine-state").textContent = "Unavailable";
  $("live").textContent = `${title} ${text}`;
}

// ----------------------------------------------------------------------- main

async function main(): Promise<void> {
  // Static icons.
  document.querySelectorAll<HTMLElement>("[data-icon]").forEach((el) => {
    const name = el.dataset.icon as "step" | "hint" | "restart" | "github";
    el.innerHTML = icon[name]();
  });
  $("play-icon").innerHTML = icon.play();

  let wasm: Ai2048;
  try {
    wasm = await Ai2048.load();
  } catch (err) {
    console.error(err);
    showFatal("The game could not load.", "This page needs WebAssembly. Reload it, or open it in a current version of Chrome, Edge, Firefox or Safari.");
    return;
  }
  if (import.meta.env.DEV) {
    const { runSelfTest } = await import("./selftest");
    const r = runSelfTest(wasm);
    console.log(r.summary, r.failures);
  }

  const settings = loadSettings();
  const game = new Game(wasm);
  const boardView = new BoardView($("wells"), $("tiles"));
  const boardEl = $("board");
  const caseEl = $("case");

  // ------------------------------------------------------------ live region
  let lastSpoken = "";
  let lastSpokenAt = 0;
  function announce(msg: string): void {
    const now = performance.now();
    if (msg === lastSpoken && now - lastSpokenAt < 1500) return;
    lastSpoken = msg;
    lastSpokenAt = now;
    const live = $("live");
    live.textContent = "";
    window.setTimeout(() => (live.textContent = msg), 40);
  }

  // ---------------------------------------------------------------- engine
  const ai = new AIController(game, settings, {
    onChange: () => scheduleRender(),
    onAnalysis: (a) => renderRead(a, "next"),
    onTurn: (turn) => afterTurn(turn),
  });

  /** Turbo redraws without motion; reduced motion keeps cubes in place and fades in what is new. */
  function setMotion(by: "you" | "ai"): void {
    const ms = by === "ai" ? SLIDE_MS[settings.speed] : SLIDE_MS.normal;
    boardView.motion = ms === 0 ? "none" : reducedMotion.matches ? "fade" : "slide";
    boardView.duration = boardView.motion === "slide" ? ms : 0;
    boardEl.style.setProperty("--slide", `${boardView.duration}ms`);
  }

  let boardDirty = false;
  function afterTurn(turn: Turn): void {
    setMotion(turn.by);
    if (boardView.motion === "none") {
      boardDirty = true; // no motion: redraw once per frame, however many moves were played
    } else if (boardDirty) {
      boardDirty = false; // tiles on screen are behind the game: catch up without motion
      boardView.reset(game.tiles);
    } else {
      boardView.play(turn, game.tiles);
    }
    if (game.justWon) {
      showBanner("2048 reached. The game goes on.");
      announce("2048 reached. The game goes on.");
    }
    if (game.over) announce(`No moves left. Final score ${fmt(game.score)}.`);
    scheduleRender();
  }

  // The banner arrives from the top edge and leaves by it (styles.css, .banner).
  const banner = $("banner");
  let bannerTimer = 0;
  function showBanner(text: string): void {
    window.clearTimeout(bannerTimer);
    banner.classList.remove("banner--leaving");
    banner.textContent = text;
    banner.hidden = false;
    bannerTimer = window.setTimeout(() => {
      banner.classList.add("banner--leaving");
      bannerTimer = window.setTimeout(hideBanner, 160);
    }, 5000);
  }
  function hideBanner(): void {
    window.clearTimeout(bannerTimer);
    banner.hidden = true;
    banner.classList.remove("banner--leaving");
  }

  // A blocked move: the board leans toward it (or, with reduced motion, that
  // edge shows once in brass). Not for a held key, and under three times a
  // second, so it never becomes a shake or a flicker.
  let nudgedAt = -Infinity;
  function nudge(dir: Dir): void {
    const now = performance.now();
    if (now - nudgedAt < 340) return;
    nudgedAt = now;
    boardEl.classList.remove("board--nudge");
    void boardEl.offsetWidth; // restart the animation
    boardEl.dataset.nudge = String(dir);
    boardEl.classList.add("board--nudge");
  }

  function playManual(dir: Dir, held = false): void {
    if (game.over) return;
    if (ai.running) {
      ai.stop();
      announce("Paused. Your move.");
    }
    if (!game.isLegal(dir)) {
      if (!held) nudge(dir);
      return;
    }
    const turn = game.move(dir, "you");
    if (!turn) return;
    afterTurn(turn);
    ai.refresh();
  }

  function newGame(): void {
    game.newGame();
    boardDirty = false;
    setMotion("you");
    boardView.reset(game.tiles, true);
    hideBanner();
    ai.refresh();
    announce("New game.");
    if (document.activeElement && $("veil").contains(document.activeElement)) $("play").focus();
  }

  // ------------------------------------------------------------------ points
  const pointsEl = $("points");
  const pointButtons: HTMLButtonElement[] = [];
  for (const d of DIRS) {
    const li = document.createElement("li");
    li.className = "point";
    li.dataset.dir = String(d);
    li.innerHTML = `
      <button type="button" class="point__btn">
        <span class="point__rank" aria-hidden="true"></span>
        <span class="point__dir">${icon.arrow(d, "icon point__arrow")}<span class="sr-only">Move </span><span class="point__name">${DIR_NAME[d]}</span></span>
        <span class="point__track" aria-hidden="true"><span class="point__inlay"></span></span>
        <span class="point__value"></span><span class="sr-only point__spoken"></span>
      </button>`;
    const btn = li.querySelector("button") as HTMLButtonElement;
    btn.addEventListener("click", () => playManual(d));
    pointButtons.push(btn);
    pointsEl.appendChild(li);
  }

  let shownBoard: bigint | null = null;
  function renderRead(a: PositionAnalysis | null, mode: "next" | "last" | "none"): void {
    const items = pointsEl.children as HTMLCollectionOf<HTMLElement>;
    const legal = DIRS.map((d) => game.isLegal(d));
    const show = a !== null && mode !== "none";
    $("read").dataset.mode = mode;
    $("read-for").textContent =
      mode === "last"
        ? "For the move just played"
        : mode === "next"
          ? "For the position on the board"
          : game.over
            ? "No moves left"
            : !ai.ready
              ? ""
              : settings.showAnalysis || ai.running
                ? "Searching…"
                : "Ranking is off";

    let ranked: Dir[] = [];
    let best = -1;
    if (show) {
      ranked = DIRS.filter((d) => a.depths[d] > 0).sort((x, y) => a.scores[y] - a.scores[x]);
      best = a.best;
    }
    const top = show && ranked.length ? a.scores[ranked[0]] : 0;
    for (const d of DIRS) {
      const li = items[d];
      const btn = pointButtons[d];
      const isLegalNow = mode === "last" ? show && a.depths[d] > 0 : legal[d];
      const rank = ranked.indexOf(d);
      li.dataset.state = !isLegalNow ? "illegal" : show && d === best ? "best" : show ? "ranked" : "idle";
      li.dataset.hint = String(ai.hint === d);
      (li.querySelector(".point__rank") as HTMLElement).textContent = show && rank >= 0 ? String(rank + 1) : "";
      const inlay = li.querySelector(".point__inlay") as HTMLElement;
      const value = li.querySelector(".point__value") as HTMLElement;
      let spoken: string;
      if (show && rank >= 0) {
        const gap = top > 0 ? Math.max(0, 1 - a.scores[d] / top) : 0;
        inlay.style.setProperty("--len", String(d === best ? 1 : inlayLength(gap)));
        value.textContent = d === best ? "best" : fmtGap(gap);
        spoken = d === best ? ", the engine's choice" : `, ranked ${rank + 1} of ${ranked.length}`;
      } else {
        inlay.style.setProperty("--len", "0");
        value.textContent = isLegalNow ? "" : "blocked";
        spoken = "";
      }
      btn.disabled = !legal[d] || game.over || mode === "last";
      (li.querySelector(".point__spoken") as HTMLElement).textContent = spoken;
    }

    const summary = $("read-summary");
    if (show && ranked.length) {
      const depth = Math.max(...ranked.map((d) => a.depths[d]));
      const margin = ranked.length > 1 && top > 0 ? 1 - a.scores[ranked[1]] / top : null;
      const call =
        margin === null ? "Only one move is open." : margin < 0.001 ? "A close call." : margin < 0.01 ? "A clear preference." : "A decisive choice.";
      summary.textContent = `${call} Searched ${depth} ${depth === 1 ? "move" : "moves"} ahead, ${fmt(a.states)} positions in ${a.ms < 1 ? "under 1" : a.ms < 10 ? a.ms.toFixed(1) : fmt(a.ms)} ms.`;
    } else if (!settings.showAnalysis && !ai.running && ai.ready && !game.over) {
      summary.textContent = "Ranking is off while you play. Hint still asks the engine.";
    } else {
      summary.textContent = "";
    }
    shownBoard = show ? a.board : null;
  }

  // ------------------------------------------------------------------- dials
  const speedEl = $("speed");
  for (const s of SPEEDS) {
    const b = document.createElement("button");
    b.type = "button";
    b.className = "chip";
    b.textContent = SPEED_LABEL[s];
    b.dataset.value = s;
    b.addEventListener("click", () => {
      settings.speed = s;
      saveSettings(settings);
      scheduleRender();
    });
    speedEl.appendChild(b);
  }
  const depthEl = $("depth");
  for (const d of [1, 2, 3] as const) {
    const b = document.createElement("button");
    b.type = "button";
    b.className = "cube";
    b.textContent = String(d);
    b.dataset.value = String(d);
    b.setAttribute("aria-label", `Depth ${d}${d === 1 ? ", fastest" : d === 3 ? ", strongest" : ""}`);
    b.addEventListener("click", () => {
      settings.depth = d;
      saveSettings(settings);
      ai.setDepth(d);
      announce(`Search depth ${d}.`);
    });
    depthEl.appendChild(b);
  }
  function syncDial(el: HTMLElement, value: string): void {
    el.querySelectorAll<HTMLButtonElement>("button").forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.value === value)));
  }

  // -------------------------------------------------------------- settings
  const optAnalysis = $<HTMLInputElement>("opt-analysis");
  const optKeys = $<HTMLInputElement>("opt-keys");
  optAnalysis.checked = settings.showAnalysis;
  optKeys.checked = settings.letterShortcuts;
  optAnalysis.addEventListener("change", () => {
    settings.showAnalysis = optAnalysis.checked;
    saveSettings(settings);
    ai.refresh();
  });
  optKeys.addEventListener("change", () => {
    settings.letterShortcuts = optKeys.checked;
    saveSettings(settings);
    scheduleRender();
  });
  let resetArmed = 0;
  $("reset-best").addEventListener("click", () => {
    const btn = $("reset-best");
    if (!resetArmed) {
      btn.textContent = "Confirm: reset best score";
      $("reset-note").textContent = `Best is ${fmt(game.best)}. Press again to reset.`;
      resetArmed = window.setTimeout(() => {
        resetArmed = 0;
        btn.textContent = "Reset best score";
        $("reset-note").textContent = "";
      }, 5000);
      return;
    }
    window.clearTimeout(resetArmed);
    resetArmed = 0;
    game.resetBest();
    btn.textContent = "Reset best score";
    $("reset-note").textContent = "Best score reset.";
    scheduleRender();
  });

  // ---------------------------------------------------------------- actions
  $("play").addEventListener("click", () => {
    ai.toggle();
    announce(ai.running ? `Engine playing at ${SPEED_LABEL[settings.speed].toLowerCase()} speed.` : "Paused.");
  });
  $("step").addEventListener("click", () => void ai.step());
  $("hint").addEventListener("click", () => {
    void ai.requestHint().then(() => {
      if (ai.hint !== null) announce(`The engine would move ${DIR_NAME[ai.hint].toLowerCase()}.`);
    });
  });
  $("new").addEventListener("click", newGame);
  $("veil-new").addEventListener("click", newGame);

  // ------------------------------------------------------------------ input
  const KEY_DIR: Record<string, Dir> = { ArrowUp: 0, ArrowRight: 1, ArrowDown: 2, ArrowLeft: 3 };
  window.addEventListener("keydown", (e) => {
    if (e.defaultPrevented || e.ctrlKey || e.metaKey || e.altKey) return;
    const target = e.target as HTMLElement | null;
    const typing = !!target && (target.isContentEditable || /^(INPUT|TEXTAREA|SELECT)$/.test(target.tagName) && (target as HTMLInputElement).type !== "checkbox");
    if (typing) return;
    if (e.key in KEY_DIR) {
      e.preventDefault();
      if (!e.repeat || !ai.running) playManual(KEY_DIR[e.key], e.repeat);
      return;
    }
    if (!settings.letterShortcuts || e.repeat) return;
    const onControl = !!target && !!target.closest("button, summary, a, input, label");
    switch (e.key) {
      case " ":
        if (onControl) return; // Space activates the focused control instead
        e.preventDefault();
        $("play").click();
        break;
      case "s":
      case "S":
        void ai.step();
        break;
      case "h":
      case "H":
        $("hint").click();
        break;
      case "n":
      case "N":
        newGame();
        break;
      case "+":
      case "=":
        cycleSpeed(1);
        break;
      case "-":
      case "_":
        cycleSpeed(-1);
        break;
    }
  });
  function cycleSpeed(delta: number): void {
    const i = SPEEDS.indexOf(settings.speed);
    settings.speed = SPEEDS[Math.max(0, Math.min(SPEEDS.length - 1, i + delta))];
    saveSettings(settings);
    announce(`Speed ${SPEED_LABEL[settings.speed].toLowerCase()}.`);
    scheduleRender();
  }

  // Swipe: one pointer, dominant axis, at least 24 px.
  let start: { x: number; y: number; id: number } | null = null;
  boardEl.addEventListener("pointerdown", (e) => {
    if (e.button !== 0 || (e.target as HTMLElement).closest("button")) return;
    start = { x: e.clientX, y: e.clientY, id: e.pointerId };
  });
  const endSwipe = (e: PointerEvent) => {
    if (!start || e.pointerId !== start.id) return;
    const dx = e.clientX - start.x;
    const dy = e.clientY - start.y;
    start = null;
    if (Math.max(Math.abs(dx), Math.abs(dy)) < 24) return;
    playManual(Math.abs(dx) > Math.abs(dy) ? (dx > 0 ? 1 : 3) : dy > 0 ? 2 : 0);
  };
  boardEl.addEventListener("pointerup", endSwipe);
  boardEl.addEventListener("pointercancel", () => (start = null));

  // ----------------------------------------------------------------- render
  let renderQueued = false;
  function scheduleRender(): void {
    if (renderQueued) return;
    renderQueued = true;
    requestAnimationFrame(() => {
      renderQueued = false;
      render();
    });
  }

  let veilWasOver = false;
  function render(): void {
    if (boardDirty) {
      boardDirty = false;
      boardView.reset(game.tiles);
    }
    $("score").textContent = fmt(game.score);
    $("best").textContent = fmt(game.best);
    $("moves").textContent = fmt(game.moves);
    $("top-tile").textContent = fmt(game.maxTile);
    boardEl.dataset.loading = "false";
    caseEl.dataset.running = String(ai.running);

    // Engine state line.
    let state: string;
    if (ai.status === "loading") state = "Loading the search…";
    else if (ai.status === "error") state = "Unavailable";
    else if (game.over) state = "Game over";
    else if (ai.running) state = `Playing · ${SPEED_LABEL[settings.speed]}`;
    else if (ai.thinking) state = "Searching…";
    else state = game.moves === 0 ? "Ready" : "Paused";
    $("engine-state").textContent = state;
    $("engine-state").dataset.state = ai.status === "error" ? "error" : ai.running ? "running" : "idle";

    // Actions.
    const play = $<HTMLButtonElement>("play");
    play.disabled = !ai.ready || game.over;
    play.setAttribute("aria-pressed", String(ai.running));
    $("play-label").textContent = ai.running ? "Pause" : "Play";
    $("play-icon").innerHTML = ai.running ? icon.pause() : icon.play();
    $<HTMLButtonElement>("step").disabled = !ai.ready || ai.running || game.over;
    $<HTMLButtonElement>("hint").disabled = !ai.ready || ai.running || game.over;

    // The read: the current position when known, else the search behind the last AI move.
    if (ai.status === "error") {
      renderRead(null, "none");
      $("read-summary").textContent = `The engine could not start (${ai.error}). You can still play by hand.`;
    } else if (ai.current && ai.current.board === game.board) {
      renderRead(ai.current, "next");
    } else if (ai.running && ai.latest) {
      if (shownBoard !== ai.latest.board) renderRead(ai.latest, "last");
    } else {
      renderRead(null, "none");
    }

    // Hint arrow on the board.
    const hintEl = $("board-hint");
    if (ai.hint !== null && !ai.running) {
      const dir = String(ai.hint);
      if (hintEl.dataset.dir !== dir || !hintEl.firstChild) {
        hintEl.innerHTML = icon.arrow(ai.hint, "icon board__hint-arrow");
        hintEl.dataset.dir = dir;
        // Start from this direction's offset, not the last one's.
        if (hintEl.dataset.on !== "true") void getComputedStyle(hintEl).translate;
      }
      hintEl.dataset.on = "true";
    } else {
      hintEl.dataset.on = "false";
    }

    syncDial(speedEl, settings.speed);
    syncDial(depthEl, String(settings.depth));
    $("keys-line").textContent = settings.letterShortcuts
      ? "Arrows move · Space plays or pauses · S steps · H hints · N starts a new game"
      : "Arrows move. Single-key shortcuts are off.";

    // Game-over veil.
    if (game.over) {
      boardEl.dataset.veil = "over";
      $("veil-title").textContent = "No moves left";
      $("veil-text").textContent = `Final score ${fmt(game.score)}${game.score >= game.best && game.score > 0 ? ", a new best" : ""}.`;
      const stats = $("veil-stats");
      stats.hidden = false;
      stats.innerHTML = [
        ["Top tile", fmt(game.maxTile)],
        ["Moves", fmt(game.moves)],
        ["Time", fmtTime(game.elapsedSeconds)],
      ]
        .map(([k, v]) => `<div><dt>${k}</dt><dd>${v}</dd></div>`)
        .join("");
      $("veil-actions").hidden = false;
      $("veil-new").hidden = false;
      if (!veilWasOver) {
        veilWasOver = true;
        const active = document.activeElement;
        if (!active || active === document.body || !$("engine").contains(active) || (active as HTMLButtonElement).disabled) $("veil-new").focus();
      }
    } else {
      boardEl.dataset.veil = "none";
      veilWasOver = false;
    }
  }

  // ------------------------------------------------------------------ start
  boardView.reset(game.tiles);
  $("play-hint").textContent = window.matchMedia("(pointer: coarse)").matches
    ? "Swipe on the board, or tap a move in the list."
    : "Arrow keys move. Or click a move in the list.";
  render();
  if (game.moves > 0 && !game.over) announce(`Game resumed at ${fmt(game.score)} points.`);
}

void main();
