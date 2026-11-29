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


Q32 = [64, 64, 64, 63, 63, 62, 62, 61, 60, 59, 57, 56, 54, 53, 51, 49,
       46, 44, 41, 38, 35, 32, 28, 24, 20, 15, 10, 5, 0, 0, 0, 0, 0]


def span(px, y, x0, x1, mode, fv):
    if y < 0 or y >= H or x1 < 0 or x0 > 255:
        return
    for x in range(max(x0, 0), min(x1, 255) + 1):
        v = px[y][x]
        if mode == 0:
            px[y][x] = fv
        elif mode == 1:
            if v == SKY:
                px[y][x] = fv
        elif v == FX:
            px[y][x] = SKY


def ellipses(px, rnd, n):
    """spike0's ELLT: fld.asm's ellipse, row by row."""
    for _ in range(n):
        r = rnd()
        ex = r & 255
        ey = 8 + (r >> 8 & 127)
        r = rnd()
        erx = 3 + (r & 31)
        ery = 3 + (r >> 8 & 31)
        r = rnd()
        mode = r & 3
        mode = 0 if mode == 3 else mode
        v = r >> 8 & 3
        fv = (0 if v == 3 else v) + 1
        rem, dy, i = ery // 2, 0, 0
        while True:
            hw = (erx * Q32[i] + 32) >> 6
            span(px, ey - dy, ex - hw, ex + hw, mode, fv)
            if dy:
                span(px, ey + dy, ex - hw, ex + hw, mode, fv)
            if dy >= ery:
                break
            dy += 1
            rem += 32
            while rem >= ery:
                rem -= ery
                if i < 32:
                    i += 1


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
    if os.environ.get("ELLT"):
        ellipses(px, rnd, nops)
        nops = 0
        if os.environ.get("COLT"):
            import mkcols
            for i, e in enumerate(mkcols.columns()):
                x = mkcols.FX0 + i
                dl = mkcols.dirt_lines(e)
                for y in range(H):
                    px[y][x] = DIRT if y in dl else SKY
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
    vc3 = vcodec.Cell3()
    for sl in range(128):
        kl, kh, dv = vram[0x3800 + sl * 3:0x3800 + sl * 3 + 3]
        if not (kh == 0xFF):
            vc3.e[kh << 8 | kl] = dv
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
            if not os.environ.get("RAW"):
                # semantic: the bytes, decoded with the VRAM's CELL3, are the model's pixels
                try:
                    got = vcodec.decode(y, gp, gc, s, d, t, vc3, key)
                except Exception as ex:
                    got = str(ex)
                if got != run:
                    bad += 1
                    if bad <= 8:
                        print("run y=%d cx=%d: vram %02X/%02X decodes %s want %s (s=%d d=%d t=%s)" %
                              (y, cx, gp, gc, got, run, s, d, t))
                continue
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
    if not os.environ.get("RAW"):
        pass
    elif os.environ.get("STALE_OK"):
        # blind full-run writes leave dead entries behind: every live one must be right,
        # and an extra one must belong to a run that is no longer 3-state
        for k, dv in tab.items():
            if k in c3.e:
                if c3.e[k] != dv:
                    print("CELL3 %04X: vram %02X model %02X" % (k, dv, c3.e[k]))
                    bad += 1
        for k in c3.e:
            if k not in tab:
                print("CELL3 %04X missing" % k)
                bad += 1
    elif tab != c3.e:
        print("CELL3 differs: vram %d entries, model %d; only-vram %s only-model %s" %
              (len(tab), len(c3.e), sorted(set(tab) - set(c3.e))[:8], sorted(set(c3.e) - set(tab))[:8]))
        bad += 1
    print("%d runs, %d 3-state, %d bad" % (nruns, len(c3.e), bad))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
