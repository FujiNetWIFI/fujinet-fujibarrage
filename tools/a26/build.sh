#!/usr/bin/env bash
# build.sh -- assemble the Atari 2600 FujiBarrage client: build/a26/barrage.bin
# (32K: fifteen 2K banks at $1000, then the fixed half).
# Env: FUJI_FIRMWARE (default ~/Workspace/fujinet-firmware: master's mailbox
# header is the one checkdefs compares against), PAL=1, OUT, SCENE (a refview
# directory for the spike's canned scene: made with refview if missing).
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT=$PWD
FUJI_FIRMWARE="${FUJI_FIRMWARE:-$HOME/Workspace/fujinet-firmware}"
VCS="$FUJI_FIRMWARE/pico/atari-2600"
AS=$HOME/asl/asl P2BIN=$HOME/asl/p2bin
OUT=${OUT:-build/a26${PAL:+-pal}}
SRC=src/atari2600
mkdir -p "$OUT"

python3 "$VCS/tools/checkdefs.py" "$VCS/firmware/include/fuji_mailbox.h" "$SRC/fujinet.inc" \
  --extra "FB_TCELL=FN_BLIT_TCELL,FB_PATH=FN_BLIT_PATH,FB_TEXT=FN_BLIT_TEXT,FNBGEN=FN_B_BLITGEN,FH_BSL=FN_HOT_BLIT_SL,FH_BSH=FN_HOT_BLIT_SH,FH_BDL=FN_HOT_BLIT_DL,FH_BDH=FN_HOT_BLIT_DH,FH_BCNT=FN_HOT_BLIT_CNT,FH_BGO=FN_HOT_BLIT_GO,FP_POPCH=FN_PATH_POPCH,FP_SEL0=FN_PATH_SEL0,FP_SEL1=FN_PATH_SEL1,FP_SEL2=FN_PATH_SEL2,FP_SEL3=FN_PATH_SEL3,FP_SEED=FN_PATH_SEED,FP_COMMIT=FN_PATH_COMMIT,FNTROW=FN_T_ROWS,FNTCLH=FN_T_CELL_H,FB_POKE=FN_BLIT_POKE,FB_PPOKE=FN_BLIT_PATHPOKE"

python3 tools/a26/mkfield.py "$OUT"

# the build's include path: generated files are found as ../../$OUT/x.inc
# from src/atari2600; the sources name ../../build/a26/, so OUT must be it
# or a sibling with a link
assemble() {   # NAME
    ( cd "$SRC" && "$AS" -q -L -i . -i "$ROOT/$OUT" ${PAL:+-D PAL=1} ${SHELLX:+-D SHELLX=$SHELLX} "$1.asm" )
    mv "$SRC/$1.p" "$OUT/$1.p"
    mv -f "$SRC/$1.lst" "$OUT/$1.lst"
}

assemble mtail
python3 tools/a26/mktail.py "$OUT/mtail.lst" \
    FNRW,FNARM,FNCHK,FNBEG,FNPB,FNPW,FNLNCH,FNGO,FNACK,FNROWA,FNCHR,FNSPC > "$OUT/tail.inc"
tail -1 "$OUT/tail.inc" | sed 's/^; */  tail: /'

# the field bank first: the scene needs its seam variants' addresses
assemble field
SCENE=${SCENE:-$OUT/rv}
if [ ! -f "$SCENE/shot1.px" ]; then
    ( cd server && go run ./cmd/refview -w 40 -h 80 -par 218 -buf 256 -tankw 2 -tankh 3 \
        -plat 19 -shots 1 -seed 5 -out "$ROOT/$SCENE" >/dev/null )
fi
python3 tools/a26/mkscene.py "$SCENE" "$OUT/field.lst" "$OUT/scene.inc" "${SHOOTER:-1}"

BANKS="boot field terrain - - - - - - - - - - - -"
parts=(); lsts=()
for b in $BANKS; do
    [ "$b" = "-" ] && b=stub
    [ "$b" = field ] || assemble "$b"
    python3 tools/a26/checkbanks.py "$OUT/$b.lst" $((0x1800)) "$b"
    "$P2BIN" "$OUT/$b.p" "$OUT/$b.bin" -r '$1000-$17FF' -l 0 >/dev/null
    parts+=("$OUT/$b.bin"); lsts+=("$OUT/$b.lst")
done
"$P2BIN" "$OUT/mtail.p" "$OUT/mtail.bin" -r '$1800-$1FFF' -l 0 >/dev/null
cat "${parts[@]}" "$OUT/mtail.bin" > "$OUT/barrage.bin"
size=$(stat -c%s "$OUT/barrage.bin")
printf 'FUJI' | dd of="$OUT/barrage.bin" bs=1 seek=$((size - 0x800 + 0x0710)) conv=notrunc status=none
echo "$OUT/barrage.bin: $size bytes"
python3 tools/a26/checkrom.py $(python3 tools/a26/dataranges.py "${lsts[@]}") "$OUT/barrage.bin"
python3 tools/a26/mkzp.py "$OUT/field.lst" "$OUT/zp.lua"
