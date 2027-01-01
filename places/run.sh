# ./run.sh BEFORE NOW SOURCES: where should arrays get a place of their own?
set -e; cd "$(dirname "$0")"; B=$1; W=$2; S=$3; T=$(mktemp -d)
read -r thp < /sys/kernel/mm/transparent_hugepage/enabled; echo "$thp"; lscpu | grep 'Model name'; clang --version | sed -n 1p
clang -O1 peak.c -o $T/peak
$B exe a2/main.wyv -o $T/a-before
V="524288-1048576 524288-524288 524288-131072 1048576-262144 1048576-65536 2097152-524288"
for l in large; do for v in $V; do t=${v%-*}; L=${v#*-}; s=$T/s-$l-$v; cp -R $S $s
perl -0pi -e 's/%huge = icmp ugt i64 %up, 1099511627776/%huge.0 = icmp ugt i64 %up, 1099511627776\n  %little = icmp ult i64 %up, '$t'\n  %huge = or i1 %huge.0, %little/' $s/pool_place.ll
grep -q "%little = icmp ult i64 %up, $t" $s/pool_place.ll
if [ $l = large ]; then perl -0pi -e 's/%large = icmp uge i64 %had, 4194304/%large = icmp uge i64 %had, '$L'/; s/%more = add i64 %up, 4159\n  %whole = and i64 %more, -4096/%more = add i64 %up, 2097215\n  %whole = and i64 %more, -2097152/' $s/pool_place.ll; grep -q 2097215 $s/pool_place.ll; fi
WYVE_SOURCES=$s $W exe a2/main.wyv -o $T/a-$l-$v; done; done
for l in large again; do echo; echo "pages: $l"; printf '%-18s' ""; for w in before $V; do printf '%-21s' $w; done; echo
for j in "words 7 50000" "words 7 500000" "json 7 2000" "json 7 20000" "csv 7 20000" "csv 7 200000" "sort 7 100000" "sort 7 1000000" "markdown 7 2000" "markdown 7 20000" "squeeze 7 2000" "snapshots 7 2000" "lru 7 20000"; do printf "$j\n\n" > /tmp/in; printf '%-18s' "$j"; $T/peak $T/a-before; for w in $V; do $T/peak $T/a-large-$w; done; echo; done; done
