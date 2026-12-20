#!/usr/bin/env bash
# bench_shards.sh BIN LABEL DEPTH GAMES SHARDS [BASE_SEED]
# Results go to $OUT_DIR (default bench-results)/LABEL-dDEPTH/all.csv.
# Plays GAMES seeded games split over SHARDS parallel processes; seeds BASE..BASE+GAMES-1.
set -euo pipefail
BIN=$1; LABEL=$2; DEPTH=$3; GAMES=$4; SHARDS=$5; BASE=${6:-1000}
OUT=${OUT_DIR:-bench-results}/$LABEL-d$DEPTH
mkdir -p "$OUT"
PER=$(( (GAMES + SHARDS - 1) / SHARDS ))
pids=()
for ((k = 0; k < SHARDS; k++)); do
  start=$(( BASE + k * PER ))
  n=$PER
  last=$(( BASE + GAMES ))
  (( start >= last )) && break
  (( start + n > last )) && n=$(( last - start ))
  "$BIN" games --depth "$DEPTH" --games "$n" --seed "$start" --csv "$OUT/shard$k.csv" > "$OUT/shard$k.txt" 2> "$OUT/shard$k.log" &
  pids+=($!)
done
for p in "${pids[@]}"; do wait "$p"; done
{ head -1 "$OUT/shard0.csv"; for f in "$OUT"/shard*.csv; do tail -n +2 "$f"; done; } > "$OUT/all.csv"
echo "done $LABEL depth $DEPTH: $(($(wc -l < "$OUT/all.csv") - 1)) games -> $OUT/all.csv"
