#!/usr/bin/env bash
# kprobe.sh OUTDIR token... -- tools/a26sim/stella/kprobe (the Go 2600
# desktop's Stella core, its in-process FujiNet) against a private barraged
# in a network namespace (never the production server). Tokens: kprobe.c's.
# Env:
#   ROM      the image (default build/a26-rig/barrage.bin: DEFSRV 127.0.0.1:9913)
#   RT       a FujiNet runtime directory (libfujinet.so, data, fnconfig.ini,
#            SD; default build/st-rt/rt); its SD gets the appkeys
#   NAME     the name key (none: no key, the keyboard asks); TABLE the room
#            (none: no key, the room list); PORT the room key's port (9913:
#            the server; a proxy's, run by EXTRA, e.g. tools/rigs/cutproxy.py)
#   DEVSET   barraged -devset (default tanks=3,order=robin,timer=10,walls=3)
#   NETEM    "delay 30ms 5ms": an internet on the server's port, each way
#   EXTRA    a command run in the namespace after the server ($SRVPID)
#   TMO      seconds before the probe is stopped (default 600)
# Then tools/a26sim/stella/merge.py OUTDIR puts each frame pair together.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../../.." && pwd)
OUT=$(realpath -m "$1"); shift
RT=$(realpath -m "${RT:-$HERE/build/st-rt/rt}")
ROM=$(realpath -m "${ROM:-$HERE/build/a26-rig/barrage.bin}")
RIG=$(realpath -m "${RIG:-$HERE/build/rig-a26}")
DEVSET=${DEVSET-tanks=3,order=robin,timer=10,walls=3}
rm -rf "$OUT"; mkdir -p "$OUT" "$RT/SD/FujiNet"
rm -f "$RT/SD/FujiNet/00010100.key" "$RT/SD/FujiNet/00010113.key"
[ "${NAME:-ST26}" = none ] || printf '%s' "${NAME:-ST26}" > "$RT/SD/FujiNet/00010100.key"
[ "${TABLE:-dev1}" = none ] || printf '%s' "tcp://127.0.0.1:${PORT:-9913}/?table=${TABLE:-dev1}" > "$RT/SD/FujiNet/00010113.key"
( cd "$HERE/server" && go build -o "$RIG/barraged" ./cmd/barraged )
export OUT RT ROM RIG DEVSET HERE ARGS="$*" NETEM="${NETEM:-}" EXTRA="${EXTRA:-}" TMO="${TMO:-600}"
exec unshare -rn bash -c '
    ip link set lo up
    if [ -n "$NETEM" ]; then
        tc qdisc add dev lo root handle 1: prio bands 4
        tc qdisc add dev lo parent 1:4 handle 40: netem $NETEM
        tc filter add dev lo parent 1: protocol ip prio 1 u32 match ip dport 9913 0xffff flowid 1:4
        tc filter add dev lo parent 1: protocol ip prio 1 u32 match ip sport 9913 0xffff flowid 1:4
    fi
    "$RIG/barraged" -stream :9913 -seed 7 -devset "$DEVSET" > "$OUT/server.log" 2>&1 &
    export SRVPID=$!
    trap "kill -9 \$(jobs -p) 2>/dev/null; true" EXIT
    for i in $(seq 40); do ss -ltn | grep -q ":9913 " && break; sleep 0.25; done
    if [ -n "$EXTRA" ]; then bash -c "$EXTRA" > "$OUT/extra.log" 2>&1 & fi
    SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy FUJINET_LIB_DIR="$RT" timeout "$TMO" \
        stdbuf -oL "$HERE/tools/a26sim/stella/kprobe" "$OUT" "$ROM" "$RT/libfujinet.so" "$RT" $ARGS \
        > "$OUT/probe.txt" 2>&1 || true
'
