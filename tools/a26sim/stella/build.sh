#!/usr/bin/env bash
# build.sh -- tools/a26sim/stella/stprobe against the Go 2600 desktop's core
# (DESKTOP, default ~/Workspace/fujinet-go-atari2600-desktop, build-gnome).
set -euo pipefail
cd "$(dirname "$0")"
D=${DESKTOP:-$HOME/Workspace/fujinet-go-atari2600-desktop}
B=${BUILD:-$D/build-gnome}
g++ -O1 -I"$D/core/include" -x c++ stprobe.c -x none \
    "$B/core/liba2600_session.a" "$B/core/libstella_core.a" \
    $(pkg-config --libs sdl3 2>/dev/null || echo -lSDL3) -lpthread -ldl -lz -o stprobe
echo "built $(pwd)/stprobe"
