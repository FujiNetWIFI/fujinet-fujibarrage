#!/usr/bin/env python3
"""rate.py MAME_LOG -- the game's passes a second between the scenario's peeks of
_zx_passes, _zx_late and _frame_count (in that order, each 2 bytes): for each
pair of peeks in a row, the passes, the ones STEPS_MAX cut, and the seconds."""
import re
import sys

vals = []
for line in open(sys.argv[1]):
    m = re.match(r'PEEK [0-9A-F]+: ([0-9A-F]{2}) ([0-9A-F]{2})', line)
    if m:
        vals.append(int(m.group(2) + m.group(1), 16))
trios = [vals[i:i + 3] for i in range(0, len(vals) - 2, 3)]
for a, b in zip(trios, trios[1:]):
    secs = ((b[2] - a[2]) & 0xFFFF) / 60.0
    n = (b[0] - a[0]) & 0xFFFF
    print("%.1f passes/s (%d in %.1f s, %d late)" % (n / secs, n, secs, (b[1] - a[1]) & 0xFFFF))
