# ./two.sh BEFORE NOW: peak memory and the best time of two compilers' programs
set -e; cd "$(dirname "$0")"; T=$(mktemp -d); lscpu | grep 'Model name'; clang -O1 peak.c -o $T/peak
for w in before:$1 now:$2; do for p in fill look loops many; do ${w#*:} exe $p.wyv -o $T/$p-${w%%:*}; done; ${w#*:} exe a2/main.wyv -o $T/a-${w%%:*}; done
printf '' > /tmp/in
for r in 1 2 3; do for p in fill look many; do printf '%-18s' $p; for w in before now; do $T/peak $T/$p-$w; done; echo; done; done
for w in before now; do /usr/bin/time -f "many $w: %F large and %R small faults, %U s user, %S s system" $T/many-$w > /dev/null; done
sudo sysctl -q kernel.perf_event_paranoid=0 2>/dev/null || true
for r in 1 2 3; do for w in before now; do echo "loops $w $($T/loops-$w | tr '\n' ' ')"; done; done
for j in "words 7 50000" "words 7 50000" "words 7 100000" "words 7 200000" "words 7 500000" "json 7 2000" "json 7 20000" "csv 7 20000" "csv 7 200000" "sort 7 100000" "markdown 7 2000" "markdown 7 20000" "squeeze 7 2000" "snapshots 7 2000" "lru 7 20000"; do for r in 1 2; do printf "$j\n\n" > /tmp/in; printf '%-18s' "$j"; for w in before now; do $T/peak $T/a-$w; done; echo; done; done
printf "words 7 50000\n\n" > /tmp/in; for w in before now; do /usr/bin/time -f "words 50000 $w: %R faults" $T/a-$w < /tmp/in > /dev/null; done
