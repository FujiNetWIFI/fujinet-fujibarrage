#!/usr/bin/env python3
"""check.py RUNDIR -- M0's picture check: rows 1-20 of the engine test's still
picture (tools/zx/enginetest/main.c's tiles, every 2-line band its own colours)
as the engine should show them, against each MAME snapshot of the run; a
snapshot taken while the test held still must match to the pixel. The colours
are learned from the snapshot (each ZX colour must be one RGB, and no two the
same). Prints each snapshot's mismatches; exit 0 if one had none."""
import glob
import os
import sys

from PIL import Image

X0, Y0 = 48, 48                 # the screen's corner in MAME's 352x296 picture


def expected():
    """{(x, y): (colour, bright)} for rows 1-20 (the tiles)"""
    want = {}
    for r in range(1, 21, 2):
        for c in range(0, 32, 2):
            t = 8 if r > 18 else (r + c) & 7
            for l in range(16):
                y = r * 8 + l
                k = l // 2
                if t == 8:
                    bits = (0, 0)
                    attrs = (0x20, 0x20)
                else:
                    bits = (0xF0 if l & 1 else 0xFF, 0x0F if l & 2 else 0x3C)
                    attrs = (0x40 | ((t + k) & 7) | ((k & 1) << 3), 0x40 | ((t + k + 4) & 7))
                for half in range(2):
                    a = attrs[half]
                    for b in range(8):
                        on = bits[half] >> (7 - b) & 1
                        colour = a & 7 if on else (a >> 3) & 7
                        want[(c * 8 + half * 8 + b, y)] = (colour, a >> 6 & 1 if colour else 0)
    return want


def check(path, want):
    im = Image.open(path).convert("RGB")
    seen = {}
    for (x, y), key in want.items():
        rgb = im.getpixel((X0 + x, Y0 + y))
        seen.setdefault(key, {}).setdefault(rgb, 0)
        seen[key][rgb] += 1
    colour = {key: max(v, key=v.get) for key, v in seen.items()}
    bad = sum(n for key, v in seen.items() for rgb, n in v.items() if rgb != colour[key])
    if len(set(colour.values())) != len(colour):
        bad = max(bad, 1)       # two ZX colours showed the same: wrong
    return bad


def main():
    run = sys.argv[1]
    want = expected()
    best = None
    for path in sorted(glob.glob(os.path.join(run, "snap", "*", "*.png"))):
        r, g, b = Image.open(path).convert("RGB").getpixel((2, 2))
        if not (r > 128 and g < 64 and b < 64):
            continue            # the still phase's border is red
        bad = check(path, want)
        print("%s: %d pixels wrong" % (os.path.relpath(path, run), bad))
        best = bad if best is None else min(best, bad)
    print("best: %s" % best)
    sys.exit(0 if best == 0 else 1)     # (None: no still picture at all)


if __name__ == "__main__":
    main()
