#!/usr/bin/env bash
# build.sh [NAME] -- FujiBarrage for the Challenger 1P with the FujiNet card:
# both screen layouts and the boot track on one disk, r2r/osic1p/NAME.65d
# (default barrage).
#
# Each layout (OSI_LAYOUT 24: the 24x24 screen, 48: the 48x12) is a program
# of its own: a resident part and two overlays (src/osic1p/ovl.s), ROOM (the
# text screens) and FIELD (the field), each a file of the link. The link is
# made twice: first to learn the overlays' sizes, then with their window
# (the larger one's pages) under the C stack. boot.s loads the resident part
# of the layout CONFIG saved on the card; tools/osi/mkdisk.py fills in where
# everything lies.
#
#   SERVER=host:port   the server played when no room was saved (the Makefile's
#                      gen/server, remembered)
#   TEST=1             the offline test scenes (src/test.c) instead of the game
#   XFLAGS=...         more cc65 flags
# Needs cc65 (cl65, ca65, ld65) and python3; not fujinet-lib (src/osic1p/
# nstrans.c and fuji.c make its calls; src/osic1p/fujinet-fuji.h is the part
# of its header appkey.c uses).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../.." && pwd)
NAME=${1:-barrage}
cd "$REPO"
SFX=$([ "${TEST:-}" = 1 ] && echo -test || true)
B=build/osic1p$SFX
R=r2r/osic1p$SFX
mkdir -p "$B" "$R"
make -s gen/config.h ${SERVER:+SERVER=$SERVER}
# the sound's data (tools/mksfx_osi.py): the effects, the tunes
mkdir -p gen/osic1p
python3 -I tools/mksfx_osi.py gen/osic1p/sfx.s title=music/title.txt win=music/win.txt \
    over=music/over.txt shop=music/shop.txt > /dev/null

CFLAGS=(-t osic1p -g -Os -Cl -O --cpu 6502 -DONE_PROGRAM -DUSING_FUJINET_LIB=1
        -I src -I src/platform-specific -I src/test -I gen -I src/osic1p)
[ "${TEST:-}" = 1 ] && CFLAGS+=(-DTEST_SCENES -DNO_APPKEYS)
[ -n "${XFLAGS:-}" ] && CFLAGS+=($XFLAGS)
ROOM_FLAGS=(--code-name OVRCODE --rodata-name OVRRODATA $(python3 -I tools/osi/mkovl.py flags room))
FIELD_FLAGS=(--code-name OVFCODE --rodata-name OVFRODATA $(python3 -I tools/osi/mkovl.py flags field))

RESIDENT_C="src/main.c src/cat.c src/test.c src/osic1p/plat.c src/osic1p/input.c
            src/osic1p/nstrans.c src/osic1p/sound.c"
ROOM_C="src/menus.c src/room.c src/appkey.c src/osic1p/scr.c src/osic1p/fuji.c"
FIELD_C="src/play.c src/osic1p/field.c"
RESIDENT_S="src/osic1p/kb.s src/osic1p/nsfast.s src/osic1p/ovl.s src/osic1p/fld.s src/osic1p/pt.s
            src/osic1p/snd.s gen/osic1p/sfx.s"
FIELD_S="src/6502/ply.s src/6502/ops.s src/6502/trk.s"

for layout in 24 48; do
    O=$B/$layout
    rm -rf "$O"
    mkdir -p "$O"
    L=(-DOSI_LAYOUT=$layout)
    objs=()
    cc() {      # cc SRC FLAGS...
        local src=$1; shift
        local obj=$O/$(echo "$src" | tr / _).o
        cl65 "${CFLAGS[@]}" "${L[@]}" "$@" -c -o "$obj" "$src"
        objs+=("$obj")
    }
    as() {      # as SRC FLAGS...
        local src=$1; shift
        local obj=$O/$(echo "$src" | tr / _).o
        ca65 -t osic1p -I src -I src/6502 -I src/osic1p -D OSI_LAYOUT=$layout "$@" -o "$obj" "$src"
        objs+=("$obj")
    }
    for f in $RESIDENT_C; do cc "$f"; done
    cc src/net.c --bss-name LOWBSS      # (its buffers below the program: 3.3K)
    for f in $ROOM_C; do cc "$f" "${ROOM_FLAGS[@]}"; done
    for f in $FIELD_C; do cc "$f" "${FIELD_FLAGS[@]}"; done
    for f in $RESIDENT_S; do as "$f"; done
    for f in $FIELD_S; do as "$f" -D PLY_FAR; done
    python3 -I tools/osi/mkovl.py stubs "$O/stubs.s"
    as "$O/stubs.s"
    link() {    # link OVLSTART MAP
        ld65 -C src/osic1p/barrage.cfg -D __OVLSTART__="$1" -S 0x1000 -m "$2" -Ln "${2%.map}.lbl" -o "$O/barrage.bin" \
            "${objs[@]}" osic1p.lib
    }
    # pass 1: the sizes (the window as large as the RAM)
    link 0x1000 "$O/pass1.map"
    start=$(python3 -I tools/osi/ovlsize.py "$O/pass1.map")
    # pass 2: the window under the stack
    link "$start" "$B/barrage-$layout.map"
    python3 -I tools/osi/ovlsize.py "$B/barrage-$layout.map" --check "$start"
    for part in "" .room .field; do
        cp "$O/barrage.bin$part" "$B/b$layout.bin$part"
    done
done

ca65 -I tools/osi -o "$B/boot.o" tools/osi/boot.s
ld65 -C tools/osi/boot.cfg -S 0x0E00 -o "$B/boot.bin" "$B/boot.o"
python3 -I tools/osi/mkdisk.py "$B/boot.bin" "$B/b24.bin" "$B/b48.bin" "$R/$NAME.65d"
