#!/bin/bash
# build.sh -- the ColecoVision client: src/coleco/barrage.asm -> r2r/coleco/barrage.col
#   OUT=build/coleco (the sections, the map, the listing)   R2R=r2r/coleco
set -e
here=$(cd "$(dirname "$0")/../.." && pwd)
cd "$here"
OUT=${OUT:-build/coleco}
R2R=${R2R:-r2r/coleco}
mkdir -p "$OUT" "$R2R" gen/coleco
rm -f "$OUT"/barrage_*.bin "$OUT"/barrage.map     # (a section that is gone must not come back from an old build)
python3 -I tools/mkgfx_tms.py font gen/coleco/font.asm
python3 -I tools/coleco/mkstyles.py gen/coleco/styles.inc
python3 -I tools/coleco/mktanks.py gen/coleco/tanks.asm
python3 -I tools/mksfx_z80.py sfx gen/coleco/sfx.asm
python3 -I tools/mksfx_z80.py tunes gen/coleco/tunes.asm title=music/title.txt win=music/win.txt over=music/over.txt shop=music/shop.txt
SERVER=${SERVER:-fujinet.online:9913}
mkdir -p "$OUT"
printf 'defspec: defb   "N:TCP://%s/", 0\ndefurl: defb   "tcp://%s/?table=", 0\n' "$SERVER" "$SERVER" > gen/coleco/server.inc
( cd server && go run ./cmd/barraged -catalog "$here/$OUT/catalog.bin" -skill )   # (we say CAP_SKILL: the whole one)
python3 -I tools/coleco/mkcat.py "$OUT/catalog.bin" gen/coleco/cat.inc
tools/z80/z88dk z80asm -b -m -l -split-bin -Isrc/coleco -Isrc/z80 -Igen/coleco \
    -DSCRIPT_VRAM -DSCRIPT_V=15104 -DNBLAST=6 -DNSETTLE=4 -DN=6 -DSLOTCLAMP=1 -DSND_OVERLAY=1 \
    -o"$OUT/barrage.bin" src/coleco/barrage.asm src/z80/ply.asm src/z80/trk.asm src/z80/ops.asm src/sound/snd.asm src/sn76489/sn.asm gen/coleco/sfx.asm gen/coleco/tunes.asm src/coleco/ramend.asm </dev/null
python3 -I tools/coleco/mkimage.py "$OUT/barrage" "$R2R/barrage.col"
python3 -I tools/coleco/checkram.py "$OUT/barrage.map"
cp "$OUT/barrage.map" "$R2R/barrage.map" 2>/dev/null || true
rm -f src/coleco/*.o src/coleco/*.lis src/z80/*.o src/z80/*.lis src/sound/*.o src/sound/*.lis src/sn76489/*.o src/sn76489/*.lis
