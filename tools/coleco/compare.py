#!/usr/bin/env python3
"""compare.py VRAM_A VRAM_B SKY PAL -- two 16K VRAM dumps' fields (decoded with the codec): the dirt and fire
pixels that differ. (The harness's result of a replayed script against the client's own.)"""
import os, sys
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
import vcodec
from spikecheck import styles
from vcodec import DIRT, FX

def field(path, st):
    vram = open(path, "rb").read()
    c3 = vcodec.Cell3()
    for sl in range(128):
        kl, kh, dv = vram[0x3800 + sl * 3:0x3800 + sl * 3 + 3]
        if kh != 0xFF:
            c3.e[kh << 8 | kl] = dv
    px = []
    for y in range(168):
        s, d, t = st[y]
        row = []
        for cx in range(32):
            key = (y >> 3) << 8 | cx << 3 | (y & 7)
            row += vcodec.decode(y, vram[key], vram[0x2000 + key], s, d, t, c3, key)
        px.append(row)
    return px

st = styles(int(sys.argv[3]), int(sys.argv[4]))
a, b = field(sys.argv[1], st), field(sys.argv[2], st)
nd = nf = 0
for y in range(168):
    for x in range(256):
        if (a[y][x] == DIRT) != (b[y][x] == DIRT):
            nd += 1
        elif (a[y][x] == FX) != (b[y][x] == FX):
            nf += 1
print("dirt %d fire %d pixels differ" % (nd, nf))
sys.exit(1 if nd or nf else 0)
