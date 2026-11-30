#!/bin/bash
# hprof.sh [-flat] W -- a cycle profile of weapon W's shot in the harness, by routine
# (the codec's, the player's: ply, trk, ops). Needs build/h/harness.rom + h.map (gate.sh/harness.sh made them).
cd "$(dirname "$0")/../.." || exit 1
ex=(); [ "$1" = -flat ] && { ex=(-flat); shift; }
w=$1; d=build/h/prof_$w${ex:+f}
mkdir -p $d
python3 -I - "$w" "$d" "${ex[@]}" <<'P'
import os, sys
sys.path.insert(0, "tools/adamsim")
import fixture
w, out, extra = sys.argv[1], sys.argv[2], sys.argv[3:]
fixture.make(out, ["-seed", "5", "-weapon", w] + extra)
P
cat > $d/run.sc <<S
until hook+1 0xC3 900
load fix_ram $d/fix.bin
serve hook $d
vbi vbi
poke hook 0x5A
hist hist.txt ${FRAMES:-900}
S
COLRUN_SGM=1 COLRUN_NOGUARD=1 tools/colsim/colrun build/h/harness.rom build/h/h.map $d/run.sc $d </dev/null >/dev/null
python3 -I tools/coleco/prof.py build/h/h.map $d/hist.txt
