#!/usr/bin/env python3
"""terrcheck.py TAPLOG VRAM.bin -- the client's field in VRAM against the field the server sent.

TAPLOG: tools/rigs/tapproxy.py's log (a line each: seconds, the frame's type, its payload in hex).
The G (TERRAIN) frames are applied in order (base tv, new tv, flags, x16, then a column entry each:
a byte < F0 = dirt from that line down; F0 = none; F0+n = n spans (top, end), end exclusive).
VRAM.bin: the 16K dump (colsim `vdump 0 3fff`): the field's runs decoded with the state's sky and
dirt palette (ST at 1CB0h: OFF_SKY 11, OFF_PALETTE 19) and tools/coleco/vcodec.py's codec; dirt and
sky pixels compared (fire has no server-side meaning here: none is live)."""
import os, sys
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
import vcodec
from spikecheck import styles
from vcodec import SKY, DIRT

W, H = 256, 168
dirt = [[False] * W for _ in range(H)]
n_g = 0
for line in open(sys.argv[1]):
    p = line.split()
    if len(p) != 3 or p[1] != "G":
        continue
    b = bytes.fromhex(p[2])
    base, new, flags, x = b[0], b[1], b[2], b[3] | b[4] << 8
    n_g += 1
    i = 5
    while i < len(b):
        e = b[i]
        i += 1
        col = set()
        if e < 0xF0:
            col = set(range(e, H))
        elif e > 0xF0:
            for _ in range(e & 15):
                col |= set(range(b[i], b[i + 1]))
                i += 2
        if x < W:
            for y in range(H):
                dirt[y][x] = y in col
        x += 1
vram = open(sys.argv[2], "rb").read()
kind, pal = vram[0x1CB0 + 11], vram[0x1CB0 + 19] & 7
st = styles(kind, pal)
c3 = vcodec.Cell3()
for sl in range(128):
    kl, kh, dv = vram[0x3800 + sl * 3:0x3800 + sl * 3 + 3]
    if kh != 0xFF:
        c3.e[kh << 8 | kl] = dv
bad = nd = 0
shown = 0
for y in range(H):
    s, d, t = st[y]
    for cx in range(32):
        key = (y >> 3) << 8 | cx << 3 | (y & 7)
        try:
            run = vcodec.decode(y, vram[key], vram[0x2000 + key], s, d, t, c3, key)
        except Exception as ex:
            bad += 1
            if shown < 4:
                shown += 1
                print("undecodable run y=%d cx=%d: %s" % (y, cx, ex))
            continue
        for i in range(8):
            if (run[i] == DIRT) != dirt[y][cx * 8 + i]:
                nd += 1
print("%d terrain frames; sky %d palette %d: %d dirt pixels differ, %d undecodable runs; dirt pixels %d" %
      (n_g, kind, pal, nd, bad, sum(sum(r) for r in dirt)))
sys.exit(1 if nd or bad else 0)
