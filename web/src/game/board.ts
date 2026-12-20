// Board helpers. The authoritative board is a 64-bit bitboard (BigInt) owned by
// the WASM engine: one 4-bit nibble per cell, value = rank (0 empty, n -> 2^n).
// Cell (row, col) maps to nibble (3 - row) * 4 + (3 - col), the same contract as
// the native apps and cpp/WasmBridge.h.

export const SIZE = 4;
export type Grid = number[][]; // tile values (0 = empty), grid[row][col]
export type Dir = 0 | 1 | 2 | 3; // 0 = up, 1 = right, 2 = down, 3 = left
export const DIRS: readonly Dir[] = [0, 1, 2, 3];
export const DIR_NAME = ["Up", "Right", "Down", "Left"] as const;
export const DIR_ARROW = ["↑", "→", "↓", "←"] as const;

export function nibbleShift(row: number, col: number): bigint {
  return BigInt(((3 - row) * 4 + (3 - col)) * 4);
}

export function rankToValue(rank: number): number {
  return rank === 0 ? 0 : 2 ** rank;
}

export function valueToRank(value: number): number {
  if (value <= 0) return 0;
  return Math.round(Math.log2(value));
}

export function decode(board: bigint): Grid {
  const g: Grid = [];
  for (let row = 0; row < SIZE; row++) {
    const r: number[] = [];
    for (let col = 0; col < SIZE; col++) {
      r.push(rankToValue(Number((board >> nibbleShift(row, col)) & 0xfn)));
    }
    g.push(r);
  }
  return g;
}

export function encode(grid: Grid): bigint {
  let board = 0n;
  for (let row = 0; row < SIZE; row++) {
    for (let col = 0; col < SIZE; col++) {
      const rank = valueToRank(grid[row][col]);
      if (rank > 0) board |= BigInt(rank) << nibbleShift(row, col);
    }
  }
  return board;
}

export function emptyCells(grid: Grid): Array<[number, number]> {
  const cells: Array<[number, number]> = [];
  for (let row = 0; row < SIZE; row++)
    for (let col = 0; col < SIZE; col++) if (grid[row][col] === 0) cells.push([row, col]);
  return cells;
}

// ---- Tile identity, for animation ----
//
// The engine works on values only. To animate a move, the page needs to know
// which tile went where. slideTiles() replays the standard 2048 slide on tiles
// that carry ids; Game checks the outcome against the engine's board.

export interface Tile {
  id: number;
  value: number;
  row: number;
  col: number;
}

export interface SlideResult {
  /** Tiles after the slide, before a new tile spawns. Merge results get new ids. */
  tiles: Tile[];
  /** Where every previous tile ends up (merged tiles travel to their merge cell). */
  travel: Array<{ id: number; row: number; col: number }>;
  /** Tiles created by merging, with the ids of the two tiles they replace. */
  merges: Array<{ tile: Tile; from: [number, number] }>;
  score: number;
  changed: boolean;
}

/** Cells of line i in the order tiles move toward, for a direction. */
function lineCells(dir: Dir, i: number): Array<[number, number]> {
  const k = [0, 1, 2, 3];
  switch (dir) {
    case 0: return k.map((r) => [r, i]);         // up: column i, top first
    case 2: return k.map((r) => [3 - r, i]);     // down: column i, bottom first
    case 3: return k.map((c) => [i, c]);         // left: row i, left first
    default: return k.map((c) => [i, 3 - c]);    // right: row i, right first
  }
}

export function slideTiles(tiles: Tile[], dir: Dir, nextId: () => number): SlideResult {
  const at = new Map<string, Tile>();
  for (const t of tiles) at.set(`${t.row},${t.col}`, t);
  const out: Tile[] = [];
  const travel: SlideResult["travel"] = [];
  const merges: SlideResult["merges"] = [];
  let score = 0;
  let changed = false;

  for (let i = 0; i < SIZE; i++) {
    const cells = lineCells(dir, i);
    const line = cells.map(([r, c]) => at.get(`${r},${c}`)).filter((t): t is Tile => !!t);
    let slot = 0;
    for (let j = 0; j < line.length; j++) {
      const [r, c] = cells[slot];
      const a = line[j];
      const b = line[j + 1];
      if (b && b.value === a.value) {
        const merged: Tile = { id: nextId(), value: a.value * 2, row: r, col: c };
        out.push(merged);
        merges.push({ tile: merged, from: [a.id, b.id] });
        travel.push({ id: a.id, row: r, col: c }, { id: b.id, row: r, col: c });
        score += merged.value;
        changed = true;
        j++;
      } else {
        out.push({ ...a, row: r, col: c });
        travel.push({ id: a.id, row: r, col: c });
        if (a.row !== r || a.col !== c) changed = true;
      }
      slot++;
    }
  }
  return { tiles: out, travel, merges, score, changed };
}

export function tilesToGrid(tiles: Tile[]): Grid {
  const g: Grid = Array.from({ length: SIZE }, () => Array(SIZE).fill(0));
  for (const t of tiles) g[t.row][t.col] = t.value;
  return g;
}

export function gridsEqual(a: Grid, b: Grid): boolean {
  for (let r = 0; r < SIZE; r++) for (let c = 0; c < SIZE; c++) if (a[r][c] !== b[r][c]) return false;
  return true;
}

// ---- Pure reference standard-2048 (used by the self-tests) ----

function slideMerge(line: number[]): { line: number[]; score: number } {
  const tiles = line.filter((v) => v !== 0);
  const out: number[] = [];
  let score = 0;
  let i = 0;
  while (i < tiles.length) {
    if (i + 1 < tiles.length && tiles[i] === tiles[i + 1]) {
      out.push(tiles[i] * 2);
      score += tiles[i] * 2;
      i += 2;
    } else {
      out.push(tiles[i]);
      i += 1;
    }
  }
  while (out.length < SIZE) out.push(0);
  return { line: out, score };
}

export function referenceTransform(grid: Grid, dir: Dir): { grid: Grid; changed: boolean; score: number } {
  const g: Grid = grid.map((r) => r.slice());
  let score = 0;
  const apply = (line: number[], reverse: boolean): number[] => {
    const res = slideMerge(reverse ? line.slice().reverse() : line);
    score += res.score;
    return reverse ? res.line.reverse() : res.line;
  };
  if (dir === 3 || dir === 1) {
    for (let r = 0; r < SIZE; r++) g[r] = apply(g[r], dir === 1);
  } else {
    for (let c = 0; c < SIZE; c++) {
      const merged = apply([g[0][c], g[1][c], g[2][c], g[3][c]], dir === 2);
      for (let r = 0; r < SIZE; r++) g[r][c] = merged[r];
    }
  }
  return { grid: g, changed: !gridsEqual(g, grid), score };
}
