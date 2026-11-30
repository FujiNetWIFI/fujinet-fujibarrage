#!/bin/bash
# harness.sh [-flat] [-seed N] WEAPON OUTDIR -- build src/coleco/harness.asm with the Adam's
# player, make the weapon's fixture (refview), play it in colrun (SGM RAM), and compare the
# VRAM picture with refview's (tools/coleco/harnesscheck.py): exactness and lag.
# Run `make adam TEST=1`-free: only refview and the z80asm are needed.
set -e
here=$(cd "$(dirname "$0")/../.." && pwd)
cd "$here"
extra=(); seed=5
while [ "${1#-}" != "$1" ]; do
  case $1 in -flat) extra+=(-flat); shift;; -shield) extra+=(-shield "$2"); shift 2;; -seed) seed=$2; shift 2;; *) extra+=("$1"); shift;; esac
done
w=$1; out=$2
[ -n "$HBUF" ] && extra+=(-buf "$HBUF")        # the script buffer: 576 in the VRAM-script mode (the client)
mkdir -p "$out" gen/coleco
python3 -I tools/coleco/mkstyles.py gen/coleco/styles.inc
if [ ! -f "$out/../harness.rom" ] || [ -n "$REBUILD" ]; then
  tools/z80/z88dk z80asm -b -m -split-bin -Isrc/coleco -Isrc/z80 -Igen/coleco $HFLAGS -o"$out/../h.bin" \
     src/coleco/harness.asm src/z80/ply.asm src/z80/trk.asm src/z80/ops.asm </dev/null
  ls "$out/.." | grep -q "h_code_user.bin" || ls "$out/.."
  head -c 32768 /dev/zero > "$out/../harness.rom"
  dd if="$out/../h_code_user.bin" of="$out/../harness.rom" conv=notrunc 2>/dev/null
fi
python3 -I - "$w" "$out" "$seed" "${extra[@]}" <<'P'
import os, sys
sys.path.insert(0, "tools/adamsim")
import fixture
w, out, seed, extra = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
frames = fixture.make(out, ["-seed", seed, "-weapon", w] + extra)
open(os.path.join(out, "frames.txt"), "w").write(str(frames))
P
cat > "$out/run.sc" <<S
until hook+1 0xC3 900
load fix_ram $out/fix.bin
serve hook $out
vbi vbi
poke hook 0x5A
until hook 0xDD 40000
peekw played
regs
vram vram.bin
guard
S
COLRUN_SGM=1 COLRUN_NOGUARD=1 timeout ${TIMEOUT:-1200} tools/colsim/colrun "$out/../harness.rom" "$out/../h.map" "$out/run.sc" "$out" </dev/null | tee "$out/run.log" | grep -E "^played|cycles|guard"
python3 -I tools/coleco/harnesscheck.py "$out" "$w"
