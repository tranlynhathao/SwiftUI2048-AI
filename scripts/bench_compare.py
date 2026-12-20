"""bench_compare.py BASE.csv [CAND.csv]  — summary of one run, or paired comparison of two runs on the same seeds.

Strength: mean/median score, share of games reaching each tile, with 95% Wilson intervals.
Paired: mean score difference (cand - base) over common seeds with a 95% bootstrap interval,
and the difference in reach-16384 / reach-8192 rates with a paired bootstrap interval.
"""
import csv, math, random, sys, statistics as st

def load(p):
    with open(p) as f:
        return {int(r["seed"]): r for r in csv.DictReader(f)}

def wilson(k, n, z=1.96):
    if n == 0: return (0, 0)
    p = k / n; d = 1 + z * z / n
    c = (p + z * z / (2 * n)) / d; h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return (c - h, c + h)

def summary(name, rows):
    rs = list(rows.values()); n = len(rs)
    sc = [int(r["score"]) for r in rs]; mt = [int(r["max_tile"]) for r in rs]
    ms = [float(r["ms_per_move"]) for r in rs]; mv = [int(r["moves"]) for r in rs]
    out = [f"{name}: n={n} mean_score={st.mean(sc):.0f} median_score={st.median(sc):.0f} "
           f"mean_moves={st.mean(mv):.0f} median_ms/move={st.median(ms):.4f} mean_ms/move={st.mean(ms):.4f}"]
    for t in (2048, 4096, 8192, 16384, 32768):
        k = sum(1 for m in mt if m >= t); lo, hi = wilson(k, n)
        out.append(f"   reach {t:>5}: {k:3d}/{n} = {100*k/n:5.1f}%  (95% CI {100*lo:4.1f}-{100*hi:4.1f})")
    return "\n".join(out)

def paired(a, b, iters=10000, seed=1):
    seeds = sorted(set(a) & set(b)); rnd = random.Random(seed)
    d = [int(b[s]["score"]) - int(a[s]["score"]) for s in seeds]
    def boot(vals):
        n = len(vals); ms = sorted(st.mean(rnd.choice(vals) for _ in range(n)) for _ in range(iters))
        return ms[int(0.025 * iters)], ms[int(0.975 * iters)]
    lo, hi = boot(d)
    lines = [f"paired over {len(seeds)} seeds: mean score diff (cand-base) = {st.mean(d):+.0f}  95% bootstrap CI [{lo:+.0f}, {hi:+.0f}]"]
    for t in (8192, 16384):
        dd = [(int(b[s]["max_tile"]) >= t) - (int(a[s]["max_tile"]) >= t) for s in seeds]
        lo, hi = boot(dd)
        lines.append(f"   reach {t} rate diff = {100*st.mean(dd):+.1f} pts  95% CI [{100*lo:+.1f}, {100*hi:+.1f}]")
    ma = st.median(float(a[s]["ms_per_move"]) for s in seeds); mb = st.median(float(b[s]["ms_per_move"]) for s in seeds)
    lines.append(f"   median ms/move base {ma:.4f} -> cand {mb:.4f}  (x{ma/mb:.2f} faster)" if mb else "")
    return "\n".join(lines)

if __name__ == "__main__":
    a = load(sys.argv[1]); print(summary(sys.argv[1].split("/results/")[-1], a))
    if len(sys.argv) > 2:
        b = load(sys.argv[2]); print(summary(sys.argv[2].split("/results/")[-1], b)); print(paired(a, b))
