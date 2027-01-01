# ./pad.sh BEFORE NOW: is squeeze the same code, and how much does its time go by where it lies?
set -e; cd "$(dirname "$0")"; T=$(mktemp -d); lscpu | grep 'Model name'; clang -O1 peak.c -o $T/peak
printf 'int WYVProgram_main(void);\nint main(void) { return WYVProgram_main(); }\n' > $T/main.c
for w in before:$1 now:$2; do n=${w%%:*}; (${w#*:} build a2/main.wyv -o $T/$n.ll && clang -O3 -mllvm -unroll-threshold=150 -mllvm -inlinehint-threshold=700 -Wno-override-module -c $T/$n.ll -o $T/$n.o) & done; wait
code() { objdump -d --no-show-raw-insn --no-addresses $T/$1.o | awk -v f="<$2>:" '$0==f{p=1;next} /^$/{p=0} p' | sed -E 's/[0-9a-f]+ <[^>]*>//; s/\/\/.*//; s/#.*//'; }
nm -S --size-sort $T/now.o | grep -i squeeze | awk '{print $NF, $2}'
for f in $(nm $T/now.o | grep ' [tT] Squeeze' | awk '{print $NF}'); do code before $f > $T/b.s; code now $f > $T/n.s; echo "$f: $(wc -l < $T/b.s) and $(wc -l < $T/n.s) lines, $(diff $T/b.s $T/n.s | grep -c '^[<>]' || true) differ"; done
for p in 0 64 192 448 1024 1984 3008 4032; do echo ".text; .p2align 6; .skip $p" > $T/p.s; clang -c $T/p.s -o $T/p.o; for n in before now; do clang $T/p.o $T/main.c $T/$n.o -lm -lpthread -o $T/$n-$p; done; done
for j in "squeeze 7 200000" "squeeze 7 2000000"; do printf "$j\n\n" > /tmp/in; for r in 1 2; do for p in 0 64 192 448 1024 1984 3008 4032; do printf '%-18s pad %-5s' "$j" $p; for n in before now; do $T/peak $T/$n-$p; done; echo; done; done; done
