#pragma once

// Transposition table for chance (spawn) nodes: remembers the expected value of
// a board searched to a given depth, and how many states that search visited.
// Direct-mapped, 16 bytes per entry, heap-allocated; each engine owns one.

#include "board.hpp"
#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <cstring>

#ifndef AI2048_TABLE_BITS
#define AI2048_TABLE_BITS 22 // 4M entries, 64 MB
#endif

class Hash {
public:
  static const int kDefaultBits = AI2048_TABLE_BITS;

  explicit Hash(int bits = kDefaultBits)
      : bits(bits < 10 ? 10 : (bits > 26 ? 26 : bits)),
        entries(static_cast<Entry *>(std::calloc(size_t(1) << this->bits, sizeof(Entry)))) {}
  ~Hash() { std::free(entries); }
  Hash(const Hash &) = delete;
  Hash &operator=(const Hash &) = delete;

  bool ok() const { return entries != nullptr; }
  size_t Bytes() const { return (size_t(1) << bits) * sizeof(Entry); }

  // On a hit at least as deep as asked, stores the value in *score and returns
  // the number of states the cached search stands for, scaled down when it was
  // deeper than asked. Returns 0 on a miss.
  int Lookup(board_t board, int depth, float *score) const {
    const Entry &e = entries[Index(board)];
    const int entryDepth = int(e.meta & 0xff);
    if (e.board == board && entryDepth >= depth) {
      *score = e.score;
      const int moves = int(e.meta >> 8);
      if (entryDepth == depth)
        return moves;
      return int(std::pow(float(moves), float(depth) / float(entryDepth)));
    }
    return 0;
  }

  void Update(board_t board, int depth, float score, int moves) {
    Entry &e = entries[Index(board)];
    const uint32_t m = moves < 0 ? 0u : (moves > 0xffffff ? 0xffffffu : uint32_t(moves));
    e.board = board;
    e.score = score;
    e.meta = (m << 8) | uint32_t(depth & 0xff);
  }

  void Clear() { std::memset(entries, 0, Bytes()); }

private:
  struct Entry {
    board_t board;
    float score;
    uint32_t meta; // depth in the low 8 bits, visited states (saturating) above
  };
  static_assert(sizeof(Entry) == 16, "entry must stay 16 bytes");

  int bits;
  Entry *entries;

  size_t Index(board_t x) const {
    x ^= x >> 33; // mix the high rows into the low bits, then multiply-shift
    x *= 0xff51afd7ed558ccdull;
    x ^= x >> 33;
    return size_t(x >> (64 - bits));
  }
};
