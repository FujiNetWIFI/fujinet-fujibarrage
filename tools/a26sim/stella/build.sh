#!/usr/bin/env bash
# build.sh -- tools/a26sim/stella/stprobe and kprobe against the Go 2600
# desktop's core (DESKTOP, default ~/Workspace/fujinet-go-atari2600-desktop;
# BUILD, default its build-gnome: one with the 36-column kernel, v0.13.0 on).
set -euo pipefail
cd "$(dirname "$0")"
D=${DESKTOP:-$HOME/Workspace/fujinet-go-atari2600-desktop}
B=${BUILD:-$D/build-gnome}
for p in stprobe kprobe; do
    g++ -O1 -I"$D/core/include" -x c++ $p.c -x none \
        "$B/core/liba2600_session.a" "$B/core/libstella_core.a" \
        $(pkg-config --libs sdl3 2>/dev/null || echo -lSDL3) -lpthread -ldl -lz -o $p
    echo "built $(pwd)/$p"
done
