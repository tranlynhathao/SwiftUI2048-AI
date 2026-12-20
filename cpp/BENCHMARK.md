# Engine benchmark

This file compares the engine before and after the December 2026 rewrite (`board.hpp`, `move.hpp`, `heuristic.hpp`, `tables.hpp`, `hash.hpp`, `search.hpp`, `engine.hpp`). The rule for the rewrite was that the AI must not get weaker on the same games, and it does not.

## What changed

- **Move and heuristic tables are built once per process** (`tables.hpp`). Before, each `Move` and `Heuristic` object built its own 65,536-entry tables. Columns now move through precomputed column tables, so there is no transpose per column move. The move rules and heuristic weights are unchanged and copied verbatim.
- **Transposition table:** 16-byte entries instead of 24, allocated on the heap, and indexed by a 64-bit mix of the board instead of a clock-seeded Zobrist hash. Its size is set at build time: 2^22 entries (64 MiB) for the native apps and the CLI, and 2^21 entries (32 MiB) for WebAssembly (`WASM_TABLE_BITS`). The old table was 2^22 entries of 24 bytes (96 MiB), embedded in the object.
- **Chance nodes use float arithmetic,** where they used to promote to double.
- **New `AI_Analyze` / `Engine::Analyze`:** the same search, but it also reports every direction's value, the depth reached and the number of positions evaluated. The web page and the native apps show this as the ranked move list.
- **WebAssembly memory:** the module starts at 16 MiB and grows as needed (it used to reserve 128 MiB), and the stack is 1 MiB (it was 16 MiB).

The search itself (Expectimax, probability cut-off, iterative deepening on the number of states evaluated) is unchanged.

## Method

- **Games.** `scripts/bench_engine.cpp` plays games through the C ABI (`AIBridge.h`). It has its own slide/merge rules, scoring and tile spawning (90% 2, 10% 4), independent of the engine. Game *i* draws its tiles from seed 1000 + *i*, so the old and new engines face the same tile sequence until their moves differ ("common random numbers"). Depths 1 and 2 used 200 games each; depth 3 used 96. The games ran as 8 parallel processes (`scripts/bench_shards.sh`).
- **Baseline.** The old engine is commit 9681e78, with one change: its Zobrist table was seeded from the clock, so it was fixed to `std::mt19937(5489)` to make runs repeatable.
- **Comparison.** `scripts/bench_compare.py` reports the paired mean score difference over the same seeds and the paired difference in the share of games reaching 8192 and 16384, each with a 95% bootstrap interval (10,000 resamples).
- **Decision timing.** `bench positions` times the AI on 200 fixed positions (seed 7). The old and new engines alternated, five rounds each, on one process at a time, and the median of the five runs is reported. The machine was an Apple M1 (4 performance and 4 efficiency cores). Other work was running at the same time (load average about 25), so absolute times are approximate. The ratios come from interleaved runs.
- **Same decisions.** On the same 200 fixed positions, at depths 1, 2 and 3, the new engine picks the same move as the old one in 600 out of 600 cases.

## Strength (same seeds)

| Depth | Games | Mean score, old → new | Paired difference (95% CI) | Reach 16384, old → new | Paired difference (95% CI) |
|---|---|---|---|---|---|
| 1 | 200 | 205,842 → 201,707 | −4,135 (−20,347 to +12,494) | 40.0% → 38.0% | −2.0 pts (−10.0 to +5.5) |
| 2 | 200 | 287,017 → 291,792 | +4,775 (−17,009 to +26,058) | 66.0% → 68.0% | +2.0 pts (−6.0 to +10.0) |
| 3 | 96 | 320,016 → 347,462 | +27,446 (−669 to +56,833) | 69.8% → 86.5% | +16.7 pts (+7.3 to +26.0) |

The "new" column is the native build (2^22 entries). The WebAssembly table size (2^21 entries) gave similar results on the same seeds:

| Depth | Paired score difference (95% CI) | Reach 16384 difference (95% CI) |
|---|---|---|
| 1 | −4,256 (−20,412 to +12,345) | −1.0 pts (−9.0 to +7.0) |
| 2 | +6,867 (−12,727 to +25,814) | +4.5 pts (−3.0 to +12.0) |
| 3 | +24,297 (−9,190 to +58,313) | +10.4 pts (−1.0 to +21.9) |

At depths 1 and 2, every interval contains zero: no measurable difference in strength. At depth 3, the new engine reached 16384 in more games, and the interval excludes zero. This is one of several comparisons, so treat it as a likely improvement rather than a proven one. A plausible cause is that the new table is indexed better: with fewer collisions, the cache serves more positions. This has not been tested separately.

## Speed

Time per AI decision on the 200 fixed positions (median of five interleaved runs):

| Depth | Old median | New median | Old p90 | New p90 | Faster |
|---|---|---|---|---|---|
| 1 | 0.235 ms | 0.196 ms | 0.451 ms | 0.391 ms | 1.20× |
| 2 | 0.639 ms | 0.510 ms | 2.030 ms | 1.526 ms | 1.25× |
| 3 | 2.473 ms | 2.001 ms | 5.630 ms | 4.758 ms | 1.24× |

Over whole games, which contain more late-game positions, the median time per move was 1.00 → 0.44 ms (depth 1), 2.47 → 1.50 ms (depth 2) and 8.60 → 5.45 ms (depth 3). Those games ran in parallel on a busy machine, and the old and new runs did not share the same load, so treat these figures as indicative only.

## Memory

| Build | Old | New |
|---|---|---|
| Native, per AI instance | 96 MiB table inside the object | 64 MiB table on the heap |
| WebAssembly, per module instance | 128 MiB reserved at start | 16.0 MiB at start; 39.7 MiB after creating an AI, unchanged after 51 searches |

The WebAssembly figures were read from the module's linear memory (`WebAssembly.Memory`) in the Node build of the same module. The old figure is its `INITIAL_MEMORY` setting. The web page loads two module instances: one in the page for the board rules, which never creates an AI, and one in the worker for the search. Before, the two together reserved about 256 MiB. Now they use about 56 MiB.

## Tried and not adopted

**Root-level deepening.** In this variant, every root move is searched to the same depth before the moves are compared. It made decisions 2.6× faster, but over 200 games at depth 1 it showed no gain in strength: 16384 was reached in 37.0% vs 40.0% of games, a paired difference of −3.0 pts (−12.0 to +6.5). It was left out.

## Reproduce

```sh
# old engine: check out 9681e78 into old/ and fix its Zobrist seed as described above
clang++ -std=gnu++17 -O2 scripts/bench_engine.cpp old/cpp/AIBridge.cpp -o /tmp/bench_old
clang++ -std=gnu++17 -O2 -DAI2048_TABLE_BITS=22 scripts/bench_engine.cpp cpp/AIBridge.cpp -o /tmp/bench_new
scripts/bench_shards.sh /tmp/bench_old old 2 200 8
scripts/bench_shards.sh /tmp/bench_new new 2 200 8
python3 scripts/bench_compare.py bench-results/old-d2/all.csv bench-results/new-d2/all.csv
/tmp/bench_new positions --depth 2 --seed 7
```
