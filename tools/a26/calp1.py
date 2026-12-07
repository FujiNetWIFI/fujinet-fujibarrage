#!/usr/bin/env python3
"""calp1.py SNAP.png CLOCKS -- player 1's measured left edge per calibration
job (tools/a26/mkscene.py CAL=...): the snapshot's colour clock 0 is at x=8."""
import sys
from PIL import Image

im = Image.open(sys.argv[1]).convert("RGB")
clocks = [int(c) for c in sys.argv[2].split(",")]
w, h = im.size
px = im.load()
from collections import Counter
bg = Counter(px[x, y] for x in range(8, w) for y in range(20, 150)).most_common(1)[0][0]
# rows of the field: find the bands of non-background pixels, top to bottom
bands = []
y = 0
while y < h:
    xs = [x for x in range(w) if px[x, y] != bg and px[x, y] != (0, 0, 0)]
    if xs and len(xs) < 40:
        y0 = y
        allx = set(xs)
        while y < h:
            xs2 = [x for x in range(w) if px[x, y] != bg and px[x, y] != (0, 0, 0)]
            if not xs2 or len(xs2) >= 40:
                break
            allx |= set(xs2)
            y += 1
        bands.append((y0, y, min(allx), max(allx)))
    y += 1
for (y0, y1, x0, x1), c in zip(bands, clocks):
    print("clock %3d: lines %3d-%3d  left %3d (clock %3d)  width %d  err %+d" % (
        c, y0, y1, x0, x0 - 8, x1 - x0 + 1, (x0 - 8) - c))
print("bands:", len(bands), "jobs:", len(clocks))
