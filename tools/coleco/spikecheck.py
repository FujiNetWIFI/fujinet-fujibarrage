#!/usr/bin/env python3
"""spikecheck.py SKYK DIRTK NOPS VRAM.bin -- replay spike0's xorshift ops on a
pixel array, encode every run with vcodec (the line styles from the Adam's own
iterative algorithm, field.asm `styles`), and compare the VRAM's pattern and
colour tables and CELL3 byte for byte."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vcodec
from vcodec import SKY, DIRT, FX

SKIES = [(2, 5, 5, 0, 0, 0), (3, 4, 5, 7, 0, 0), (2, 1, 1, 0, 0, 0), (3, 1, 4, 14, 0, 0),
         (5, 4, 13, 8, 9, 10), (2, 1, 6, 0, 0, 0), (2, 1, 1, 0, 0, 0), (3, 4, 5, 7, 0, 0)]
DIRTS = (10, 6, 2, 12, 14, 1, 8, 6, 11, 10, 5, 4, 13, 4, 11, 8)
H, W = 168, 256


def styles(kind, dirtk):
    """The Adam's iterative per-line build: (s, d, t) for each line."""
    row = SKIES[kind]
    m = 2 * (row[0] - 1)
    d0, d1 = DIRTS[dirtk * 2], DIRTS[dirtk * 2 + 1]
    q = acc = l = acc2 = c9 = band = 0
    out = []
    for y in range(H):
        s = row[1 + (q + 1) // 2]
        acc += m
        if acc >= H:
            acc -= H
            q += 1
        lvl = l + (4 if band == 1 else 0)
        b = d0 if lvl < 8 else d1
        if b == s:
            b = d0 if d0 != b else d1
            if b == s:
                b = 10 if s == 14 else 14
        d = b
        t = None
        if kind == 2:
            t = 14 if y % 3 == 0 else 15
            if t == d:
                t ^= 1
        out.append((s, d, t))
        acc2 += 12
        if acc2 >= H:
            acc2 -= H
            l += 1
        c9 += 1
        if c9 >= 9:
            band = (band + 1) % 3 if band + 1 < 3 else 0
            c9 = 0
    return out


def main():
    kind, dirtk, nops, path = int(sys.argv[1]), int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
    vram = open(path, "rb").read()
    px = [[SKY] * W for _ in range(H)]
    rng = 0xACE1

    def rnd():
        nonlocal rng
        s = rng
        s ^= (s << 7) & 0xFFFF
        s ^= s >> 9
        s ^= (s << 8) & 0xFFFF
        rng = s
        return s
    for _ in range(nops):
        r = rnd()
        x = 96 + (r & 31)
        y = 60 + (r >> 8 & 15)
        r = rnd()
        k = r & 3
        if k < 3:
            fold, fv = 0, (SKY, DIRT, FX)[k]
        else:
            f = r >> 2 & 3
            f = 0 if f >= 3 else f
            fold = f + 1
            v = r >> 4 & 3
            v = 0 if v >= 3 else v
            fv = v + 1
        if fold == 0 or px[y][x] == fold:
            px[y][x] = fv
    st = styles(kind, dirtk)
    c3 = vcodec.Cell3()
    bad = 0
    nruns = n3 = 0
    for y in range(H):
        s, d, t = st[y]
        for cx in range(32):
            key = (y >> 3) << 8 | cx << 3 | (y & 7)
            run = px[y][cx * 8:cx * 8 + 8]
            pat, col = vcodec.encode(y, run, s, d, t, c3, key)
            gp, gc = vram[key], vram[0x2000 + key]
            nruns += 1
            if (gp, gc) != (pat, col):
                bad += 1
                if bad <= 8:
                    print("run y=%d cx=%d: vram %02X/%02X want %02X/%02X (s=%d d=%d t=%s) px=%s" %
                          (y, cx, gp, gc, pat, col, s, d, t, run))
    # CELL3: every key the model holds is in the table with its byte, and no other live key
    tab = {}
    for sl in range(128):
        kl, kh, dv = vram[0x3800 + sl * 3:0x3800 + sl * 3 + 3]
        if kl == 0xFF and kh == 0xFF or kl == 0xFE and kh == 0xFF:
            continue
        tab[kh << 8 | kl] = dv
    if tab != c3.e:
        print("CELL3 differs: vram %d entries, model %d; only-vram %s only-model %s" %
              (len(tab), len(c3.e), sorted(set(tab) - set(c3.e))[:8], sorted(set(c3.e) - set(tab))[:8]))
        bad += 1
    print("%d runs, %d 3-state, %d bad" % (nruns, len(c3.e), bad))
    sys.exit(1 if bad else 0)


main()
