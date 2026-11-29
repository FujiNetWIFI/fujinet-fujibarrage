#!/bin/sh
# spike.sh SKYK DIRTK NOPS OUTDIR -- build src/coleco/spike0.asm into OUTDIR/spike.rom + spike.map
set -e
here=$(cd "$(dirname "$0")/../.." && pwd)
out=$4
mkdir -p "$out" "$here/gen/coleco"
python3 -I "$here/tools/coleco/mkstyles.py" "$here/gen/coleco/styles.inc"
cd "$here"
if [ -n "$COLT" ]; then python3 -I tools/coleco/mkcols.py gen/coleco/coldata.inc; fi
tools/z80/z88dk z80asm -b -m -Isrc/coleco -Igen/coleco -DSKYK=$1 -DDIRTK=$2 -DNOPS=$3 ${BENCH:+-DBENCH=$BENCH} ${ELLT:+-DELLT=1} ${COLT:+-DCOLT=1} -o"$out/spike.bin" src/coleco/spike0.asm </dev/null
head -c 32768 /dev/zero > "$out/spike.rom"
dd if="$out/spike.bin" of="$out/spike.rom" conv=notrunc 2>/dev/null
