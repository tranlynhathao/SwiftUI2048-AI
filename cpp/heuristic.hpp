#pragma once

// Static evaluation of a board: the row table applied to the 4 rows and the 4
// columns. Weights live in tables.hpp (Tables::BuildHeuristic).

#include "tables.hpp"

inline float ScoreRows(const Tables &T, board_t b) {
  return T.heur[(b >> 48) & 0xffff] + T.heur[(b >> 32) & 0xffff] + T.heur[(b >> 16) & 0xffff] + T.heur[b & 0xffff];
}

inline float Evaluate(const Tables &T, board_t s) { return ScoreRows(T, s) + ScoreRows(T, Transpose(s)); }

class Heuristic {
public:
  float operator()(board_t s) const { return Evaluate(Tables::get(), s); }
  static constexpr float LOSE_PENALTY = 0;
};
