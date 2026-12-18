#!/usr/bin/env python3
"""mklook_zx.py -- the ZX Spectrum field's look: the skies, the dirt's strata,
the fire, the tanks, as NIRVANA+'s 8x2 blocks show them (src/zxspectrum/
field.asm builds the same band table at field_open; render.asm draws by the
same block rules).

    mklook_zx.py tables OUT.asm               the skies, dirts, fire and tanks for the Z80
    mklook_zx.py preview OUTDIR [RVDIR ...]   PNGs: every sky x dirt palette on refview's
                                              fields (shotN.px/.tanks), and example screens

A colour is a hue (0 black, 1 blue, 2 red, 3 magenta, 4 green, 5 cyan, 6 yellow,
7 white) and BRIGHT (8). A block (8 pixels by 2 lines; row 0's cells 8 by 8)
shows two colours, ink and paper, at one brightness. No dither: skies are
bands of their colours down the field, the dirt strata of its two, a 2-line
band each at the finest.

The rules, a block at a time (the field's pixels: sky, dirt, fire; the tanks
over them):
  sky only      the band's sky colour (a starry sky: its stars in white)
  dirt only     the band's dirt colour
  sky and dirt  the dirt's hue at the sky's brightness on the sky: the sky
                stays exact everywhere, the surface's line or two of dirt
                takes the shade (a black sky: the dirt's own)
  fire          the fire's colour on whichever of sky and dirt has more of
                the rest, at the fire's brightness (a glow)
  a tank        its seat's hue on whichever has more of the rest, at that
                one's brightness (white where the hue is the paper's; black
                on white)
A band's dirt never takes the sky's colour there (its other colour, else
grey), nor does a surface block's.
"""
import os
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))

FIELD_W, FIELD_H, BANDS = 256, 168, 84
PAR = 67                        # the Spectrum's pixel, 64ths (field.h)

LV = (0, 191)
LB = (0, 255)


def rgb(c):
    """a colour code's RGB, as MAME shows it"""
    lv = LB if c & 8 else LV
    h = c & 7
    return (lv[1] if h & 2 else 0, lv[1] if h & 4 else 0, lv[1] if h & 1 else 0)


NAMES = "KbrmgcywKBRMGCYW"


def C(s):
    return NAMES.index(s)


# the skies (SKY_*): their colours top down, bands of equal height
SKIES = [
    ("plain", "C"),
    ("gradient", "bBcC"),
    ("stars", "K"),
    ("storm", "Kbw"),
    ("sunset", "bmrRY"),
    ("cavern", "KKr"),
    ("black", "K"),
    ("random", "bBcC"),         # (the server resolves it: the gradient's, for safety)
]
# the dirt palettes (the server's 0-7): the top strata's colour, the deep ones'
DIRTS = [
    ("brown", "y", "r"),
    ("green", "G", "g"),
    ("grey", "w", "K"),
    ("red", "R", "r"),
    ("ochre", "Y", "y"),
    ("blue", "B", "b"),
    ("purple", "M", "m"),
    ("orange", "Y", "R"),
]
FIRE = "WYYRRRYY"
TOP_LEVELS = 10                 # the dirt's top colour above level 10 of 12 (y < 140), with
                                # the deep colour's stripes from level 6 (y 84) down               # the fire's colours, by row, cycling
SEAT_HUE = [2, 6, 7, 4, 3, 5, 1, 6, 7, 4]       # (scr.asm's _seat_hue)
GREY = C("w")


def bright(c):
    return c & 8


def hue(c):
    return c & 7


def at_bright(h, c):
    """hue h at colour c's brightness (black: bright)"""
    if hue(c) == 0:
        return h | 8
    return h | (c & 8)


def bands(sky, pal):
    """[(sky, dirt, mixed dirt) colour codes] for each 2-line band: the Z80's
    styles routine, the same steps"""
    stops = [C(ch) for ch in SKIES[sky & 7][1]]
    top, deep = (C(ch) for ch in DIRTS[pal & 7][1:])
    out = []
    n = len(stops)
    for p in range(BANDS):
        s = stops[0] if p < 4 else stops[p * n // BANDS]  # (row 0: plain, the top colour)
        level = p * 12 // BANDS
        if (p // 4) % 3 == 1:   # every third 4-band (8-line) stripe: deeper
            level += 4
        d = top if level < TOP_LEVELS else deep
        if d == s:              # never the sky's colour
            d = deep if d == top else top
            if d == s:
                d = GREY if s != GREY else C("Y")
        m = at_bright(hue(d), s)
        if m == s:              # the surface's shade would vanish into the sky
            m = at_bright(hue(top if d == deep else deep), s)
            if m == s:          # (a black outline, or white on a black sky)
                m = 0 if hue(s) else C("W")
        out.append((s, d, m))
    return out


def star_byte(y, x8):
    """the stars on line y in column x8 (a sky-only block of a starry sky)"""
    seed = (y * 37 + 11) & 255
    return STARB[(seed + x8) & 255]


def make_starb():
    import random
    rnd = random.Random(1987)
    b = [0] * 256
    for i in range(256):
        if rnd.random() < 0.09:
            b[i] = 0x80 >> rnd.randrange(8)
    return b


STARB = make_starb()

# the tank: its body 7 by 5 over its foot, the barrel 3 pixels from the
# turret's top at its angle (the Adam's, at the Spectrum's aspect)
BODY = ["..SSS...", ".SSSSS..", "SSSSSSS.", "SSSSSSS.", "S.S.S.S."]


def tank_rows(angle, pennant):
    import math
    px = [[0] * 8 for _ in range(8)]
    for j, row in enumerate(BODY):
        for i, ch in enumerate(row):
            if ch == "S":
                px[3 + j][i] = 1
    r = math.radians(angle)
    for k in range(1, 4):
        x = 3 + int(math.floor(k * math.cos(r) + 0.5))
        y = 3 - int(math.floor(k * math.sin(r) * 64 / PAR + 0.5))
        if 0 <= x < 8 and 0 <= y < 8:
            px[y][x] = 1
    if pennant:
        fx = 0 if angle <= 90 else 6
        for (dx, dy) in ((0, 0), (1, 0), (0, 1), (0, 2)):
            px[dy][fx + dx] = 1
    return [sum(px[y][x] << (7 - x) for x in range(8)) for y in range(8)]


def tanks_mask(tanks, me):
    """{(x, y): seat} of the tanks' pixels (x the middle, y the foot)"""
    m = {}
    for s, (on, x, y, angle) in enumerate(tanks):
        if not on:
            continue
        rows = tank_rows(min(180, (angle + 5) // 10 * 10), s == me)
        for j in range(8):
            for i in range(8):
                if rows[j] & (0x80 >> i):
                    xx, yy = x - 3 + i, y - 8 + j
                    if 0 <= xx < FIELD_W and 0 <= yy < FIELD_H:
                        m[(xx, yy)] = s
    return m


def render(px, sky, pal, tanks=(), me=None, phase=0):
    """the field as the Spectrum shows it: a list of FIELD_H rows of RGB
    tuples. px[y][x]: 0 sky, 1 dirt, 2 fire."""
    bt = bands(sky, pal)
    starry = sky == 2
    tm = tanks_mask(tanks, me)
    img = [[(0, 0, 0)] * FIELD_W for _ in range(FIELD_H)]
    # blocks: row 0 as 8x8 cells, then 2-line bands
    blocks = [(0, 8)] + [(y, 2) for y in range(8, FIELD_H, 2)]
    for (y0, h) in blocks:
        s, d, m = bt[y0 // 2]
        frow = (y0 // 8 + phase) & 7
        fire = C(FIRE[frow])
        for c in range(32):
            cells = [(x, y) for y in range(y0, y0 + h) for x in range(c * 8, c * 8 + 8)]
            cls = {p: px[p[1]][p[0]] for p in cells}
            tk = [p for p in cells if p in tm]
            n_sky = sum(1 for p in cells if cls[p] == 0)
            n_dirt = sum(1 for p in cells if cls[p] == 1)
            n_fire = sum(1 for p in cells if cls[p] == 2)
            ink_px = set()
            if tk:
                seat = tm[tk[0]]
                rest = [p for p in cells if p not in tm]
                ns = sum(1 for p in rest if cls[p] == 0)
                nd = sum(1 for p in rest if cls[p] == 1)
                nf = sum(1 for p in rest if cls[p] == 2)
                paper = fire if nf > max(ns, nd) else (d if nd > ns else s)
                ink = at_bright(SEAT_HUE[seat], paper)
                if hue(ink) == hue(paper):
                    ink = at_bright(7, paper) if hue(paper) != 7 else (paper & 8)
                ink_px = set(tk)
            elif n_fire:
                paper = d if n_dirt > n_sky else s
                paper = hue(paper) | (fire & 8)
                ink = fire
                if hue(paper) == hue(ink):
                    paper = 0
                ink_px = {p for p in cells if cls[p] == 2}
            elif n_dirt == len(cells):
                paper = ink = d
            elif n_sky == len(cells):
                paper = s
                ink = C("W") if (y0 // 2) % 3 else C("w")
                if hue(s) != 0:
                    ink = at_bright(7, s)
                if starry:
                    ink_px = {(x, y) for (x, y) in cells
                              if star_byte(y, c) & (0x80 >> (x & 7))}
            else:
                paper = s
                ink = m if hue(s) else d
                ink_px = {p for p in cells if cls[p] == 1}
            for p in cells:
                img[p[1]][p[0]] = rgb(ink if p in ink_px else paper)
    return img


# ---- the Z80's tables -----------------------------------------------------------

def tables(path):
    L = ["; GENERATED by tools/zx/mklook_zx.py: do not edit.",
         "; The field's look (src/zxspectrum/field.asm's styles builds a band table",
         "; from these; render.asm draws by its rules). A colour: hue | BRIGHT 8.",
         "; (the renderer's, resident: the fire, the stars; field.asm's, in its FAR",
         "; page: the skies, the dirts, the tanks)",
         "        SECTION FARF",
         "        PUBLIC  zl_skies, zl_dirts, zl_fire, zl_starb, zl_tanks"]
    L.append("; the skies (SKY_*): the count of colours, then the colours, top down (8 bytes each)")
    L.append("zl_skies:")
    for name, cs in SKIES:
        b = [len(cs)] + [C(ch) for ch in cs]
        b += [0] * (8 - len(b))
        L.append("        defb    %s      ; %s" % (", ".join("$%02X" % v for v in b), name))
    L.append("; the dirt palettes: the top strata's colour, the deep ones'")
    L.append("zl_dirts:")
    for name, top, deep in DIRTS:
        L.append("        defb    $%02X, $%02X     ; %s" % (C(top), C(deep), name))
    L.append("; the tanks: 19 angles (0-180 by 10) then the same with the pennant (ours);")
    L.append("; 8 rows each, the foot under the last")
    L.append("zl_tanks:")
    for pen in (0, 1):
        for a in range(0, 181, 10):
            L.append("        defb    " + ", ".join("$%02X" % v for v in tank_rows(a, pen)))
    L.append("        SECTION rodata_user")
    L.append("; the fire's colours by row, cycling")
    L.append("zl_fire: defb   %s" % ", ".join("$%02X" % C(ch) for ch in FIRE))
    L.append("; the stars: a line's byte in column c is zl_starb[(y * 37 + 11 + c) & 255]")
    L.append("zl_starb:")
    for i in range(0, 256, 16):
        L.append("        defb    " + ", ".join("$%02X" % v for v in STARB[i:i + 16]))
    open(path, "w").write("\n".join(L) + "\n")


# ---- previews -------------------------------------------------------------------

def load_field(rvdir, n):
    raw = open(os.path.join(rvdir, "shot%d.px" % n), "rb").read()
    px = [list(raw[y * FIELD_W:(y + 1) * FIELD_W]) for y in range(FIELD_H)]
    tk = open(os.path.join(rvdir, "shot%d.tanks" % n), "rb").read()
    tanks = [(tk[i * 4], tk[i * 4 + 1], tk[i * 4 + 2], tk[i * 4 + 3] * 2) for i in range(len(tk) // 4)]
    return px, tanks


def cavern(seed=5):
    import math
    px = [[0] * FIELD_W for _ in range(FIELD_H)]
    for x in range(FIELD_W):
        floor = int(118 + 22 * math.sin(x / 23.0 + seed) + 9 * math.sin(x / 7.0))
        roof = int(34 + 14 * math.sin(x / 31.0 + 2 * seed) + 6 * math.sin(x / 9.0 + 1))
        for y in range(FIELD_H):
            if y < roof or y >= floor:
                px[y][x] = 1
    return px


def blast(px, cx, cy, r, crater=False):
    """a fireball (fire over sky and dirt), or the crater it leaves"""
    out = [row[:] for row in px]
    for y in range(max(0, cy - r), min(FIELD_H, cy + r + 1)):
        for x in range(max(0, cx - r * 2), min(FIELD_W, cx + r * 2 + 1)):
            dx = (x - cx) * PAR / 64.0
            if dx * dx + (y - cy) ** 2 * 1.0 <= r * r:
                out[y][x] = 0 if crater else 2
    return out


def save(img, path, scale=1):
    from PIL import Image
    h, w = len(img), len(img[0])
    im = Image.new("RGB", (w, h))
    im.putdata([p for row in img for p in row])
    if scale > 1:
        im = im.resize((w * scale, h * scale), Image.NEAREST)
    im.save(path)
    return im


def preview(outdir, rvdirs):
    from PIL import Image, ImageDraw
    os.makedirs(outdir, exist_ok=True)
    fields = []
    for d in rvdirs:
        for n in (3, 2, 1):
            if os.path.exists(os.path.join(d, "shot%d.px" % n)):
                fields.append(load_field(d, n))
                break
    if not fields:
        sys.exit("mklook_zx.py: no refview fields (shotN.px)")
    cav = (cavern(), [(1, 60, 0, 45), (1, 190, 0, 120)])
    # tanks of the cavern on its floor
    cpx = cav[0]
    ctanks = []
    for (on, x, _, a) in cav[1]:
        y = next(yy for yy in range(FIELD_H) if cpx[yy][x] == 1 and yy > 60)
        ctanks.append((on, x, y, a))
    cav = (cpx, ctanks)
    # the contact sheet: a row a sky, a column a dirt palette
    pad = 4
    tw, th = FIELD_W, FIELD_H
    sheet = Image.new("RGB", (8 * (tw + pad) + 60, 7 * (th + pad) + 20), (40, 40, 40))
    dr = ImageDraw.Draw(sheet)
    for sky in range(7):
        px, tanks = cav if sky == 5 else fields[sky % len(fields)]
        fx = blast(px, 128, 70, 14) if sky in (1, 4) else px
        for pal in range(8):
            img = render(fx, sky, pal, tanks, me=0)
            im = Image.new("RGB", (tw, th))
            im.putdata([p for row in img for p in row])
            sheet.paste(im, (60 + pal * (tw + pad), 20 + sky * (th + pad)))
        dr.text((2, 20 + sky * (th + pad) + th // 2), SKIES[sky][0], fill=(255, 255, 255))
    for pal in range(8):
        dr.text((60 + pal * (tw + pad) + 4, 4), DIRTS[pal][0], fill=(255, 255, 255))
    sheet.save(os.path.join(outdir, "sheet.png"))
    # single screens at 2x: each sky on a field, a dirt palette each
    for sky in range(7):
        px, tanks = cav if sky == 5 else fields[sky % len(fields)]
        img = render(px, sky, sky % 8, tanks, me=0)
        save(img, os.path.join(outdir, "sky%d-%s.png" % (sky, SKIES[sky][0])), 2)
    print("mklook_zx.py: %s" % outdir)


def main():
    if len(sys.argv) >= 3 and sys.argv[1] == "tables":
        tables(sys.argv[2])
    elif len(sys.argv) >= 4 and sys.argv[1] == "preview":
        preview(sys.argv[2], sys.argv[3:])
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
