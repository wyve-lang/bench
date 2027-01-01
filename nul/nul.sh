#!/bin/sh
export WYVE_CACHE=/tmp/c; cp -R /f /tmp/f; cd /tmp/f
/bin-w/wyvec build main.wyv -o /tmp/a.ll || exit 1
perl -pe 's/^(define (?!.*null_pointer_is_valid).*?) nounwind/$1 nounwind null_pointer_is_valid/' /tmp/a.ll > /tmp/b.ll
for k in a b; do clang -O3 -mcpu=native -mllvm -unroll-threshold=150 -mllvm -inlinehint-threshold=700 -Wno-override-module /tmp/$k.ll /w/mainc.c -lm -lpthread -o /tmp/$k || exit 1; ls -l /tmp/$k; done; cmp /tmp/a /tmp/b | cut -c1-80; for k in a b; do echo "$k: marked $(awk "/^define.*null_pointer_is_valid/{n++} END{print n}" /tmp/$k.ll), refused $(clang -O3 -c -Wno-override-module -Rpass-missed=inline /tmp/$k.ll -o /dev/null 2>&1 | awk "/nullptr definitions/{n++} END{print n+0}")"; done
[ -n "$QUICK" ] || python3 /w/lin4.py /tmp/a,/tmp/b
