#!/usr/bin/env python3
"""merge.py DIR -- each NAME_a.ppm + NAME_b.ppm (a kprobe frame pair) as
NAME.png: the lighter of the two pixels, twice as wide (the 36-column kernel
draws half of each glyph a frame)."""
import glob
import os
import sys

from PIL import Image, ImageChops

for a in sorted(glob.glob(os.path.join(sys.argv[1], "*_a.ppm"))):
    b = a[:-6] + "_b.ppm"
    if not os.path.exists(b):
        continue
    m = ImageChops.lighter(Image.open(a).convert("RGB"), Image.open(b).convert("RGB"))
    m = m.resize((m.width * 2, m.height), Image.NEAREST)
    m.save(a[:-6] + ".png")
    print(a[:-6] + ".png")
