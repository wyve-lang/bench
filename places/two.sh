set -e; cd "$(dirname "$0")"; T=$(mktemp -d); lscpu | grep 'Model name'; clang -O1 peak.c -o $T/peak; which strace || sudo apt-get install -y -q strace > /dev/null 2>&1
for w in before:$1 now:$2; do ${w#*:} exe a2/main.wyv -o $T/a-${w%%:*}; done
for j in "words 7 50000" "words 7 100000" "words 7 200000"; do printf "$j\n\n" > /tmp/in
for w in before now before now; do $T/peak $T/a-$w; /usr/bin/time -f "$j $w: %R faults %U %S" $T/a-$w < /tmp/in > /dev/null; done
for w in before now; do strace -o $T/s-$w $T/a-$w < /tmp/in > /dev/null; echo "CALLS $w"; cut -d'(' -f1 $T/s-$w | sort | uniq -c | sort -rn | head -8; done
echo "TRACE now"; grep -v 'openat\|read(\|fstat\|mprotect' $T/s-now | tail -60; echo "TRACE before"; grep -v 'openat\|read(\|fstat\|mprotect' $T/s-before | tail -25; done
