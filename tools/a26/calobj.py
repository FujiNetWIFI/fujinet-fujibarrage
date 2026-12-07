#!/usr/bin/env python3
"""calobj.py IMAGE XOFF -- every run of non-background pixels on each line of
the field's lower part (the calibration scene: tools/a26/mkscene.py CAL=,
build SHELLX=): line, left colour clock, width, colour."""
import sys
from collections import Counter
from PIL import Image

im = Image.open(sys.argv[1]).convert("RGB")
xo = int(sys.argv[2])
px = im.load()
w, h = im.size
bg = Counter(px[x, y] for x in range(xo, w) for y in range(20, 150)).most_common(1)[0][0]
last = None
for y in range(100, h):
    runs = []
    x = xo
    while x < w:
        if px[x, y] not in (bg, (0, 0, 0)):
            x0, c = x, px[x, y]
            while x < w and px[x, y] == c:
                x += 1
            runs.append((x0 - xo, x - x0, "%02x%02x%02x" % c))
        else:
            x += 1
    if runs and len(runs) < 6 and runs != last:
        print(y, runs)
    last = runs
