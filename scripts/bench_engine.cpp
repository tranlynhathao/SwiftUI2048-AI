// Engine benchmark: plays seeded games through the C ABI in cpp/AIBridge.h and
// reports strength (score, max tile) and speed (time per AI decision).
//
// The game loop (slide/merge, scoring, spawning) is implemented here,
// independently of the engine, so two engine versions are measured under
// exactly the same rules and random tile sequence ("common random numbers":
// game i always draws its spawns from seed base+i).
//
// Build & run:
//   clang++ -std=gnu++17 -O2 scripts/bench_engine.cpp cpp/AIBridge.cpp -o /tmp/bench
//   /tmp/bench games  --depth 1 --games 20 --seed 1000 --csv out.csv
//   /tmp/bench positions --depth 2 --count 200 --seed 7   (decision timing on fixed positions)
//
// Output: one summary line per run; --csv writes one row per game or position.

#include "../cpp/AIBridge.h"

#include <algorithm>
#include <chrono>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

namespace {

using Clock = std::chrono::steady_clock;

struct Rng { // splitmix64: small, fast, reproducible on every platform
  uint64_t s;
  explicit Rng(uint64_t seed) : s(seed) {}
  uint64_t next() {
    uint64_t z = (s += 0x9e3779b97f4a7c15ull);
    z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9ull;
    z = (z ^ (z >> 27)) * 0x94d049bb133111ebull;
    return z ^ (z >> 31);
  }
  unsigned below(unsigned n) { return unsigned(next() % n); }
};

// Board: 16 nibbles, nibble value = rank. Cell (row, col) -> nibble (3-row)*4+(3-col),
// the same contract as the apps. Within a 16-bit row, the high nibble is col 0.
uint16_t leftRow[65536], rightRow[65536];
int rowScore[65536];

void buildTables() {
  for (unsigned r = 0; r < 65536; ++r) {
    // cells in screen order col0..col3 = high nibble .. low nibble
    int line[4] = {int((r >> 12) & 15), int((r >> 8) & 15), int((r >> 4) & 15), int(r & 15)};
    int tiles[4], n = 0;
    for (int v : line) if (v) tiles[n++] = v;
    int out[4] = {0, 0, 0, 0}, o = 0, score = 0;
    for (int i = 0; i < n;) {
      if (i + 1 < n && tiles[i] == tiles[i + 1] && tiles[i] < 15) {
        out[o++] = tiles[i] + 1;
        score += 1 << (tiles[i] + 1);
        i += 2;
      } else {
        out[o++] = tiles[i++];
      }
    }
    leftRow[r] = uint16_t((out[0] << 12) | (out[1] << 8) | (out[2] << 4) | out[3]);
    rowScore[r] = score;
  }
  for (unsigned r = 0; r < 65536; ++r) {
    auto rev = [](unsigned x) {
      return ((x & 15) << 12) | (((x >> 4) & 15) << 8) | (((x >> 8) & 15) << 4) | ((x >> 12) & 15);
    };
    rightRow[r] = uint16_t(rev(leftRow[rev(r)]));
  }
}

uint64_t transpose(uint64_t x) {
  uint64_t a1 = x & 0xF0F00F0FF0F00F0Full, a2 = x & 0x0000F0F00000F0F0ull, a3 = x & 0x0F0F00000F0F0000ull;
  uint64_t a = a1 | (a2 << 12) | (a3 >> 12);
  uint64_t b1 = a & 0xFF00FF0000FF00FFull, b2 = a & 0x00FF00FF00000000ull, b3 = a & 0x00000000FF00FF00ull;
  return b1 | (b2 >> 24) | (b3 << 24);
}

// Applies a move; returns the new board and adds the merge score to *score.
// dir: 0 up, 1 right, 2 down, 3 left.
uint64_t applyMove(uint64_t b, int dir, int *score) {
  bool vertical = dir == 0 || dir == 2;
  uint64_t t = vertical ? transpose(b) : b;
  // In the transposed board, screen column c becomes row c with row 0 in the high nibble,
  // so "up" is a slide toward the high nibble, like "left".
  bool towardHigh = dir == 0 || dir == 3;
  uint64_t out = 0;
  for (int i = 0; i < 4; ++i) {
    unsigned row = unsigned((t >> (16 * i)) & 0xffff);
    out |= uint64_t(towardHigh ? leftRow[row] : rightRow[row]) << (16 * i);
    *score += rowScore[row];
  }
  return vertical ? transpose(out) : out;
}

uint64_t spawn(uint64_t b, Rng &rng) {
  int empty[16], n = 0;
  for (int i = 0; i < 16; ++i)
    if (((b >> (4 * i)) & 15) == 0) empty[n++] = i;
  if (!n) return b;
  int cell = empty[rng.below(unsigned(n))];
  uint64_t rank = rng.below(10) == 0 ? 2 : 1;
  return b | (rank << (4 * cell));
}

int maxRank(uint64_t b) {
  int m = 0;
  for (; b; b >>= 4) m = std::max(m, int(b & 15));
  return m;
}

struct Args {
  std::string mode = "games";
  int depth = 1, games = 10, count = 200, maxMoves = 0;
  uint64_t seed = 1000;
  std::string csv;
};

Args parse(int argc, char **argv) {
  Args a;
  if (argc > 1) a.mode = argv[1];
  for (int i = 2; i + 1 < argc; i += 2) {
    std::string k = argv[i];
    const char *v = argv[i + 1];
    if (k == "--depth") a.depth = atoi(v);
    else if (k == "--games") a.games = atoi(v);
    else if (k == "--count") a.count = atoi(v);
    else if (k == "--seed") a.seed = strtoull(v, nullptr, 10);
    else if (k == "--max-moves") a.maxMoves = atoi(v);
    else if (k == "--csv") a.csv = v;
    else { fprintf(stderr, "unknown option %s\n", k.c_str()); exit(2); }
  }
  return a;
}

double percentile(std::vector<double> v, double p) {
  if (v.empty()) return 0;
  std::sort(v.begin(), v.end());
  double idx = p * (v.size() - 1);
  size_t lo = size_t(idx), hi = std::min(lo + 1, v.size() - 1);
  return v[lo] + (v[hi] - v[lo]) * (idx - lo);
}

int runGames(const Args &a) {
  FILE *csv = a.csv.empty() ? nullptr : fopen(a.csv.c_str(), "w");
  if (csv) fprintf(csv, "game,seed,depth,score,max_tile,moves,ai_ms,ms_per_move\n");
  std::vector<double> scores, msPerMove;
  int reached[16] = {0};
  for (int g = 0; g < a.games; ++g) {
    uint64_t seed = a.seed + uint64_t(g);
    Rng rng(seed);
    void *ai = AI_Init(a.depth);
    uint64_t b = spawn(spawn(0, rng), rng);
    int score = 0, moves = 0;
    double aiMs = 0;
    for (;;) {
      auto t0 = Clock::now();
      int dir = AI_GetBestMove(ai, b);
      aiMs += std::chrono::duration<double, std::milli>(Clock::now() - t0).count();
      if (dir < 0) break;
      int gained = 0;
      uint64_t nb = applyMove(b, dir, &gained);
      if (nb == b) { fprintf(stderr, "engine returned a no-op move\n"); return 1; }
      score += gained;
      b = spawn(nb, rng);
      ++moves;
      if (a.maxMoves && moves >= a.maxMoves) break;
    }
    AI_Release(ai);
    int mt = maxRank(b);
    for (int r = 11; r <= mt; ++r) ++reached[r];
    scores.push_back(score);
    double mpm = moves ? aiMs / moves : 0;
    msPerMove.push_back(mpm);
    if (csv) fprintf(csv, "%d,%llu,%d,%d,%d,%d,%.1f,%.4f\n", g, (unsigned long long)seed, a.depth, score, 1 << mt,
                     moves, aiMs, mpm);
    fprintf(stderr, "  game %d seed %llu: score %d max %d moves %d %.3f ms/move\n", g, (unsigned long long)seed,
            score, 1 << mt, moves, mpm);
  }
  if (csv) fclose(csv);
  double sum = 0;
  for (double s : scores) sum += s;
  printf("games=%d depth=%d seed=%llu mean_score=%.0f median_score=%.0f "
         "reach2048=%d reach4096=%d reach8192=%d reach16384=%d reach32768=%d "
         "median_ms_per_move=%.4f mean_ms_per_move=%.4f\n",
         a.games, a.depth, (unsigned long long)a.seed, sum / scores.size(), percentile(scores, 0.5), reached[11],
         reached[12], reached[13], reached[14], reached[15], percentile(msPerMove, 0.5),
         [&] { double s = 0; for (double m : msPerMove) s += m; return s / msPerMove.size(); }());
  return 0;
}

// Fixed positions: sampled from a deterministic game played by a fixed simple policy
// (first legal move in the order left, down, right, up, which builds realistic
// corner-heavy boards without depending on the engine under test).
std::vector<uint64_t> fixedPositions(int count, uint64_t seed) {
  std::vector<uint64_t> out;
  Rng rng(seed);
  uint64_t b = spawn(spawn(0, rng), rng);
  const int order[4] = {3, 2, 1, 0};
  while ((int)out.size() < count) {
    bool moved = false;
    for (int d : order) {
      int s = 0;
      uint64_t nb = applyMove(b, d, &s);
      if (nb != b) { b = spawn(nb, rng); moved = true; break; }
    }
    if (!moved) b = spawn(spawn(0, rng), rng); // game over: restart
    if (rng.below(3) == 0) out.push_back(b);
  }
  return out;
}

int runPositions(const Args &a) {
  std::vector<uint64_t> pos = fixedPositions(a.count, a.seed);
  FILE *csv = a.csv.empty() ? nullptr : fopen(a.csv.c_str(), "w");
  if (csv) fprintf(csv, "index,board,depth,move,ms\n");
  void *ai = AI_Init(a.depth);
  std::vector<double> ms;
  double total = 0;
  for (size_t i = 0; i < pos.size(); ++i) {
    auto t0 = Clock::now();
    int dir = AI_GetBestMove(ai, pos[i]);
    double m = std::chrono::duration<double, std::milli>(Clock::now() - t0).count();
    ms.push_back(m);
    total += m;
    if (csv) fprintf(csv, "%zu,0x%016llx,%d,%d,%.4f\n", i, (unsigned long long)pos[i], a.depth, dir, m);
  }
  AI_Release(ai);
  if (csv) fclose(csv);
  printf("positions=%zu depth=%d seed=%llu total_ms=%.1f median_ms=%.4f p90_ms=%.4f\n", pos.size(), a.depth,
         (unsigned long long)a.seed, total, percentile(ms, 0.5), percentile(ms, 0.9));
  return 0;
}

} // namespace

int main(int argc, char **argv) {
  buildTables();
  Args a = parse(argc, argv);
  auto t0 = Clock::now();
  void *warm = AI_Init(a.depth); // first init builds static tables; keep it out of game timing
  AI_Release(warm);
  fprintf(stderr, "init %.1f ms\n", std::chrono::duration<double, std::milli>(Clock::now() - t0).count());
  if (a.mode == "games") return runGames(a);
  if (a.mode == "positions") return runPositions(a);
  fprintf(stderr, "usage: bench (games|positions) [--depth N] [--games N] [--count N] [--seed N] [--csv FILE]\n");
  return 2;
}
