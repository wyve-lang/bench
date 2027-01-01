# ./two.sh BEFORE NOW: peak memory and the best time of two compilers' programs
set -e; cd "$(dirname "$0")"; T=$(mktemp -d); lscpu | grep 'Model name'; clang -O1 peak.c -o $T/peak
for w in before:$1 now:$2; do for p in base64 short; do ${w#*:} exe $p.wyv -o $T/$p-${w%%:*}; done; done
printf '' > /tmp/in
for r in 1 2 3 4 5; do printf "%-10s" base64; for w in before now; do $T/peak $T/base64-$w; done; echo; done
for r in 1 2; do for w in before now; do echo "== short, $w"; $T/short-$w; done; done
