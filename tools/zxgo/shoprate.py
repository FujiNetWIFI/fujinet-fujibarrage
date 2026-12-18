#!/usr/bin/env python3
"""shoprate.py RUNDIR -- the shop's list speed from a zxprobe shopscroll run (probe.txt PEEK lines)
(shop_n, shop_sel, shop_top: before the hold, at its end, a second later):
items a second while held, down then up, and the moves made after letting go
(a slow screen catching up)."""
import re
import sys

HOLD = 2.5
peeks = [[int(b, 16) for b in m.group(1).split()]
         for m in re.finditer(r'PEEK \w+: ((?:[0-9A-F]{2} ?)+)', open(sys.argv[1] + "/probe.txt").read())]
if len(peeks) < 5:
    sys.exit("shoprate.py: %d PEEK lines, not 5" % len(peeks))
n = peeks[0][0]
down, late_d = peeks[1][1] - peeks[0][1], peeks[2][1] - peeks[1][1]
up, late_u = peeks[2][1] - peeks[3][1], peeks[3][1] - peeks[4][1]
print("list %d items; down %d in %.1f s (%.1f/s, %d after letting go, top %d); up %d (%.1f/s, %d after)"
      % (n, down, HOLD, down / HOLD, late_d, peeks[2][2], up, up / HOLD, late_u))
