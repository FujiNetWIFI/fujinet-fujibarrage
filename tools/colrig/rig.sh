#!/usr/bin/env bash
# rig.sh -- the ColecoVision client live: a private barraged, a fujinet-pc on BoIP,
# and MAME's coleco with the FujiNet cart (-cartslot fujinet) driven by
# tools/coleco/colsim.py, all in a namespace of their own (unshare -rnm: no network
# but its own, and no gamepads: a pad on the desk would play a seat). The Astrocade's
# tools/astrorig/rig.sh. Never the production server or the lobby.
#
#   tools/colrig/rig.sh SCENARIO OUTDIR
#
# ROM (default r2r/coleco/barrage.col) and its MAP (default build/coleco/barrage.map).
# NAME seeds key 0 (default COL), ROOM key 0x13 (default tcp://127.0.0.1:9913/?table=dev1;
# ROOM= empty: none). DEVSET is the server's -devset. EXTRA: a command run in the
# namespace first (tools/rigs/*proxy.py). FNPC: the fujinet-pc dist to copy.
# MAME runs throttled (the cart's transactions take real time, as on a console).
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
SCEN=$(realpath -m "$1")
OUT=$(realpath -m "$2")
RIG=$(realpath -m "${RIG:-$HERE/build/rig-coleco}")
FNPC=${FNPC:-$HOME/Workspace/fujinet-pc-rs232/build/dist}
NAME=${NAME-COL}
TABLE=${TABLE:-dev1}
ROOM=${ROOM-tcp://127.0.0.1:9913/?table=$TABLE}
DEVSET=${DEVSET-tanks=3,order=robin,timer=20}
BOIP=9995
ROM=$(realpath -m "${ROM:-$HERE/r2r/coleco/barrage.col}")
LST=$(realpath -m "${LST:-$HERE/build/coleco/barrage.map}")
mkdir -p "$RIG" "$OUT"

( cd "$HERE/server" && go build -o "$RIG/barraged" ./cmd/barraged )

rm -rf "${RIG:?}/fn"; mkdir -p "$RIG/fn/SD/FujiNet"
cp "$FNPC/fujinet" "$RIG/fn/"
cp -a "$FNPC/data" "$RIG/fn/"
python3 - "$FNPC/fnconfig.ini" "$RIG/fn/fnconfig.ini" "$BOIP" <<'PY'
import re, sys
out, sec = [], ""
for line in open(sys.argv[1]).read().replace("\r", "").splitlines():
    m = re.match(r"\[(.*)\]", line)
    if m:
        sec = m.group(1)
    if sec in ("GoogleDrive", "S3", "OneDrive") or re.match(r"(Host|Mount)\d", sec):
        continue
    if sec == "General" and line.startswith("configenabled="):
        line = "configenabled=0"
    if sec == "BOIP" and line.startswith("host="):
        line = "host=127.0.0.1"
    if sec == "BOIP" and line.startswith("port="):
        line = "port=" + sys.argv[3]
    if sec == "BOIP" and line.startswith("enabled="):
        line = "enabled=1"
    out.append(line)
open(sys.argv[2], "w").write("\n".join(out) + "\n")
PY
# CONFIG=1: the cart boots CONFIG (CONFIGBIN, fujinet-config's coleco build; MAME's cart takes
# it as the image): host 1 is the SD, with ours on it as barrage.col. Needs FNPC=the fn-coleco-board
# dist (the shared rs232 one stalls at "LOADING 0").
if [ "${CONFIG:-0}" = 1 ]; then
    printf '\n[Host1]\ntype=SD\nname=SD\n' >> "$RIG/fn/fnconfig.ini"
    cp "$ROM" "$RIG/fn/SD/barrage.col"
    COLSIM_CART=$(realpath "${CONFIGBIN:-$HOME/Workspace/fujinet-config/coleco/build/config.bin}")
    export COLSIM_CART
fi
[ -n "$NAME" ] && printf '%s' "$NAME" > "$RIG/fn/SD/FujiNet/00010100.key"
[ -n "$ROOM" ] && printf '%s' "$ROOM" > "$RIG/fn/SD/FujiNet/00010113.key"

export RIG OUT TABLE DEVSET EXTRA BOIP HERE SCEN ROM LST
exec unshare -rnm bash -c '
    ip link set lo up
    # no gamepads: a pad on the desk would play (SDL opens /dev/input and hidraw)
    mount -t tmpfs tmpfs /dev/input 2>/dev/null || true
    for h in /dev/hidraw*; do [ -e "$h" ] && mount --bind /dev/null "$h" 2>/dev/null || true; done
    "$RIG/barraged" -stream :9913 -seed 7 -devset "$DEVSET" > "$RIG/server.log" 2>&1 &
    srv=$!
    ( cd "$RIG/fn" && exec ./fujinet -u http://127.0.0.1:8001 > "$RIG/fujinet.log" 2>&1 ) &
    fn=$!
    bots=
    trap "kill -9 $srv $fn \$bots 2>/dev/null; true" EXIT
    for i in $(seq 40); do ss -ltn | grep -q ":9913 " && ss -ltn | grep -q ":$BOIP " && break; sleep 0.25; done
    if [ -n "${EXTRA:-}" ]; then bash -c "$EXTRA" > "$RIG/extra.log" 2>&1 & bots="$bots $!"; fi
    COLSIM_FUJINET=127.0.0.1:$BOIP python3 "$HERE/tools/coleco/colsim.py" "$SCEN" "$OUT" "$ROM" "$LST"
'
