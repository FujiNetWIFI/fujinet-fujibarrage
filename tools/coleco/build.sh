#!/bin/bash
# build.sh -- the ColecoVision client: src/coleco/barrage.asm -> r2r/coleco/barrage.col
#   OUT=build/coleco (the sections, the map, the listing)   R2R=r2r/coleco
set -e
here=$(cd "$(dirname "$0")/../.." && pwd)
cd "$here"
OUT=${OUT:-build/coleco}
R2R=${R2R:-r2r/coleco}
mkdir -p "$OUT" "$R2R" gen/coleco
python3 -I tools/mkgfx_tms.py font gen/coleco/font.asm
SERVER=${SERVER:-fujinet.online:9913}
mkdir -p "$OUT"
printf 'defspec: defb   "N:TCP://%s/", 0\ndefurl: defb   "tcp://%s/?table=", 0\n' "$SERVER" "$SERVER" > gen/coleco/server.inc
tools/z80/z88dk z80asm -b -m -l -split-bin -Isrc/coleco -Isrc/z80 -Igen/coleco -o"$OUT/barrage.bin" src/coleco/barrage.asm </dev/null
python3 -I tools/coleco/mkimage.py "$OUT/barrage" "$R2R/barrage.col"
cp "$OUT/barrage.map" "$R2R/barrage.map" 2>/dev/null || true
rm -f src/coleco/*.o src/coleco/*.lis
