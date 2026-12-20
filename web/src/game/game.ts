// Game state. The engine (WASM) owns the board, legality, score and max tile;
// this class adds tile identity for animation, random spawning, timing,
// best score and saving the game so a reload resumes it.
import type { Ai2048 } from "../wasm/ai2048";
import {
  decode, emptyCells, encode, gridsEqual, nibbleShift, slideTiles, tilesToGrid, SIZE,
  type Dir, type SlideResult, type Tile,
} from "./board";

const BEST_KEY = "2048ai.best";
/** Where earlier versions of the page kept the best score; read until this page saves its own. */
const OLD_BEST_KEY = "swiftui2048ai.best";
const SAVE_KEY = "2048ai.game.v1";

export type Player = "you" | "ai";

/** Everything the view needs to animate one turn. */
export interface Turn {
  dir: Dir;
  by: Player;
  slide: SlideResult;
  spawned: Tile | null;
  /** True when tile tracking disagreed with the engine and tiles were rebuilt. */
  resynced: boolean;
}

interface SavedGame {
  board: string; // hex
  score: number;
  moves: number;
  won: boolean;
  playMs: number;
}

export class Game {
  board = 0n;
  tiles: Tile[] = [];
  score = 0;
  best = 0;
  moves = 0;
  maxTile = 0;
  won = false;
  over = false;
  lastTurn: Turn | null = null;
  /** Set when this move made the first 2048 of the game. */
  justWon = false;

  private nextTileId = 1;
  private playMs = 0; // play time accumulated before the current session segment
  private segmentStart = performance.now();

  constructor(private readonly wasm: Ai2048) {
    this.best = Number(localStorage.getItem(BEST_KEY) ?? localStorage.getItem(OLD_BEST_KEY) ?? "0") || 0;
    if (!this.restore()) this.newGame();
  }

  get elapsedSeconds(): number {
    return (this.playMs + (this.over ? 0 : performance.now() - this.segmentStart)) / 1000;
  }

  newGame(): void {
    this.board = 0n;
    this.tiles = [];
    this.score = 0;
    this.moves = 0;
    this.won = false;
    this.over = false;
    this.justWon = false;
    this.lastTurn = null;
    this.playMs = 0;
    this.segmentStart = performance.now();
    this.spawn();
    this.spawn();
    this.maxTile = this.wasm.maxTile(this.board);
    this.save();
  }

  isLegal(dir: Dir): boolean {
    return !this.over && this.wasm.isMoveLegal(this.board, dir);
  }

  /** Plays a move. Returns the turn to animate, or null if the move changes nothing. */
  move(dir: Dir, by: Player): Turn | null {
    this.justWon = false;
    if (this.over || !this.wasm.isMoveLegal(this.board, dir)) return null;

    const gained = this.wasm.scoreDelta(this.board, dir);
    const next = this.wasm.applyMove(this.board, dir);
    const slide = slideTiles(this.tiles, dir, () => this.nextTileId++);
    let resynced = false;
    if (!gridsEqual(tilesToGrid(slide.tiles), decode(next)) || slide.score !== gained) {
      // Should not happen; keep the engine's board as the truth.
      console.error("tile tracking disagreed with the engine; rebuilding tiles");
      slide.tiles = this.tilesFromBoard(next);
      slide.travel = [];
      slide.merges = [];
      resynced = true;
    }

    this.board = next;
    this.tiles = slide.tiles;
    this.score += gained;
    this.moves += 1;
    const spawned = this.spawn();

    this.maxTile = this.wasm.maxTile(this.board);
    if (this.maxTile >= 2048 && !this.won) {
      this.won = true;
      this.justWon = true;
    }
    if (this.score > this.best) {
      this.best = this.score;
      localStorage.setItem(BEST_KEY, String(this.best));
    }
    if (![0, 1, 2, 3].some((d) => this.wasm.isMoveLegal(this.board, d))) this.finish();

    this.lastTurn = { dir, by, slide, spawned, resynced };
    this.save();
    return this.lastTurn;
  }

  /** Marks the game over (also used when the AI reports no legal move). */
  finish(): void {
    if (this.over) return;
    this.playMs += performance.now() - this.segmentStart;
    this.over = true;
    this.save();
  }

  resetBest(): void {
    this.best = this.score;
    localStorage.setItem(BEST_KEY, String(this.best));
  }

  private spawn(): Tile | null {
    const cells = emptyCells(decode(this.board));
    if (cells.length === 0) return null;
    const [row, col] = cells[Math.floor(Math.random() * cells.length)];
    const rank = Math.random() < 0.1 ? 2 : 1; // 10% a 4, else a 2
    this.board |= BigInt(rank) << nibbleShift(row, col);
    const tile: Tile = { id: this.nextTileId++, value: 2 ** rank, row, col };
    this.tiles.push(tile);
    return tile;
  }

  private tilesFromBoard(board: bigint): Tile[] {
    const g = decode(board);
    const tiles: Tile[] = [];
    for (let row = 0; row < SIZE; row++)
      for (let col = 0; col < SIZE; col++)
        if (g[row][col]) tiles.push({ id: this.nextTileId++, value: g[row][col], row, col });
    return tiles;
  }

  private save(): void {
    const s: SavedGame = {
      board: BigInt.asUintN(64, this.board).toString(16),
      score: this.score,
      moves: this.moves,
      won: this.won,
      playMs: this.playMs + (this.over ? 0 : performance.now() - this.segmentStart),
    };
    try {
      localStorage.setItem(SAVE_KEY, JSON.stringify(s));
    } catch {
      /* storage full or disabled: the game still plays, it just will not resume */
    }
  }

  private restore(): boolean {
    try {
      const raw = localStorage.getItem(SAVE_KEY);
      if (!raw) return false;
      const s = JSON.parse(raw) as SavedGame;
      const hex = String(s.board);
      const signed = hex.startsWith("-") ? -BigInt("0x" + hex.slice(1)) : BigInt("0x" + hex);
      const board = BigInt.asUintN(64, signed);
      if (board === 0n || encode(decode(board)) !== board) return false;
      this.board = board;
      this.tiles = this.tilesFromBoard(board);
      this.score = s.score | 0;
      this.moves = s.moves | 0;
      this.won = !!s.won;
      this.playMs = Math.max(0, Number(s.playMs) || 0);
      this.segmentStart = performance.now();
      this.maxTile = this.wasm.maxTile(board);
      this.over = ![0, 1, 2, 3].some((d) => this.wasm.isMoveLegal(board, d));
      return true;
    } catch {
      return false;
    }
  }
}
