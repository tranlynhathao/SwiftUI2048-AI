#pragma once

// Lookup tables shared by every engine instance: built once, on first use, and
// read-only afterwards (C++11 guarantees thread-safe initialisation of the
// function-local static). About 1.9 MB in total.

#include "board.hpp"
#include <cmath>

struct Tables {
  row_t left[65536];     // row after sliding toward column 0 (the high nibble)
  row_t right[65536];    // row after sliding toward column 3 (the low nibble)
  board_t colUp[65536];  // XOR delta of a column (as a transposed row) moved up
  board_t colDown[65536];// XOR delta of a column moved down
  float heur[65536];     // heuristic value of one row (or column)

  static const Tables &get() {
    static const Tables *t = new Tables(); // never freed: lives for the process
    return *t;
  }

private:
  Tables() {
    for (unsigned row = 0; row < 65536; ++row) {
      unsigned line[4] = {(row >> 0) & 0xf, (row >> 4) & 0xf, (row >> 8) & 0xf, (row >> 12) & 0xf};
      int farthest = 3;
      bool merged = false;
      for (int i = 3; i >= 0; --i) {
        if (!line[i])
          continue;
        if (!merged && farthest < 3 && line[i] == line[farthest + 1]) {
          line[farthest + 1] = (line[farthest + 1] + 1) & 0xf;
          line[i] = 0;
          merged = true;
        } else if (farthest == i)
          --farthest;
        else {
          line[farthest--] = line[i];
          line[i] = 0;
          merged = false;
        }
      }
      left[row] = row_t(line[0] | (line[1] << 4) | (line[2] << 8) | (line[3] << 12));
      right[ReverseRow(row_t(row))] = ReverseRow(left[row]);
    }
    for (unsigned row = 0; row < 65536; ++row) {
      // In a transposed board, high nibble = screen row 0, so "up" slides like "left".
      colUp[row] = UnpackColumn(left[row]) ^ UnpackColumn(row_t(row));
      colDown[row] = UnpackColumn(right[row]) ^ UnpackColumn(row_t(row));
    }
    BuildHeuristic();
  }

  void BuildHeuristic() {
    const float SCORE_LOST_PENALTY = 200000.0f;
    const float SCORE_MONOTONICITY_POWER = 4.0f;
    const float SCORE_MONOTONICITY_WEIGHT = 47.0f;
    const float SCORE_SUM_POWER = 3.5f;
    const float SCORE_SUM_WEIGHT = 11.0f;
    const float SCORE_MERGES_WEIGHT = 700.0f;
    const float SCORE_EMPTY_WEIGHT = 270.0f;
    for (unsigned row = 0; row < 65536; ++row) {
      unsigned line[4] = {(row >> 0) & 0xf, (row >> 4) & 0xf, (row >> 8) & 0xf, (row >> 12) & 0xf};
      float sum = 0;
      int empty = 0;
      int merges = 0;

      int prev = 0;
      int counter = 0;
      for (int i = 0; i < 4; ++i) {
        int rank = line[i];
        sum += std::pow(rank, SCORE_SUM_POWER);
        if (!rank)
          ++empty;
        else {
          if (prev == rank)
            ++counter;
          else if (counter > 0) {
            merges += 1 + counter;
            counter = 0;
          }
          prev = rank;
        }
      }
      if (counter > 0)
        merges += 1 + counter;

      float monotonicity_left = 0;
      float monotonicity_right = 0;
      for (int i = 1; i < 4; ++i) {
        if (line[i - 1] > line[i]) {
          monotonicity_left +=
              std::pow(line[i - 1], SCORE_MONOTONICITY_POWER) - std::pow(line[i], SCORE_MONOTONICITY_POWER);
        } else {
          monotonicity_right +=
              std::pow(line[i], SCORE_MONOTONICITY_POWER) - std::pow(line[i - 1], SCORE_MONOTONICITY_POWER);
        }
      }

      heur[row] = SCORE_LOST_PENALTY + SCORE_EMPTY_WEIGHT * empty + SCORE_MERGES_WEIGHT * merges -
                  SCORE_MONOTONICITY_WEIGHT * std::min(monotonicity_left, monotonicity_right) -
                  SCORE_SUM_WEIGHT * sum;
    }
  }
};
