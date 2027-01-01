# ./two.sh BEFORE NOW: peak memory and the best time of two compilers' programs
set -e; cd "$(dirname "$0")"; T=$(mktemp -d); lscpu | grep 'Model name'; clang -O1 peak.c -o $T/peak
for w in before:$1 now:$2; do ${w#*:} exe a2/main.wyv -o $T/a-${w%%:*}; ${w#*:} exe churn.wyv -o $T/c-${w%%:*}; done
printf '' > /tmp/in
for r in 1 2; do printf '%-18s' churn; for w in before now; do $T/peak $T/c-$w; done; echo; done
for j in "words 7 50000" "words 7 500000" "json 7 2000" "json 7 20000" "csv 7 20000" "csv 7 200000" "sort 7 1000000" "markdown 7 2000" "markdown 7 20000" "squeeze 7 2000" "snapshots 7 2000" "lru 7 20000"; do for r in 1 2; do printf "$j\n\n" > /tmp/in; printf '%-18s' "$j"; for w in before now; do $T/peak $T/a-$w; done; echo; done; done
