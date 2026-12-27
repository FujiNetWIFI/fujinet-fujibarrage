#!/usr/bin/env bash
# build.sh [OUT] -- o2go against FujiNet Go Odyssey 2 Desktop's core (DESKTOP,
# default ~/Workspace/fujinet-go-o2-desktop; BUILD, a build of it with
# core/libo2_core.a).
set -euo pipefail
cd "$(dirname "$0")"
DESKTOP=${DESKTOP:-$HOME/Workspace/fujinet-go-o2-desktop}
BUILD=${BUILD:-$DESKTOP/build-gnome}
OUT=${1:-../../build/o2goplay}
gcc -O2 -std=gnu11 -Wall -Wno-format-truncation -I"$DESKTOP/core/include" -I"$DESKTOP/core/o2" o2go.c \
    "$BUILD/core/libo2_core.a" -lm -lpthread -lz -o "$OUT"
