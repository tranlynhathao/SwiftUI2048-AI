//
//  AIBridge.cpp
//  SwiftUI2048_AI
//
//  Native implementation of the C interface in AIBridge.h.
//

#include "AIBridge.h"
#include "engine.hpp"
#include <cstdio>
#include <new>

extern "C" {

void *AI_Init(int depth) {
  Engine *engine = new (std::nothrow) Engine(depth);
  if (engine && !engine->ok()) {
    delete engine;
    return nullptr;
  }
  return engine;
}

void AI_Release(void *ai) { delete static_cast<Engine *>(ai); }

int AI_Analyze(void *ai, unsigned long long board, AI_Analysis *out) {
  if (!ai) {
    if (out) {
      *out = AI_Analysis();
      out->bestMove = -1;
    }
    return -1;
  }
  Analysis a = static_cast<Engine *>(ai)->Analyze(static_cast<board_t>(board));
  if (out) {
    out->bestMove = a.best;
    for (int d = 0; d < 4; ++d) {
      out->scores[d] = a.score[d];
      out->depths[d] = a.depth[d];
    }
    out->states = a.states;
  }
  return a.best;
}

int AI_GetBestMove(void *ai, unsigned long long board) { return AI_Analyze(ai, board, nullptr); }

unsigned long long AI_ApplyMove(unsigned long long board, int direction) {
  if (direction < 0 || direction > 3) return board;
  return static_cast<unsigned long long>(ApplyMove(static_cast<board_t>(board), direction));
}

int AI_IsMoveLegal(unsigned long long board, int direction) {
  if (direction < 0 || direction > 3) return 0;
  board_t b = static_cast<board_t>(board);
  return ApplyMove(b, direction) != b ? 1 : 0;
}

int AI_MoveScore(unsigned long long board, int direction) {
  return MoveScore(static_cast<board_t>(board), direction);
}

const char *AI_BoardToString(unsigned long long board) {
  static char buffer[32];
  snprintf(buffer, sizeof(buffer), "0x%016llx", board);
  return buffer;
}

} // extern "C"
