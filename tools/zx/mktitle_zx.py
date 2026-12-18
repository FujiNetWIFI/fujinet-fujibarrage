#!/usr/bin/env python3
"""mktitle_zx.py OUT.bin [PREVIEW.png] -- the ZX Spectrum's title picture: the
PC's and the Master System's sunset (tools/sms/mktitle_sms.py: two tanks, one's
shell arcing over to burst by the other, FUJIBARRAGE over it all), drawn in the
Spectrum's 15 colours, then fitted to NIRVANA+'s blocks: rows 1-20 two colours
for each 8x2 block, rows 0 and 21-23 for each 8x8 cell, ink and paper bright or
not together; each pixel the nearer of its block's two. No dither.

OUT.bin, what src/zxspectrum/title.c shows (a card RAM page, 4K at most;
both streams tools/mktitle_coco.py's lz_pack, src/tms9918/lzd.asm unpacks):
    0       the bitmap stream's offset (2 bytes, little-endian)
    2       rows 1-20's attributes, band by band (80 x 32), packed
    then    the bitmap (6144 bytes, the screen's own order), packed
Rows 0 and 21-23 have one attribute each, the code's (PLAIN).
"""
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
sys.path.insert(0, HERE)
import mktitle_coco as mt     # noqa: E402
from mklook_zx import C, rgb  # noqa: E402

W, H, PAR = 256, 192, 67
PLAIN = {0: ("W", "K"), 21: ("Y", "K"), 22: ("W", "K"), 23: ("w", "K")}   # (title.asm's)
TANK = ["....SSSS....", "...SSHHSS...", ".SSSSSSSSSS.", "SSSSSSSSSSSS", "KSKSKSKSKSKS", ".KKKKKKKKKK."]


def draw():
    cv = mt.Canvas(W, H, C("K"))
    horizon = 140
    # the sky: night (the words on it), then a sunset's glow down to the
    # horizon, a band of each colour on 2-line bounds
    sky = [(72, "K"), (88, "b"), (102, "m"), (114, "r"), (126, "R"), (H, "Y")]
    for y in range(H):
        col = next(c for (end, c) in sky if y < end)
        for x in range(W):
            cv.set(x, y, C(col))
    rnd = random.Random(7)
    for _ in range(60):                     # stars in the night
        x, y = rnd.randrange(W), rnd.randrange(0, 70)
        cv.set(x, y, C(rnd.choice("Ww")))
    sx, sy, sr = 176, horizon, 28           # the sun on the horizon, banded
    for y in range(sy - sr, sy):
        if (sy - y) % 6 == 1 and y > sy - 18:
            continue
        for x in range(sx - 40, sx + 41):
            if ((x - sx) * PAR / 64) ** 2 + (y - sy) ** 2 <= sr * sr:
                cv.set(x, y, C("WYYY"[min(3, (y - (sy - sr)) * 4 // sr)]))
    farh = mt.hills(W, 130, 12, 0.039, 0.096, 1.3)
    for x in range(W):
        for y in range(farh[x], H):
            cv.set(x, y, C("m" if y - farh[x] < 6 else "b"))
    nearh = mt.hills(W, 152, 10, 0.025, 0.062, 0.4)
    for x in range(W):
        for y in range(nearh[x], H):
            d = y - nearh[x]
            if d < 2:
                col = "Y" if d == 0 else "y"
            else:
                col = "r" if (y // 6) % 3 == 0 and d > 5 else "y"
            cv.set(x, y, C(col))
    lx, rx = 50, 212
    red = {"S": C("R"), "K": C("K"), "H": C("W")}
    blue = {"S": C("C"), "K": C("K"), "H": C("W")}
    mt.tank(cv, lx, nearh[lx] + 1, TANK, red, 2, 2, 52, PAR, 9, 2, C("R"))
    mt.tank(cv, rx, nearh[rx] + 1, TANK, blue, 2, 2, 150, PAR, 9, 2, C("C"))
    pts = mt.arc(lx + 10, nearh[lx] - 18, rx - 28, nearh[rx - 28] - 2, 80, 50)
    for k, (x, y) in enumerate(pts[:-3]):
        if k % 2 == 0:                      # (white where the band is bright or black, else grey)
            band = cv.get(int(x), int(y))
            dot = C("W") if band & 8 or not band & 7 else C("w")
            cv.set(int(x), int(y), dot)
            cv.set(int(x) + 1, int(y), dot)
    bx, by = int(pts[-1][0]), int(pts[-1][1])
    mt.burst(cv, bx, by, 11, PAR, [(0.3, C("W")), (0.55, C("Y")), (0.8, C("R")), (1.01, C("r"))])
    f = mt.font3()
    b3 = lambda ch: mt.glyph_bits3(f, ch)
    s = "FUJIBARRAGE"
    sxl, syl, cw = 3, 3, 7
    wl = len(s) * cw * sxl
    logo = "WWWYYYYRRRRR"                   # a colour a 2-line band (the logo from line 12)
    mt.logo(cv, b3, s, (W - wl) // 2 + 1, 12, sxl, syl, cw,
            lambda x, y: C(logo[min(11, max(0, y - 2) // 2)]), C("K"))
    tag = "AIM, FIRE, TALK TRASH."
    tw = len(tag) * 8
    mt.text(cv, b3, tag, (W - tw) // 2, 48, C("W"))
    cr = "POWERED BY NIRVANA+"
    mt.text(cv, b3, cr, (W - len(cr) * 8) // 2, 64, C("C"))
    # the plain rows: 21 PRESS FIRE, 23 the way back
    cv.rect(0, 168, W, H, C("K"))
    press = "PRESS FIRE"
    mt.text(cv, b3, press, (W - len(press) * 8) // 2, 168, C("Y"))
    hint = "BREAK: CONFIG"
    mt.text(cv, b3, hint, (W - len(hint) * 8) // 2, 184, C("w"))
    return cv


def dist(a, b):
    return sum((x - y) ** 2 for x, y in zip(rgb(a), rgb(b)))


def fit(pixels, pair=None):
    """(ink, paper, bits a line) for a block's pixels (lists of 8 codes a line):
    the pair sharing BRIGHT (or with black) that leaves the least error (or
    the one given)"""
    cols = sorted(set(p for line in pixels for p in line))
    ok = lambda a, b: not ((a & 7) and (b & 7) and (a & 8) != (b & 8))
    if pair:
        pairs = [pair]
    elif len(cols) == 1 or (len(cols) == 2 and ok(*cols)):
        pairs = [(cols[0], cols[-1])]
    else:
        pairs = [(a, b) for a in range(16) for b in range(a, 16) if ok(a, b)]
    best = None
    for a, b in pairs:
        err = sum(min(dist(p, a), dist(p, b)) for line in pixels for p in line)
        if best is None or err < best[0]:
            best = (err, a, b)
    _, ink, paper = best
    if not pair and (ink == paper or len(cols) == 1):
        ink = paper = cols[0] if len(cols) == 1 else ink
    bits = []
    for line in pixels:
        v = 0
        for x, p in enumerate(line):
            if dist(p, ink) < dist(p, paper):
                v |= 0x80 >> x
        bits.append(v)
    return ink, paper, bits


def attr(ink, paper):
    b = (paper if paper & 7 else ink) & 8
    return (0x40 if b else 0) | (paper & 7) << 3 | (ink & 7)


def build(cv):
    bitmap = bytearray(6144)
    mc = bytearray(80 * 32)
    plain = bytearray(4 * 32)
    shown = [[0] * W for _ in range(H)]

    def put(y0, n, c, ink, paper, bits):
        for i in range(n):
            y = y0 + i
            addr = (y & 0xC0) << 5 | (y & 7) << 8 | (y & 0x38) << 2 | c
            bitmap[addr] = bits[i]
            for x in range(8):
                shown[y][c * 8 + x] = ink if bits[i] & (0x80 >> x) else paper

    for row in range(24):
        for c in range(32):
            if 1 <= row <= 20:
                for k in range(4):
                    y0 = row * 8 + 2 * k
                    px = [[cv.get(c * 8 + x, y0 + i) for x in range(8)] for i in range(2)]
                    ink, paper, bits = fit(px)
                    mc[((row - 1) * 4 + k) * 32 + c] = attr(ink, paper)
                    put(y0, 2, c, ink, paper, bits)
            else:
                y0 = row * 8
                px = [[cv.get(c * 8 + x, y0 + i) for x in range(8)] for i in range(8)]
                ink, paper, bits = fit(px, tuple(C(ch) for ch in PLAIN[row]))
                plain[[0, 21, 22, 23].index(row) * 32 + c] = attr(ink, paper)
                put(y0, 8, c, ink, paper, bits)
    return bytes(bitmap), bytes(mc), bytes(plain), shown


def main():
    out = sys.argv[1]
    cv = draw()
    bitmap, mc, plain, shown = build(cv)
    packed = mt.lz_pack(bitmap)
    assert mt.lz_unpack(packed) == bitmap
    pattr = mt.lz_pack(mc)
    assert mt.lz_unpack(pattr) == mc
    blob = (2 + len(pattr)).to_bytes(2, "little") + pattr + packed
    if len(blob) > 4096:
        sys.exit("mktitle_zx.py: %d bytes, over a 4K page" % len(blob))
    open(out, "wb").write(blob)
    wrong = sum(1 for y in range(H) for x in range(W) if shown[y][x] != cv.get(x, y))
    print("mktitle_zx.py: %s: %d bytes (attributes packed to %d, bitmap to %d); %d pixels off the drawing"
          % (out, len(blob), len(pattr), len(packed), wrong))
    if len(sys.argv) > 2:
        from PIL import Image
        im = Image.new("RGB", (W, H))
        im.putdata([rgb(shown[y][x]) for y in range(H) for x in range(W)])
        im.resize((W * 2, H * 2), Image.NEAREST).save(sys.argv[2])


if __name__ == "__main__":
    main()
