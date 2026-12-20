//
//  WasmBridge.h
//  SwiftUI2048_AI
//
//  C ABI for the WebAssembly build of the engine (web/scripts/build-wasm.sh).
//  Compiled only by Emscripten; the Xcode targets use AIBridge.h instead.
//
//  Board and direction contract (same as AIBridge.h):
//    board = 64-bit, one 4-bit nibble per cell, value = rank (0 empty, n -> 2^n)
//    cell (row, col) -> nibble index (3 - row) * 4 + (3 - col)
//    direction 0 = up, 1 = right, 2 = down, 3 = left
//
//  Memory: board functions use only the shared lookup tables (about 2 MB).
//  The transposition table is allocated when an AI is created, so a module
//  that never creates one (the page's main thread) stays small.
//

#ifndef WasmBridge_h
#define WasmBridge_h

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// AI lifecycle. Returns 0 (null) if the table cannot be allocated.
void *wasm_ai_create(int depth);
void wasm_ai_destroy(void *handle);

// Searches the board and returns the best move 0..3, or -1 if no move changes
// the board. The details of this search stay readable through the getters below
// until the next call on the same handle.
int wasm_ai_best_move(void *handle, uint64_t board);
float wasm_ai_last_score(void *handle, int direction); // -1 if the move was illegal
int wasm_ai_last_depth(void *handle, int direction);   // 0 if the move was illegal
double wasm_ai_last_states(void *handle);              // positions evaluated

// Pure board operations (no spawning).
uint64_t wasm_apply_move(uint64_t board, int direction);
int wasm_is_move_legal(uint64_t board, int direction);
int wasm_move_score_delta(uint64_t board, int direction);
int wasm_max_tile(uint64_t board);
int wasm_count_empty(uint64_t board);

// Cell helpers using the canonical (3-row)*4+(3-col) mapping. rank 0 = empty.
uint64_t wasm_set_cell(uint64_t board, int row, int col, int rank);
int wasm_get_cell_rank(uint64_t board, int row, int col);

// A starting board with two random tiles, deterministic for a seed.
uint64_t wasm_new_game_board(uint32_t seed);

#ifdef __cplusplus
}
#endif

#endif /* WasmBridge_h */
