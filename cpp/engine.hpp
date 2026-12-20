#pragma once

// One AI instance: a transposition table and a search. Header-only and free of
// globals, so it can be included by several translation units.

#include "search.hpp"

struct Analysis {
  int best = -1;                        // 0 up, 1 right, 2 down, 3 left; -1 if no move changes the board
  float score[4] = {-1, -1, -1, -1};    // expected value per direction; -1 if the move is illegal
  int depth[4] = {0, 0, 0, 0};          // depth reached per direction; 0 if illegal
  long long states = 0;                 // move-node states visited, all directions
};

class Engine {
public:
  // tableBits: log2 of the transposition table's entry count (16 bytes each).
  explicit Engine(int minDepth, int tableBits = Hash::kDefaultBits) : hash(tableBits), search(minDepth, hash) {}

  bool ok() const { return hash.ok(); }
  int MinDepth() const { return search.MinDepth(); }

  Analysis Analyze(board_t board) {
    Analysis a;
    float maxScore = -1.0f;
    for (int dir = 0; dir < 4; ++dir) {
      if (ApplyMove(board, dir) == board)
        continue;
      float score = search(board, dir);
      a.score[dir] = score;
      a.depth[dir] = search.LastDepth();
      a.states += search.LastStates();
      if (score > maxScore) {
        maxScore = score;
        a.best = dir;
      }
    }
    return a;
  }

  int BestMove(board_t board) { return Analyze(board).best; }

  void ClearCache() { hash.Clear(); }

private:
  Hash hash;
  Search search;
};

// Standard 2048 score of a move: the sum of the tiles it creates by merging.
// The set of merges in a row does not depend on the slide direction.
inline int MoveScore(board_t board, int dir) {
  if (dir < 0 || dir > 3 || ApplyMove(board, dir) == board)
    return 0;
  board_t t = (dir == 0 || dir == 2) ? Transpose(board) : board;
  int score = 0;
  for (int r = 0; r < 4; ++r) {
    unsigned row = unsigned((t >> (r * 16)) & 0xffff);
    int tiles[4], n = 0;
    for (int i = 0; i < 4; ++i) {
      int v = (row >> (i * 4)) & 0xf;
      if (v) tiles[n++] = v;
    }
    for (int i = 0; i < n;) {
      if (i + 1 < n && tiles[i] == tiles[i + 1]) {
        score += 1 << (tiles[i] + 1);
        i += 2;
      } else {
        ++i;
      }
    }
  }
  return score;
}
