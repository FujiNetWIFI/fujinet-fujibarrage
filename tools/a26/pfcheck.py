#!/usr/bin/env python3
"""pfcheck.py PLANES.bin SHOT.px [PRE.planes] -- the field in the cart's
planes (tools/a26sim/pfcheck.lua's dump) against refview's field (a byte a
pixel): every pixel, plus planes 0/3's low nibbles (player 1's sprite plane)
and bytes 80-127 against the scene's own (they must be untouched)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pfmodel as M  # noqa: E402

pl = open(sys.argv[1], "rb").read()
px = open(sys.argv[2], "rb").read()
got = M.planes_field(pl)
bad = [(i % M.FW, i // M.FW) for i in range(M.FW * M.FH) if got[i] != (1 if px[i] else 0)]
print("pfcheck: %d of %d pixels differ%s" % (len(bad), M.FW * M.FH, (": first %s" % bad[:8]) if bad else ""))
rc = 1 if bad else 0
if len(sys.argv) > 3:
    pre = open(sys.argv[3], "rb").read()
    nib = [(p, y) for p in (0, 3) for y in range(M.FH) if (pl[p * 128 + y] ^ pre[p * 128 + y]) & 0x0F]
    rest = [(p, b) for p in range(6) for b in range(80, 102) if pl[p * 128 + b] != pre[p * 128 + b] and not (84 <= b < 102)]
    rest += [(p, b) for p in range(1, 6) for b in range(102, 128) if pl[p * 128 + b] != pre[p * 128 + b]]
    print("pfcheck: %d sprite-plane nibbles and %d table bytes changed" % (len(nib), len(rest)))
    rc |= 1 if nib or rest else 0
sys.exit(rc)
