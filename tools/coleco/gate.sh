#!/bin/bash
# gate.sh [WEAPON...] -- the harness on every weapon (0-32) hilly, flat and with shields
# (I_SHIELD 42 on the even seats), 8 at a time: tools/coleco/harness.sh's line for each,
# then the worst lags. Output in build/h/g_<w>_<kind>.
cd "$(dirname "$0")/../.." || exit 1
ws="$*"; [ -z "$ws" ] && ws=$(seq 0 32)
REBUILD=1 tools/coleco/harness.sh 0 build/h/g_build </dev/null >/dev/null 2>&1   # the rom, once
for w in $ws; do for k in ${KINDS:-hilly flat shield}; do echo "$w $k"; done; done |
xargs -P "${J:-8}" -L1 bash -c '
  w=$0; k=$1; d=build/h/g_${w}_$k
  case $k in hilly) ex=();; flat) ex=(-flat);; shield) ex=(-shield 42);; esac
  TIMEOUT=2400 timeout 2500 tools/coleco/harness.sh "${ex[@]}" $w $d </dev/null > $d.log 2>&1
  echo "w$w $k: $(grep -h "^weapon" $d.log | tail -1)"' |
tee build/h/gate.txt
echo "== worst lags"
grep -o "lag -\?[0-9]* ([-0-9.]* s)" build/h/gate.txt | sort -t' ' -k2 -n -r | head -5
echo "== not exact"
grep -v "dirt 0 fire 0 px differ, 0 bad runs" build/h/gate.txt
