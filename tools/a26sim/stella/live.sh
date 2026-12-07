#!/usr/bin/env bash
# live.sh OUTDIR SECS [SNAPF] -- the 2600 client on the Go 2600 desktop's
# Stella core with its in-process FujiNet, against a private barraged in a
# namespace (never the production server). RT: a FujiNet runtime directory
# (the desktop's: libfujinet.so, data, fnconfig.ini, SD), default
# build/st-rt/rt; its SD gets the appkeys (name ST26, the dev1 room).
# ROM: build/a26-rig/barrage.bin (DEFSRV 127.0.0.1:9913). DEVSET as rig.sh.
# SNAPF=n,m,...: frames to save (PPMs).
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../../.." && pwd)
OUT=$(realpath -m "$1"); SECS=$2
RT=$(realpath -m "${RT:-$HERE/build/st-rt/rt}")
ROM=$(realpath -m "${ROM:-$HERE/build/a26-rig/barrage.bin}")
RIG=$(realpath -m "${RIG:-$HERE/build/rig-a26}")
DEVSET=${DEVSET-tanks=3,order=robin,timer=10,walls=3}
rm -rf "$OUT"; mkdir -p "$OUT" "$RT/SD/FujiNet"
printf '%s' "${NAME:-ST26}" > "$RT/SD/FujiNet/00010100.key"
printf '%s' "tcp://127.0.0.1:9913/?table=${TABLE:-dev1}" > "$RT/SD/FujiNet/00010113.key"
( cd "$HERE/server" && go build -o "$RIG/barraged" ./cmd/barraged )
export OUT SECS RT ROM RIG DEVSET HERE
exec unshare -rn bash -c '
    ip link set lo up
    "$RIG/barraged" -stream :9913 -seed 7 -devset "$DEVSET" > "$OUT/server.log" 2>&1 &
    srv=$!
    trap "kill -9 $srv 2>/dev/null; true" EXIT
    for i in $(seq 40); do ss -ltn | grep -q ":9913 " && break; sleep 0.25; done
    SDL_VIDEODRIVER=dummy FUJINET_LIB_DIR="$RT" SNAPF="${SNAPF:-}" \
        stdbuf -o0 "$HERE/tools/a26sim/stella/stprobe" "$OUT" "$ROM" "$SECS" "" "$RT/libfujinet.so" "$RT" > "$OUT/probe.txt" 2>&1
'
