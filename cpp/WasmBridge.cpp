//
//  WasmBridge.cpp
//  SwiftUI2048_AI
//
//  WebAssembly implementation of WasmBridge.h over the shared engine.
//

#include "WasmBridge.h"
#include "engine.hpp"
#include <new>

#ifdef __EMSCRIPTEN__
#include <emscripten/emscripten.h>
#else
#define EMSCRIPTEN_KEEPALIVE
#endif

#ifndef WASM_TABLE_BITS
#define WASM_TABLE_BITS 21 // 2M entries, 32 MB: see cpp/BENCHMARK.md
#endif

namespace {

inline int nibbleShift(int row, int col) { return ((3 - row) * 4 + (3 - col)) * 4; }

struct WasmAI {
  Engine engine;
  Analysis last;
  explicit WasmAI(int depth) : engine(depth, WASM_TABLE_BITS) {}
};

inline bool validDir(int d) { return d >= 0 && d <= 3; }

} // namespace

extern "C" {

EMSCRIPTEN_KEEPALIVE
void *wasm_ai_create(int depth) {
  WasmAI *ai = new (std::nothrow) WasmAI(depth);
  if (ai && !ai->engine.ok()) {
    delete ai;
    return nullptr;
  }
  return ai;
}

EMSCRIPTEN_KEEPALIVE
void wasm_ai_destroy(void *handle) { delete static_cast<WasmAI *>(handle); }

EMSCRIPTEN_KEEPALIVE
int wasm_ai_best_move(void *handle, uint64_t board) {
  if (!handle) return -1;
  WasmAI *ai = static_cast<WasmAI *>(handle);
  ai->last = ai->engine.Analyze(static_cast<board_t>(board));
  return ai->last.best;
}

EMSCRIPTEN_KEEPALIVE
float wasm_ai_last_score(void *handle, int direction) {
  if (!handle || !validDir(direction)) return -1.0f;
  return static_cast<WasmAI *>(handle)->last.score[direction];
}

EMSCRIPTEN_KEEPALIVE
int wasm_ai_last_depth(void *handle, int direction) {
  if (!handle || !validDir(direction)) return 0;
  return static_cast<WasmAI *>(handle)->last.depth[direction];
}

EMSCRIPTEN_KEEPALIVE
double wasm_ai_last_states(void *handle) {
  if (!handle) return 0;
  return static_cast<double>(static_cast<WasmAI *>(handle)->last.states);
}

EMSCRIPTEN_KEEPALIVE
uint64_t wasm_apply_move(uint64_t board, int direction) {
  if (!validDir(direction)) return board;
  return static_cast<uint64_t>(ApplyMove(static_cast<board_t>(board), direction));
}

EMSCRIPTEN_KEEPALIVE
int wasm_is_move_legal(uint64_t board, int direction) {
  if (!validDir(direction)) return 0;
  board_t b = static_cast<board_t>(board);
  return ApplyMove(b, direction) != b ? 1 : 0;
}

EMSCRIPTEN_KEEPALIVE
int wasm_move_score_delta(uint64_t board, int direction) {
  return MoveScore(static_cast<board_t>(board), direction);
}

EMSCRIPTEN_KEEPALIVE
int wasm_max_tile(uint64_t board) {
  int rank = MaxRank(static_cast<board_t>(board));
  return rank == 0 ? 0 : (1 << rank);
}

EMSCRIPTEN_KEEPALIVE
int wasm_count_empty(uint64_t board) { return CountEmptyCells(static_cast<board_t>(board)); }

EMSCRIPTEN_KEEPALIVE
uint64_t wasm_set_cell(uint64_t board, int row, int col, int rank) {
  if (row < 0 || row > 3 || col < 0 || col > 3 || rank < 0 || rank > 15) return board;
  int shift = nibbleShift(row, col);
  board_t b = static_cast<board_t>(board);
  b &= ~(static_cast<board_t>(0xf) << shift);
  b |= static_cast<board_t>(rank & 0xf) << shift;
  return static_cast<uint64_t>(b);
}

EMSCRIPTEN_KEEPALIVE
int wasm_get_cell_rank(uint64_t board, int row, int col) {
  if (row < 0 || row > 3 || col < 0 || col > 3) return 0;
  return static_cast<int>((static_cast<board_t>(board) >> nibbleShift(row, col)) & 0xf);
}

EMSCRIPTEN_KEEPALIVE
uint64_t wasm_new_game_board(uint32_t seed) {
  // Linear congruential generator, so the board is deterministic for a seed.
  uint32_t s = seed ? seed : 1u;
  auto next = [&s]() { s = s * 1664525u + 1013904223u; return s; };
  board_t b = 0;
  for (int t = 0; t < 2; ++t) {
    int empties[16], n = 0;
    for (int i = 0; i < 16; ++i)
      if (((b >> (i * 4)) & 0xf) == 0) empties[n++] = i;
    if (!n) break;
    int idx = empties[next() % n];
    int rank = (next() % 10 == 0) ? 2 : 1; // 10% -> 4 (rank 2), else 2 (rank 1)
    b |= static_cast<board_t>(rank) << (idx * 4);
  }
  return static_cast<uint64_t>(b);
}

} // extern "C"
