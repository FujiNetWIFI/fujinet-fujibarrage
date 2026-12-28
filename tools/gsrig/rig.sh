#!/usr/bin/env bash
# rig.sh -- the Apple IIgs client live: a private server and gsrig (GSplus's
# core with an in-process FujiNet), in a network namespace of their own
# (unshare -rn). tools/a2rig/rig.sh's counterpart.
#
#   tools/gsrig/rig.sh SCRIPT OUTDIR
#
# Uses r2r/apple2/barrage.po as built (DISK= another), in FujiNet's slot 1.
# Starts barraged on 9913 (its bots fill the room when the host starts: the
# IIgs is the host; DEVSET: the dev rooms' settings, barraged -devset) and
# the IIgs, the lobby's appkeys seeded: NAME (GS; empty: none), ROOM
# (tcp://127.0.0.1:9913/?table=TABLE, TABLE default dev1; ROOM= empty: none,
# so the title and the rooms). ROMVER=1 (default) or 3; MEM: bytes of
# expansion memory (0: ROM 01's own 256K). The ROMs come from MAMEROMS/
# apple2gs.zip, into RIG alone. LBL: the labels for @symbol[+n] in the script
# (build/apple2gs/game.bin.lbl; menu.bin.lbl is the menu's). FAST=1: frames
# flat out (never for play). EXTRA: a command run in the namespace beside it.
# RIG: the run's own folder (two runs at once: two). Never the production
# server or the lobby. Kills what it started.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
SCRIPT=$(realpath "$1")
OUT=$(realpath -m "$2")
RIG=$(realpath -m "${RIG:-$HERE/build/rig-gs}")
A2D=${A2D:-$HOME/Workspace/fujinet-go-apple2-desktop}
FNOUT=$A2D/tools/fujinet/work/out
MAMEROMS=${MAMEROMS:-$HOME/Workspace/mame/roms}
DISK=${DISK:-$HERE/r2r/apple2/barrage.po}
NAME=${NAME-GS}
TABLE=${TABLE:-dev1}
ROOM=${ROOM-tcp://127.0.0.1:9913/?table=$TABLE}
LBL=${LBL:-$HERE/build/apple2gs/game.bin.lbl}
DEVSET=${DEVSET-tanks=3,order=robin,timer=20}
ROMVER=${ROMVER:-1}
MEM=${MEM:-0}
mkdir -p "$RIG" "$OUT"
make -s -C "$HERE/tools/gsrig" gsrig
( cd "$HERE/server" && go build -o "$RIG/barraged" ./cmd/barraged )

if [ "$ROMVER" = 3 ]; then
    # (the second chip's halves are the other way round: its high address line)
    { unzip -p "$MAMEROMS/apple2gs.zip" 341-0728
      unzip -p "$MAMEROMS/apple2gs.zip" 341-0748 > "$RIG/half"
      tail -c 65536 "$RIG/half"; head -c 65536 "$RIG/half"; } > "$RIG/rom$ROMVER"
else
    unzip -p "$MAMEROMS/apple2gs.zip" apple2gsr1/342-0077-b > "$RIG/rom$ROMVER"
fi

python3 - "$LBL" "$SCRIPT" "$OUT/script.txt" <<'PY'
import re, sys
s = {}
for row in open(sys.argv[1]):
    w = row.split()
    s.setdefault(w[2][1:], int(w[1], 16))
def addr(m):
    n = m.group(1)
    return "0x%x" % ((s["_" + n] if "_" + n in s else s[n]) + int(m.group(2) or "0", 0))
open(sys.argv[3], "w").write(re.sub(r"@(\w+)(?:\+(\w+))?", addr, open(sys.argv[2]).read()))
PY

rm -rf "${RIG:?}/fn"; mkdir -p "$RIG/fn/SD/FujiNet"
cp -a "$FNOUT/data" "$RIG/fn/"
python3 - "$FNOUT/fnconfig.ini" "$RIG/fn/fnconfig.ini" <<'PY'
import re, sys
out, sec = [], ""
for line in open(sys.argv[1]).read().splitlines():
    m = re.match(r"\[(.*)\]", line)
    if m:
        sec = m.group(1)
    if sec in ("GoogleDrive", "S3", "OneDrive"):
        continue
    if sec == "General" and line.startswith("configenabled="):
        line = "configenabled=0"
    if sec == "BOIP" and line.startswith("host="):
        line = "host=127.0.0.1"
    if sec == "BOIP" and line.startswith("port="):
        line = "port=1985"
    out.append(line)
out += ["", "[Mount1]", "hostslot=1", "path=/barrage.po", "mode=r"]
open(sys.argv[2], "w").write("\n".join(out) + "\n")
PY
cp "$DISK" "$RIG/fn/SD/barrage.po"
[ -n "$NAME" ] && printf '%s' "$NAME" > "$RIG/fn/SD/FujiNet/00010100.key"
[ -n "$ROOM" ] && printf '%s' "$ROOM" > "$RIG/fn/SD/FujiNet/00010113.key"
printf 'g_cfg_rom_path = %s\n' "$RIG/rom$ROMVER" > "$RIG/config.txt"

export GSRIG_FN="$FNOUT/libfujinet.so" GSRIG_ROOT="$RIG/fn" GSRIG_SCRIPT="$OUT/script.txt" \
       GSRIG_OUT="$OUT" GSRIG_FAST="${FAST:-}" \
       RIG OUT MEM EXTRA HERE DEVSET
exec unshare -rn bash -c '
    ip link set lo up
    BARRAGE_STREAM_DEBUG=${DEBUG:-} "$RIG/barraged" -stream :9913 -seed ${SEED:-7} -devset "$DEVSET" > "$RIG/server.log" 2>&1 &
    srv=$!
    bots=
    trap "kill $srv \$bots 2>/dev/null; true" EXIT
    for i in $(seq 40); do ss -ltn | grep -q ":9913 " && break; sleep 0.25; done
    if [ -n "${EXTRA:-}" ]; then bash -c "$EXTRA" > "$RIG/extra.log" 2>&1 & bots="$bots $!"; fi
    cd "$RIG"
    timeout ${LIMIT:-600} "$HERE/build/gsrig/GSplus" -config "$RIG/config.txt" -mem "$MEM" > "$OUT/gsrig.log" 2>&1
    echo "gsrig exit $?" >> "$OUT/gsrig.log"
    tail -${LINES_OUT:-40} "$OUT/gsrig.out"
'
