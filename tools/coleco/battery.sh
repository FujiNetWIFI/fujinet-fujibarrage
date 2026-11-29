#!/bin/bash
# battery.sh -- every spike check: random plots/swaps, random ellipses, ellipses + a settle;
# prints one line per run (cycles, guard, mismatches). Run from anywhere.
cd "$(dirname "$0")/../.." || exit 1
run() { # label env... -- SKYK DIRTK NOPS
  local label=$1; shift
  local d=build/bat_$label
  env "${@:1:$#-3}" timeout 110 tools/coleco/spike.sh "${@: -3:1}" "${@: -2:1}" "${@: -1:1}" $d >/dev/null 2>&1 || { echo "$label: build fail"; return; }
  printf "until done 0xAA 6000\nvram vram.bin\nregs\nguard\n" > $d/run.sc
  local o; o=$(cd $d && COLRUN_NOGUARD=1 timeout 600 ../../tools/colsim/colrun spike.rom spike.map run.sc . </dev/null 2>&1 | grep -o "cycles [0-9]*\|guard: [0-9]* violations" | tr '\n' ' ')
  local k; k=$(cd $d && env "${@:1:$#-3}" python3 -I ../../tools/coleco/spikecheck.py "${@: -3:1}" "${@: -2:1}" "${@: -1:1}" vram.bin 2>&1 | tail -3 | tr '\n' ' ')
  echo "$label: $o| $k"
}
for cfg in "0 0" "2 4" "4 1" "5 2" "7 6"; do set -- $cfg; run plot_$1_$2 X=1 $1 $2 1500; done
for cfg in "1 0" "2 4" "4 1" "5 2"; do set -- $cfg; run ell_$1_$2 ELLT=1 STALE_OK=1 $1 $2 150; done
for cfg in "1 0" "2 4" "4 1"; do set -- $cfg; run col_$1_$2 ELLT=1 COLT=1 STALE_OK=1 $1 $2 40; done
