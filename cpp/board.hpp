#pragma once

// 64-bit 2048 board: 16 cells of 4 bits, cell value = rank (0 empty, n -> tile 2^n).
// Cell (row, col) lives in nibble (3 - row) * 4 + (3 - col): row 0 is the high
// 16 bits and, inside a row, column 0 is the high nibble.

#include <algorithm>
#include <cstdint>

typedef unsigned long long board_t;
typedef unsigned short row_t;

inline int MaxRank(board_t s) {
  int maxrank = 0;
  for (; s; s >>= 4)
    maxrank = std::max(maxrank, int(s & 0xf));
  return maxrank;
}

// Number of empty cells, 0..15. The 4-bit sum wraps to 0 for the all-empty
// board; the search never sees that board. Use CountEmptyCells for any board.
inline int CountEmpty(board_t b) {
  b = ~b;
  b &= b >> 2;
  b &= b >> 1;
  b &= 0x1111111111111111ull;
  b = (b * 0x1111111111111111ull) >> 60;
  return int(b);
}

// Number of empty cells, 0..16, for any board.
inline int CountEmptyCells(board_t b) {
  return b == 0 ? 16 : CountEmpty(b);
}

inline board_t Transpose(board_t x) {
  board_t t;
  t = (x ^ (x >> 12)) & 0x0000f0f00000f0f0ull;
  x ^= t ^ (t << 12);
  t = (x ^ (x >> 24)) & 0x00000000ff00ff00ull;
  x ^= t ^ (t << 24);
  return x;
}

inline row_t ReverseRow(row_t row) {
  return row_t((row >> 12) | ((row >> 4) & 0x00F0) | ((row << 4) & 0x0F00) | (row << 12));
}

// Spreads the 4 nibbles of a 16-bit row into the 4 cells of a column, nibble i
// going to bit 16 * i (the inverse of reading a column out of a transposed board).
inline board_t UnpackColumn(row_t row) {
  board_t r = row;
  return (r | (r << 12) | (r << 24) | (r << 36)) & 0x000F000F000F000Full;
}
