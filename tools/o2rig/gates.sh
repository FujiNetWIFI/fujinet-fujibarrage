#!/usr/bin/env bash
# gates.sh [NAME...] -- the Odyssey 2 live, a scenario of tools/o2sim/scenes
# each, side by side (tools/o2rig/rig.sh, a folder each under build/), what
# the console holds held to what the server sent and every recorded picture to
# what it holds (cmd/o2check). With no names, all of them, eight at a time
# (JOBS; they run in real time and must not be starved). Pictures and logs:
# build/o2-out/NAME. NAMEpal: on the PAL console; goNAME, goNAMEpal: on
# FujiNet Go Odyssey 2 Desktop's core (tools/o2go/build.sh first; the
# console's bios.rom and font.bin in build/o2go-roms, or there are no words).
#
# game (two rounds with the shop) short (to the results) full (ten tanks) weapons (every bot armed,
# mayhem) menus names title fresh (the image as it ships: make o2 first) reset config nosrv; the link: drop garble cut
# stall
set -u
cd "$(dirname "$0")/../.."
HERE=$PWD OUT=$PWD/build/o2-out
mkdir -p "$OUT"
DEFSRV=127.0.0.1:9914 OUT=$HERE/build/o2-rig R2R=$HERE/build/o2-rig bash src/o2/build.sh > "$OUT/build.log" 2>&1 || { tail -20 "$OUT/build.log"; exit 1; }
proxy() { echo "python3 $HERE/tools/rigs/$1proxy.py 9915 9914 ${2:-}"; }

run() { # NAME SCENE [VAR=value...]
    local name=$1 scene=$2 out=$OUT/$1
    shift 2
    [ -z "$GO" ] || set -- O2SIM_GO=1 O2SIM_ROMS="$HERE/build/o2go-roms" "$@"
    [ -z "$PAL" ] || set -- O2SIM_MACHINE=videopac "$@"
    rm -rf "$out"
    env ROM="$HERE/build/o2-rig/barrage.bin" LSTDIR="$HERE/build/o2-rig" O2SIM_SECONDS=600 \
        DEVSET=tanks=3,rounds=1,timer=0,tier=0,kit=1 "$@" RIG="$HERE/build/rig-o2-$name" \
        timeout -k 5 700 bash tools/o2rig/rig.sh "tools/o2sim/scenes/$scene.txt" "$out" > "$out.log" 2>&1
    { echo "== $name: $?"; grep -v "\.png$\|^UNTIL\|^$" "$out.log" | tail -14; grep -c "after" "$out.log" | sed 's/$/ waits ended/'; } > "$out.res"
}
one() {
    local name=$1 PAL= GO= base=${1#go}
    [ "$base" = "$name" ] || GO=1
    [ "${name%pal}" = "$name" ] || PAL=1
    case ${base%pal} in
    game) run "$name" game DEVSET=tanks=3,rounds=2,timer=0,tier=0,kit=1,arms=4 ;;
    full) run "$name" turns DEVSET=tanks=10,rounds=1,timer=0,tier=0,kit=1,arms=4 ;;
    weapons) run "$name" turns TABLE=dev2 DEVSET=tanks=6,rounds=1,timer=0,tier=0,kit=1,arms=4,mode=1 ;;
    short) run "$name" short DEVSET=tanks=2,rounds=2,timer=0,tier=0,kit=1,arms=4,stall=1 ;;
    turns) run "$name" turns ;;
    menus) run "$name" menus DEVSET=tanks=3,rounds=1,timer=0,tier=0,kit=1,arms=4 ;;
    names) run "$name" names NAME= ROOM= ;;
    title) run "$name" title ROOM= ;;
    fresh) run "$name" fresh ROM="$HERE/r2r/o2/barrage.bin" LSTDIR="$HERE/build/o2" ALIAS=fujinet.online NAME= ROOM= ;;
    reset) run "$name" reset ;;
    nosrv) run "$name" nosrv VIA=9917 ;;
    config) run "$name" config CONFIG=1 ;;
    drop) run "$name" turns VIA=9915 EXTRA="$(proxy drop)" ;;
    garble) run "$name" turns VIA=9915 EXTRA="$(proxy garble 25)" ;;
    cut) run "$name" turns VIA=9915 EXTRA="$(proxy cut 40)" ;;
    stall) run "$name" turns VIA=9915 EXTRA="$(proxy stall "30 12")" ;;
    *) echo "gates.sh: no scenario $name"; return ;;
    esac
}
main() {
    [ $# -gt 0 ] || set -- game short shortpal gamepal gogame full fullpal weapons menus names title titlepal fresh freshpal reset resetpal config nosrv drop garble cut stall
    for name in "$@"; do
        while [ "$(jobs -rp | wc -l)" -ge "${JOBS:-8}" ]; do wait -n; done
        one "$name" &
    done
    wait
    for name in "$@"; do cat "$OUT/$name.res" 2>/dev/null; done
}
main "$@"; exit # (read whole before it runs: it may be edited meanwhile)
