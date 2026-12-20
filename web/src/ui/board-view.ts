// The board: 16 felt wells (the accessible grid) under a layer of tiles that
// slide, merge and appear. Tiles are positioned with CSS variables, so a move
// is a change of --r/--c and the stylesheet owns the motion.
import { SIZE, type Tile } from "../game/board";
import type { Turn } from "../game/game";

/**
 * How a turn is drawn. "slide": cubes travel, merge and are set down.
 * "fade" (reduced motion): cubes jump to their cells and what is new fades in.
 * "none" (turbo): the board is redrawn without motion.
 */
export type BoardMotion = "slide" | "fade" | "none";

/** Gap between cubes set down at the start of a game, in ms. */
const ENTER_STAGGER = 40;
/** How long a fade-in takes; matches --t-state in styles.css. */
const FADE_MS = 180;

export class BoardView {
  private wells: HTMLElement[] = [];
  private tiles = new Map<number, HTMLElement>();
  private leaving = new Set<HTMLElement>();
  /** Tiles added by the last turn whose entrance may still be playing. */
  private entering = new Set<HTMLElement>();
  motion: BoardMotion = "slide";
  /** Slide duration in ms for the "slide" motion. */
  duration = 120;

  constructor(wellsEl: HTMLElement, private readonly tilesEl: HTMLElement) {
    // A resize (a phone turned, a window dragged) is not a move. Tile positions
    // are in board units, so a new board size would start a slide; turning the
    // transition off for that frame cancels it before it is painted.
    const board = tilesEl.parentElement;
    if (board && "ResizeObserver" in window) {
      let settle = 0;
      new ResizeObserver(() => {
        board.classList.add("board--resizing");
        cancelAnimationFrame(settle);
        settle = requestAnimationFrame(() => {
          settle = requestAnimationFrame(() => board.classList.remove("board--resizing"));
        });
      }).observe(board);
    }
    for (let r = 0; r < SIZE; r++) {
      const row = document.createElement("div");
      row.className = "board__row";
      row.setAttribute("role", "row");
      for (let c = 0; c < SIZE; c++) {
        const w = document.createElement("div");
        w.className = "well";
        w.setAttribute("role", "gridcell");
        row.appendChild(w);
        this.wells.push(w);
      }
      wellsEl.appendChild(row);
    }
  }

  /**
   * Replaces every tile (new game, restore, resync). With `enter`, the cubes
   * are set down one after another instead of appearing at once.
   */
  reset(tiles: Tile[], enter = false): void {
    this.tilesEl.replaceChildren();
    this.tiles.clear();
    this.leaving.clear();
    this.entering.clear();
    const animate = enter && this.motion !== "none";
    tiles.forEach((t, i) => {
      const el = this.add(t, animate ? "tile--new" : "");
      if (animate) el.style.setProperty("--enter", `${i * ENTER_STAGGER}ms`);
    });
    this.label(tiles);
  }

  /** Draws one turn: slides, merges, then the spawned tile. */
  play(turn: Turn, tiles: Tile[]): void {
    if (turn.resynced || this.motion === "none") {
      this.reset(tiles);
      return;
    }
    // A move made before the last one finished: cubes still arriving land now,
    // so none travels while invisible. Cubes still sliding are retargeted by
    // their transition from where they are.
    for (const el of this.entering) {
      for (const a of el.getAnimations({ subtree: true })) a.finish();
    }
    this.entering.clear();
    for (const el of this.leaving) el.remove();
    this.leaving.clear();

    for (const t of turn.slide.travel) {
      const el = this.tiles.get(t.id);
      if (el) place(el, t.row, t.col);
    }
    // The merged cube is drawn over the two that met. They go when its
    // entrance ends, on the same clock as the CSS (a timer would drift from it),
    // with a fallback in case the animation never runs.
    for (const m of turn.slide.merges) {
      const absorbed: HTMLElement[] = [];
      for (const id of m.from) {
        const el = this.tiles.get(id);
        if (!el) continue;
        this.tiles.delete(id);
        el.classList.add("tile--absorbed");
        this.leaving.add(el);
        absorbed.push(el);
      }
      const merged = this.add(m.tile, "tile--merged");
      this.entering.add(merged);
      const drop = () => {
        for (const el of absorbed) {
          el.remove();
          this.leaving.delete(el);
        }
      };
      merged.addEventListener("animationend", drop, { once: true });
      window.setTimeout(drop, this.duration + FADE_MS + 600);
    }
    if (turn.spawned) this.entering.add(this.add(turn.spawned, "tile--new"));
    this.label(tiles);
  }

  private add(t: Tile, cls: string): HTMLElement {
    const el = document.createElement("div");
    el.className = `tile ${cls}`.trim();
    el.dataset.v = String(Math.min(t.value, 65536));
    el.dataset.digits = String(String(t.value).length);
    el.textContent = String(t.value);
    place(el, t.row, t.col);
    this.tilesEl.appendChild(el);
    this.tiles.set(t.id, el);
    return el;
  }

  /** Keeps the accessible grid in step with the tiles. */
  private label(tiles: Tile[]): void {
    const values = new Array<number>(SIZE * SIZE).fill(0);
    for (const t of tiles) values[t.row * SIZE + t.col] = t.value;
    values.forEach((v, i) => {
      const r = Math.floor(i / SIZE) + 1;
      const c = (i % SIZE) + 1;
      this.wells[i].setAttribute("aria-label", `Row ${r}, column ${c}: ${v || "empty"}`);
    });
  }
}

function place(el: HTMLElement, row: number, col: number): void {
  el.style.setProperty("--r", String(row));
  el.style.setProperty("--c", String(col));
}
