#!/bin/bash
# Run a set of measurements sequentially (one VM at a time).
#
#   ./matrix.sh baseline              BASELINE_MEM MiB, zram off, all scenarios, BASELINE_RUNS runs
#   ./matrix.sh 1536 2048 2560 3072   given sizes x SCENARIOS x ZRAMS x RUNS
#
# Already finished runs (meta.json exists) are skipped, so it can be resumed.
# Narrow the matrix via env, e.g.: SCENARIOS=headless ZRAMS=on RUNS=1 ./matrix.sh 2048
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
source ./config.env

[ $# -ge 1 ] || { sed -n 2,9p "$0"; exit 2; }

if [ "$1" = baseline ]; then
  for run in $(seq 1 "$BASELINE_RUNS"); do
    for scenario in $SCENARIOS; do
      ./run.sh "$scenario" off "$BASELINE_MEM" "$run"
    done
  done
  exit 0
fi

for m in "$@"; do
  [[ $m =~ ^[0-9]+$ ]] || { echo "not a MiB value: $m" >&2; exit 2; }
  (( m % 512 == 0 )) || echo "warning: $m is not a multiple of 512" >&2
done

# run index outermost: a complete (partial) picture appears early and
# slow network periods spread over all sizes instead of hitting one
for run in $(seq 1 "$RUNS"); do
  for m in "$@"; do
    for scenario in $SCENARIOS; do
      for zram in $ZRAMS; do
        ./run.sh "$scenario" "$zram" "$m" "$run"
      done
    done
  done
done
