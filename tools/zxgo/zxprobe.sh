#!/usr/bin/env bash
# zxprobe.sh OUTDIR STEPS -- tools/zxgo/zxprobe (the FujiNet Go Spectrum
# desktop's core, its in-process FujiNet) against a private barraged in a
# network namespace (never the production server: fujinet.online isn't even
# reachable from it). The 2600's tools/a26sim/stella/kprobe.sh for the ZX.
# Env:
#   TAP      the tape (default r2r/zxspectrum-stats/barrage.tap: make zxspectrum STATS=1);
#            its .map beside it
#   DEVSET   barraged -devset (default tanks=10,rounds=2,order=robin,timer=10,kit=1,tier=6)
#   SEED     barraged -seed (default 7)
#   NAME     the name appkey (default ZX); ROOM the room appkey
#            (default tcp://127.0.0.1:9913/?table=dev1)
#   NETEM    "delay 30ms 5ms": an internet on the server's port, each way
#   EXTRA    a command run in the namespace after the server ($SRVPID), e.g.
#            a tools/rigs proxy (ROOM then names its port)
#   TMO      seconds before the probe is stopped (default 900)
#   FNLIB    libfujinet (default the desktop's tools/fujinet/work/out/libfujinet.so)
# Then tools/zxgo/lagreport.py OUTDIR.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "$1")
STEPS=$(realpath -m "$2")
TAP=$(realpath -m "${TAP:-$HERE/r2r/zxspectrum-stats/barrage.tap}")
MAP=${TAP%.tap}.map
FNLIB=$(realpath -m "${FNLIB:-$HOME/Workspace/fujinet-go-spectrum-desktop/tools/fujinet/work/out/libfujinet.so}")
DEVSET=${DEVSET-tanks=10,rounds=2,order=robin,timer=10,kit=1,tier=6}
[ -f "$TAP" ] && [ -f "$MAP" ] && [ -f "$STEPS" ] && [ -f "$FNLIB" ] || {
    echo "zxprobe.sh: need $TAP, $MAP, $STEPS, $FNLIB" >&2; exit 2; }
[ -x "$HERE/tools/zxgo/zxprobe" ] || "$HERE/tools/zxgo/build.sh"
rm -rf "$OUT"; mkdir -p "$OUT"
cp "$TAP" "$OUT/barrage.tap"            # (the run's own: blockcheck.py, hudcheck.py read its map)
cp "$MAP" "$OUT/barrage.map"
TAP=$OUT/barrage.tap MAP=$OUT/barrage.map
( cd "$HERE/server" && go build -o "$OUT/barraged" ./cmd/barraged )
export OUT TAP MAP STEPS FNLIB DEVSET HERE NETEM="${NETEM:-}" EXTRA="${EXTRA:-}" TMO="${TMO:-900}"
export SEED="${SEED:-7}" NAMCO="$HERE/gfx/coco/namco.bin"
exec unshare -rn bash -c '
    ip link set lo up
    if [ -n "$NETEM" ]; then
        tc qdisc add dev lo root handle 1: prio bands 4
        tc qdisc add dev lo parent 1:4 handle 40: netem $NETEM
        tc filter add dev lo parent 1: protocol ip prio 1 u32 match ip dport 9913 0xffff flowid 1:4
        tc filter add dev lo parent 1: protocol ip prio 1 u32 match ip sport 9913 0xffff flowid 1:4
    fi
    "$OUT/barraged" -stream :9913 -seed "$SEED" -devset "$DEVSET" > "$OUT/server.log" 2>&1 &
    export SRVPID=$!
    trap "kill -9 \$(jobs -p) 2>/dev/null; true" EXIT
    for i in $(seq 40); do ss -ltn | grep -q ":9913 " && break; sleep 0.25; done
    if [ -n "$EXTRA" ]; then bash -c "$EXTRA" > "$OUT/extra.log" 2>&1 & fi
    SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy timeout -s KILL "$TMO" \
        "$HERE/tools/zxgo/zxprobe" "$OUT" "$MAP" "$TAP" "$FNLIB" "$STEPS" \
        > "$OUT/stdout.txt" 2>&1 || true
    tail -n 4 "$OUT/probe.txt"
'
