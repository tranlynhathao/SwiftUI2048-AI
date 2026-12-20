#pragma once

// Expectimax search. Move nodes take the best of the four slides; chance nodes
// average over every empty cell receiving a 2 (p = 0.9) or a 4 (p = 0.1).
// A branch stops at the depth limit or when its probability falls below
// minProb. Each root move is searched with iterative deepening: starting at
// the minimum depth, the search goes one level deeper while it has visited
// fewer states than a budget that doubles per level and is still growing.

#include "board.hpp"
#include "hash.hpp"
#include "heuristic.hpp"
#include "move.hpp"

class Search {
public:
  Search(int minDepth, Hash &table) : T(Tables::get()), hash(table), MIN_DEPTH(minDepth < 1 ? 1 : minDepth) {}

  int MinDepth() const { return MIN_DEPTH; }
  int LastDepth() const { return lastDepth; }   // depth reached by the last call
  long long LastStates() const { return lastStatesTotal; } // states visited by the last call, all iterations

  // Expected value of playing moveDir on s, or 0 if moveDir does not change s.
  float operator()(board_t s, int moveDir) {
    lastDepth = 0;
    lastStatesTotal = 0;
    board_t newBoard = ApplyMove(s, moveDir);
    if (newBoard == s)
      return 0;
    stateEvaled = 0;
    unsigned currentDepth = MIN_DEPTH;
    minProb = 1.0f / float(1 << (2 * currentDepth + 5));
    float result = ExpectimaxSpawnNode(newBoard, currentDepth, 1.0f);
    lastStatesTotal += stateEvaled;
    int minState = 1 << (3 * currentDepth + 5);
    int lastStates = 0;
    while ((stateEvaled < minState) && (stateEvaled > lastStates)) {
      ++currentDepth;
      minProb = 1.0f / float(1 << (2 * currentDepth + 5));
      minState *= 2;
      lastStates = stateEvaled;
      stateEvaled = 0;
      result = ExpectimaxSpawnNode(newBoard, currentDepth, 1.0f);
      lastStatesTotal += stateEvaled;
    }
    lastDepth = int(currentDepth);
    return result;
  }


private:
  const Tables &T;
  Hash &hash;
  int stateEvaled = 0;
  int MIN_DEPTH;
  float minProb = 0;
  int lastDepth = 0;
  long long lastStatesTotal = 0;

  float ExpectimaxSpawnNode(board_t s, int depth, float prob) {
    if (depth <= 0 || prob < minProb)
      return Evaluate(T, s);
    float expect = 0.0f;
    int currentEvaled = stateEvaled;
    stateEvaled += hash.Lookup(s, depth, &expect);
    if (stateEvaled > currentEvaled)
      return expect;
    expect = 0.0f;
    const float emptyTiles = float(CountEmpty(s));
    const float prob2 = prob * 0.9f / emptyTiles;
    const float prob4 = prob * 0.1f / emptyTiles;
    board_t tmp = s;
    for (board_t tile2 = 1; tile2; tile2 <<= 4) {
      if (!(tmp & 0xf)) {
        expect += ExpectimaxMoveNode(s | tile2, depth - 1, prob2) * 0.9f;
        expect += ExpectimaxMoveNode(s | (tile2 << 1), depth - 1, prob4) * 0.1f;
      }
      tmp >>= 4;
    }
    expect /= emptyTiles;
    hash.Update(s, depth, expect, stateEvaled - currentEvaled);
    return expect;
  }

  float ExpectimaxMoveNode(board_t s, int depth, float prob) {
    ++stateEvaled;
    float max = Heuristic::LOSE_PENALTY;
    const board_t t = Transpose(s);
    const board_t moved[4] = {MoveUpT(T, s, t), MoveRight(T, s), MoveDownT(T, s, t), MoveLeft(T, s)};
    for (int i = 0; i < 4; ++i) {
      if (moved[i] != s)
        max = std::max(max, ExpectimaxSpawnNode(moved[i], depth, prob));
    }
    return max;
  }
};
