// Typed wrapper over the Emscripten module. Boards are BigInt (built with
// -sWASM_BIGINT). Directions: 0 = up, 1 = right, 2 = down, 3 = left.
import createAI2048Module from "./generated/ai2048.js";

/** What one search found: the move and how the engine valued each direction. */
export interface Analysis {
  best: number; // 0..3, or -1 when no move changes the board
  scores: number[]; // expected evaluation per direction; null-like -1 when illegal
  depths: number[]; // depth reached per direction; 0 when illegal
  states: number; // positions evaluated
  ms: number; // wall time of the search
}

export class Ai2048 {
  private constructor(private readonly m: AI2048RawModule) {}

  static async load(): Promise<Ai2048> {
    return new Ai2048(await createAI2048Module());
  }

  // Pure board operations.
  applyMove(board: bigint, dir: number): bigint {
    // i64 comes back signed; a top-left tile of 256 or more would make it negative.
    return BigInt.asUintN(64, this.m._wasm_apply_move(board, dir));
  }
  isMoveLegal(board: bigint, dir: number): boolean {
    return this.m._wasm_is_move_legal(board, dir) !== 0;
  }
  scoreDelta(board: bigint, dir: number): number {
    return this.m._wasm_move_score_delta(board, dir);
  }
  maxTile(board: bigint): number {
    return this.m._wasm_max_tile(board);
  }
  countEmpty(board: bigint): number {
    return this.m._wasm_count_empty(board);
  }

  // AI lifecycle and search.
  aiCreate(depth: number): number {
    return this.m._wasm_ai_create(depth);
  }
  aiDestroy(handle: number): void {
    this.m._wasm_ai_destroy(handle);
  }
  aiBestMove(handle: number, board: bigint): number {
    return this.m._wasm_ai_best_move(handle, board);
  }
  aiAnalyze(handle: number, board: bigint): Analysis {
    const t0 = performance.now();
    const best = this.m._wasm_ai_best_move(handle, board);
    const ms = performance.now() - t0;
    const scores = [0, 1, 2, 3].map((d) => this.m._wasm_ai_last_score(handle, d));
    const depths = [0, 1, 2, 3].map((d) => this.m._wasm_ai_last_depth(handle, d));
    return { best, scores, depths, states: this.m._wasm_ai_last_states(handle), ms };
  }
}
