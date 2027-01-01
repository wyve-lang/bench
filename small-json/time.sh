#!/bin/bash
# time.sh BEFORE AFTER: the least time of 15 runs in turn, for each kind of work with small JSON, built so that the code lies at two places
names=("build 3 values, write" "build, read back, write" "read 100 bytes, 1 field" "read 100 bytes, 2 fields, write" "read 300 bytes, 2 fields" "read 300 bytes, change, write" "array of 10, read each")
for k in 0 1 2 3 4 5 6; do
  declare -A least; for v in "$1" "$2"; do for pad in 0 64; do least[$v-$pad]=999999999999; done; done
  for r in $(seq 15); do for v in "$1" "$2"; do for pad in 0 64; do
    a=$(date +%s%N); /tmp/$v-$pad $k 1000000 > /tmp/out-$v; b=$(date +%s%N); t=$((b - a)); [ $t -lt ${least[$v-$pad]} ] && least[$v-$pad]=$t
  done; done; done
  cmp -s /tmp/out-$1 /tmp/out-$2 && same=same || same=DIFFERS
  for pad in 0 64; do awk -v n="${names[$k]}" -v p=$pad -v x=${least[$1-$pad]} -v y=${least[$2-$pad]} -v s=$same 'BEGIN { printf "SMALL %-32s at %2d  %7.1f -> %7.1f ms  %.3f  %s\n", n, p, x / 1e6, y / 1e6, y / x, s }'; done
done
