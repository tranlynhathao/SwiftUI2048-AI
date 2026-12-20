// Drives the AI: owns the search worker, keeps one analysis per position, runs
// autoplay at the chosen pace, gives hints, and never plays two moves at once.
import type { Analysis } from "../wasm/ai2048";
import type { WorkerIn, WorkerOut } from "../wasm/ai2048.worker";
import type { Dir } from "./board";
import type { Game, Turn } from "./game";
import { SPEED_DELAY_MS, type Settings } from "./settings";

export type EngineStatus = "loading" | "ready" | "error";

export interface PositionAnalysis extends Analysis {
  board: bigint;
  depth: number;
}

export interface Hooks {
  /** Something the view shows changed (status, thinking, analysis, running). */
  onChange(): void;
  /** A search finished for the position about to be played (autoplay and Step). */
  onAnalysis(a: PositionAnalysis): void;
  /** The AI played a turn; the view animates it. */
  onTurn(turn: Turn): void;
}

const frame = () => new Promise<void>((r) => requestAnimationFrame(() => r()));
const sleep = (ms: number) => new Promise<void>((r) => setTimeout(r, ms));

export class AIController {
  status: EngineStatus = "loading";
  error = "";
  running = false;
  /** Analysis of the position on the board, when known. */
  current: PositionAnalysis | null = null;
  /** Most recent analysis received, for any position (what the last AI move was based on). */
  latest: PositionAnalysis | null = null;
  /** Direction suggested by the last hint, for the position on the board. */
  hint: Dir | null = null;

  private worker: Worker;
  private reqId = 0;
  private pending = new Map<number, (a: PositionAnalysis) => void>();
  private cache = new Map<string, PositionAnalysis>();
  private busy = false; // an AI move (step or autoplay) is being played
  private wanted: bigint | null = null; // board waiting for a background analysis

  constructor(private readonly game: Game, private readonly settings: Settings, private readonly hooks: Hooks) {
    this.worker = new Worker(new URL("../wasm/ai2048.worker.ts", import.meta.url), { type: "module" });
    this.worker.onmessage = (e: MessageEvent<WorkerOut>) => this.receive(e.data);
    this.worker.onerror = (e) => {
      e.preventDefault();
      this.fail(e.message || "the search worker could not start");
    };
    this.send({ type: "init", depth: settings.depth });
  }

  /** A search is in flight. */
  get thinking(): boolean {
    return this.pending.size > 0;
  }

  get ready(): boolean {
    return this.status === "ready";
  }

  private send(m: WorkerIn) {
    this.worker.postMessage(m);
  }

  private receive(m: WorkerOut) {
    if (m.type === "ready") {
      this.status = "ready";
      this.hooks.onChange();
      this.refresh();
    } else if (m.type === "error") {
      this.fail(m.message);
    } else if (m.type === "analysis") {
      const a: PositionAnalysis = { ...m.analysis, board: m.board, depth: m.depth };
      this.cache.set(key(m.board, m.depth), a);
      if (this.cache.size > 256) this.cache.delete(this.cache.keys().next().value as string);
      this.latest = a;
      const cb = this.pending.get(m.id);
      this.pending.delete(m.id);
      cb?.(a);
    }
  }

  private fail(message: string) {
    this.status = "error";
    this.error = message;
    this.running = false;
    this.pending.clear();
    this.hooks.onChange();
  }

  /** Analysis of a position at the current depth; reuses a cached search. */
  private analyze(board: bigint): Promise<PositionAnalysis> {
    const hit = this.cache.get(key(board, this.settings.depth));
    if (hit) return Promise.resolve(hit);
    return new Promise<PositionAnalysis>((resolve) => {
      const id = ++this.reqId;
      this.pending.set(id, resolve);
      this.send({ type: "analyze", id, board });
    });
  }

  /**
   * Brings `current` up to date with the board, after manual moves, new games
   * and setting changes. Background searches run one at a time; while one is in
   * flight only the newest board waits, so fast manual play never queues up work.
   */
  refresh(): void {
    this.hint = null;
    if (!this.ready || this.game.over) {
      this.current = null;
      this.hooks.onChange();
      return;
    }
    const hit = this.cache.get(key(this.game.board, this.settings.depth));
    this.current = hit ?? null;
    if (!hit && this.settings.showAnalysis && !this.running && !this.busy) this.background(this.game.board);
    this.hooks.onChange();
  }

  private background(board: bigint): void {
    if (this.thinking) {
      this.wanted = board;
      return;
    }
    void this.analyze(board).then((a) => {
      if (a.board === this.game.board && a.depth === this.settings.depth) this.current = a;
      const next = this.wanted;
      this.wanted = null;
      if (next !== null && next === this.game.board && !this.current && !this.running && !this.busy) this.background(next);
      this.hooks.onChange();
    });
  }

  setDepth(depth: Settings["depth"]): void {
    if (depth === this.settings.depth) return;
    this.settings.depth = depth;
    this.send({ type: "setDepth", depth });
    this.refresh();
  }

  /** Engine's move for the position on the board, without playing it. */
  async requestHint(): Promise<void> {
    if (!this.ready || this.game.over) return;
    const board = this.game.board;
    const a = await this.analyze(board);
    if (this.game.board !== board) return;
    this.current = a;
    this.hint = a.best >= 0 ? (a.best as Dir) : null;
    this.hooks.onChange();
  }

  /** One AI move. Ignored while autoplay runs or another AI move is being played. */
  async step(): Promise<void> {
    if (!this.ready || this.running || this.busy || this.game.over) return;
    this.busy = true;
    try {
      await this.playOne();
    } finally {
      this.busy = false;
    }
    this.refresh();
  }

  start(): void {
    if (!this.ready || this.running || this.game.over) return;
    this.running = true;
    this.hint = null;
    this.hooks.onChange();
    void this.loop();
  }

  stop(): void {
    if (!this.running) return;
    this.running = false;
    this.hooks.onChange();
  }

  toggle(): void {
    if (this.running) this.stop();
    else this.start();
  }

  private async playOne(): Promise<boolean> {
    const board = this.game.board;
    const pending = this.analyze(board);
    this.hooks.onChange();
    const a = await pending;
    if (this.game.board !== board || this.game.over || !this.ready) return false; // position changed: drop
    this.current = a;
    this.hint = null;
    if (a.best < 0) {
      this.game.finish();
      this.hooks.onChange();
      return false;
    }
    this.hooks.onAnalysis(a);
    // A short beat at the slower speeds, so the chosen move is visible before the tiles slide.
    const delay = SPEED_DELAY_MS[this.settings.speed];
    if (delay >= 200) await sleep(Math.min(160, delay * 0.4));
    if (this.game.board !== board || this.game.over) return false;
    const turn = this.game.move(a.best as Dir, "ai");
    if (turn) this.hooks.onTurn(turn);
    this.current = this.cache.get(key(this.game.board, this.settings.depth)) ?? null;
    this.hooks.onChange();
    return turn !== null;
  }

  private async loop(): Promise<void> {
    let lastYield = performance.now();
    while (this.running && !this.game.over && this.ready) {
      const t0 = performance.now();
      const played = await this.playOne();
      if (!this.running) break;
      if (!played && !this.game.over) {
        await frame();
        lastYield = performance.now();
        continue;
      }
      const pace = SPEED_DELAY_MS[this.settings.speed];
      const delay = pace - (performance.now() - t0);
      if (pace > 0 && delay > 4) {
        await sleep(delay);
      } else if (pace > 0 || performance.now() - lastYield > 12) {
        // Turbo plays as many moves as fit in ~12 ms, then lets the page paint once.
        await frame();
        lastYield = performance.now();
      }
    }
    if (this.running) {
      this.running = false;
      this.hooks.onChange();
    }
    this.refresh();
  }
}

function key(board: bigint, depth: number): string {
  return `${board.toString(16)}:${depth}`;
}
