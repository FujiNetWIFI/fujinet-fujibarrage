#!/bin/sh
# run.sh -- build tools/zxgo/decodetest (z88dk +test, zsdcc -SO2 as the game
# is built) with src/zxspectrum/nsta.asm, and run it on z88dk-ticks.
set -e
cd "$(dirname "$0")/../../.."
mkdir -p build/decodetest
tools/z80/z88dk zcc +test -compiler=sdcc -SO2 -o build/decodetest/decodetest.bin \
    tools/zxgo/decodetest/decodetest.c src/zxspectrum/nsta.asm
tools/z80/z88dk z88dk-ticks -counter 4000000000 build/decodetest/decodetest.bin
# run.sh time: the T-states a byte, the C's and the asm's (each build less one
# that only makes the streams)
if [ "${1:-}" = time ]; then
    for t in 1 2 3; do
        tools/z80/z88dk zcc +test -compiler=sdcc -SO2 -DTIME_ONLY=$t -DROUNDS=40 \
            -o build/decodetest/time$t.bin tools/zxgo/decodetest/decodetest.c src/zxspectrum/nsta.asm
        tools/z80/z88dk z88dk-ticks -counter 4000000000 build/decodetest/time$t.bin > build/decodetest/time$t.txt
    done
    python3 - <<'PY'
import re
def get(t):
    s = open("build/decodetest/time%d.txt" % t).read()
    return int(re.search(r"BYTES (\d+)", s).group(1)), int(re.search(r"Ticks: (\d+)", s).group(1))
n, base = get(3)
for t, name in ((1, "C"), (2, "asm")):
    print("%-4s %6.1f T a byte" % (name, (get(t)[1] - base) / n))
PY
fi
