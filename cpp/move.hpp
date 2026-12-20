#pragma once

// Slide-and-merge moves on the 64-bit board, using the shared tables.
// Direction codes: 0 = up, 1 = right, 2 = down, 3 = left.

#include "tables.hpp"

inline board_t MoveLeft(const Tables &T, board_t s) {
  return board_t(T.left[s & 0xffff]) | (board_t(T.left[(s >> 16) & 0xffff]) << 16) |
         (board_t(T.left[(s >> 32) & 0xffff]) << 32) | (board_t(T.left[(s >> 48) & 0xffff]) << 48);
}

inline board_t MoveRight(const Tables &T, board_t s) {
  return board_t(T.right[s & 0xffff]) | (board_t(T.right[(s >> 16) & 0xffff]) << 16) |
         (board_t(T.right[(s >> 32) & 0xffff]) << 32) | (board_t(T.right[(s >> 48) & 0xffff]) << 48);
}

// Vertical moves take the transposed board t = Transpose(s): one transpose per
// node is shared by up and down, and the column tables write the result back
// into s's own layout, so no second transpose is needed.
inline board_t MoveUpT(const Tables &T, board_t s, board_t t) {
  return s ^ T.colUp[t & 0xffff] ^ (T.colUp[(t >> 16) & 0xffff] << 4) ^ (T.colUp[(t >> 32) & 0xffff] << 8) ^
         (T.colUp[(t >> 48) & 0xffff] << 12);
}

inline board_t MoveDownT(const Tables &T, board_t s, board_t t) {
  return s ^ T.colDown[t & 0xffff] ^ (T.colDown[(t >> 16) & 0xffff] << 4) ^
         (T.colDown[(t >> 32) & 0xffff] << 8) ^ (T.colDown[(t >> 48) & 0xffff] << 12);
}

inline board_t ApplyMove(board_t s, int dir) {
  const Tables &T = Tables::get();
  switch (dir) {
  case 0: return MoveUpT(T, s, Transpose(s));
  case 1: return MoveRight(T, s);
  case 2: return MoveDownT(T, s, Transpose(s));
  case 3: return MoveLeft(T, s);
  default: return s;
  }
}

// Kept for callers of the original API (scripts/2048.cpp): a stateless view of
// the shared tables, cheap to construct.
class Move {
public:
  board_t operator()(board_t s, int dir) const { return ApplyMove(s, dir); }
};
