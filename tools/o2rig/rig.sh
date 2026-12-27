#!/usr/bin/env bash
# rig.sh -- the Odyssey 2 client live: a private barraged, a fujinet-pc (the
# RS232 build) on BoIP, and MAME's Odyssey 2 with the FujiNet cart
# (-cartslot fujinet) driven by tools/o2sim/o2sim.py, all in a namespace of
# their own (unshare -rnm: no network but its own, and no gamepads).
#
#   tools/o2rig/rig.sh SCENARIO OUTDIR
#
# ROM=image (r2r/o2/barrage.bin), its listings in LSTDIR (build/o2). The
# client's server is 127.0.0.1:9914, cmd/o2check between it and barraged: what
# is sent is in OUTDIR/o2.tap, and at the end the memory of every "shot" and
# "record" in SCENARIO is held to it. DEVSET: barraged's -devset. A copy of
# fujinet-pc-rs232's dist (FNPC; never the live one) with the lobby's appkeys
# seeded: name NAME (ODY; NAME= none), room TABLE (default dev1; ROOM= none).
# VIA=port: the key says that port instead, where EXTRA, a command run in the
# namespace, listens (tools/rigs: a proxy that drops bytes). CONFIG=1: the
# cart boots CONFIG instead (CONFIGBIN), ours on the SD card. ALIAS=name: the
# private server answers to that name too. O2SIM_* pass through
# (O2SIM_MACHINE=videopac: PAL). Never the production server.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "$2")
RIG=$(realpath -m "${RIG:-$HERE/build/rig-o2}")
FNPC=${FNPC:-$HOME/Workspace/fujinet-pc-rs232/build/dist}
NAME=${NAME-ODY}
ROOM=${ROOM-tcp://127.0.0.1:${VIA:-9914}/?table=${TABLE:-dev1}}
DEVSET=${DEVSET-tanks=3,rounds=1,timer=2,tier=0}
BOIP=9995
ROM=$(realpath -m "${ROM:-$HERE/r2r/o2/barrage.bin}")
LSTDIR=$(realpath -m "${LSTDIR:-$HERE/build/o2}")
mkdir -p "$RIG" "$OUT"
( cd "$HERE/server" && go build -o "$RIG/barraged" ./cmd/barraged && go build -o "$RIG/o2check" ./cmd/o2check )
cp "$ROM" "$RIG/barrage.bin"
SCEN=$(realpath -m "$1")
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
CART=$RIG/barrage.bin
if [ "${CONFIG:-0}" = 1 ]; then
    printf '\n[Host1]\ntype=SD\nname=SD\n' >> "$RIG/fn/fnconfig.ini"
    cp "$RIG/barrage.bin" "$RIG/fn/SD/barrage.bin"
    CART=$(realpath "${CONFIGBIN:-$HOME/Workspace/fujinet-config/o2/build/config.bin}")
fi
[ -n "$NAME" ] && printf '%s' "$NAME" > "$RIG/fn/SD/FujiNet/00010100.key"
[ -n "$ROOM" ] && printf '%s' "$ROOM" > "$RIG/fn/SD/FujiNet/00010113.key"
export CART RIG OUT DEVSET EXTRA="${EXTRA:-}" BOIP HERE SCEN DEBUG="${DEBUG:-}" ALIAS="${ALIAS:-}"
export O2SIM_LST="$LSTDIR/barrage_p1.lst"
rc=0
unshare -rnm bash -c '
    ip link set lo up
    if [ -n "$ALIAS" ]; then
        printf "127.0.0.1 localhost %s\n" "$ALIAS" > "$RIG/hosts"
        printf "hosts: files\n" > "$RIG/nsswitch.conf"
        mount --bind "$RIG/hosts" /etc/hosts
        mount --bind "$RIG/nsswitch.conf" /etc/nsswitch.conf
    fi
    mount -t tmpfs tmpfs /dev/input 2>/dev/null || true
    for h in /dev/hidraw*; do [ -e "$h" ] && mount --bind /dev/null "$h" 2>/dev/null || true; done
    if [ -n "$ALIAS" ]; then srvport=9912; tapport=9913; else srvport=9913; tapport=9914; fi
    "$RIG/barraged" -stream :$srvport -seed 7 -devset "$DEVSET" > "$OUT/server.log" 2>&1 &
    srv=$!
    "$RIG/o2check" -proxy :$tapport -to 127.0.0.1:$srvport -tap "$OUT/o2.tap" > "$RIG/tap.log" 2>&1 &
    tap=$!
    ( cd "$RIG/fn" && exec ./fujinet -u http://127.0.0.1:8001 > "$RIG/fujinet.log" 2>&1 ) &
    fn=$!
    more=
    trap "kill -9 $srv $tap $fn \$more 2>/dev/null; true" EXIT
    for i in $(seq 40); do ss -ltn | grep -q ":$tapport " && ss -ltn | grep -q ":$srvport " && ss -ltn | grep -q ":$BOIP " && break; sleep 0.25; done
    if [ -n "$EXTRA" ]; then bash -c "$EXTRA" > "$RIG/extra.log" 2>&1 & more="$more $!"; sleep 0.5; fi
    O2SIM_FUJINET=127.0.0.1:$BOIP python3 "$HERE/tools/o2sim/o2sim.py" "$SCEN" "$OUT" "$CART" > "$OUT/sim.log" 2>&1
' || rc=$?
grep -v "^RAM\|^fujinet:" "$OUT/sim.log" || true
"$RIG/o2check" -check -tap "$OUT/o2.tap" -sim "$OUT/sim.log" -lst "$LSTDIR/barrage_p0.lst" -pics "$OUT" ${V:+-v} $([ "${O2SIM_MACHINE:-}" = videopac ] && echo -pal) || rc=1
exit $rc
