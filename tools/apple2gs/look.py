#!/usr/bin/env python3
"""look.py WORK OUT -- pictures of the Apple IIgs's screens before (and
beside) the client: refview's own fields (WORK/nuke, WORK/inferno and their
.h) in art.py's colours, the text screens in their layout. Pillow."""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..")]
import art                      # noqa: E402
import title                    # noqa: E402
import mkgfx_coco as mc         # noqa: E402
import mktitle_coco as mt       # noqa: E402
from PIL import Image           # noqa: E402

F = mt.font3()
NAMES = ["GS", "HAROLD", "MABEL", "GUS", "DOLORES", "FRITZ", "PEARL", "OTTO", "IRMA", "CLYDE"]
BAR = mc.barrels(8, 55, 8, -5, -1)


class Screen:
    def __init__(self):
        self.px = [[0] * 320 for _ in range(200)]
        self.scb = [0] * 200
        self.pals = [[0] * 16 for _ in range(16)]

    def set(self, x, y, c):
        if 0 <= x < 320 and 0 <= y < 200:
            self.px[y][x] = c

    def image(self):
        im = Image.new("RGB", (320, 200))
        im.putdata([art.rgb8(self.pals[self.scb[y]][c]) for y in range(200) for c in self.px[y]])
        return im

    def cell(self, row, col, ch, ink, low, ground):
        g = mt.glyph_bits3(F, ch)
        for y in range(8):
            for x in range(8):
                c = (ink if y < 4 else low) if g[y][x] else ground
                self.set(col * 8 + x, row * 8 + y, c)

    # -- the HUD: words are (column, text, ink)
    def hud(self, rows):
        self.pals[15] = art.HUD
        for y in range(176, 200):
            self.scb[y] = 15
            self.px[y] = [11] * 320
        for r, words in enumerate(rows):
            for col, s, ink in words:
                low = {1: 12, 13: 14}.get(ink, ink)
                for i, ch in enumerate(s):
                    self.cell(22 + r, col + i, ch, ink, low, 11)

    # -- a text screen's row
    def row(self, r, look, words, seat=None):
        for y in range(8):
            self.scb[r * 8 + y] = art.LOOKS.index(look) * 4 + y // 2
        ground = art.GROUND if seat is None else 1 + seat
        for y in range(8):
            self.px[r * 8 + y] = [ground] * 320
        for col, s, ink in words:
            for i, ch in enumerate(s):
                self.cell(r, col + i, ch, 0 if seat is not None else ink, 0 if seat is not None else ink, ground)


def tanks(sc, tk, me, balloon=None):
    for s, (x, y, a) in enumerate(tk):
        if x is None:
            continue
        rows = mc.TANK3
        for j, r in enumerate(rows):
            for i, c in enumerate(r):
                if c != ".":
                    sc.set(x - 6 + i, y - 6 + j, {"S": 1 + s, "K": 0, "H": 1}[c])
        b = BAR[(a if a <= 90 else 180 - a) // 5 * 16:][:16]
        for i in range(0, 16, 2):
            dx = b[i] if a <= 90 else -1 - b[i]
            sc.set(x + dx, y + b[i + 1], 1 + s)
        if s == me:
            for j, r in enumerate(mc.FLAG3):
                for i, c in enumerate(r):
                    if c == "W":
                        sc.set(x - 6 + i, y - 10 + j, 1)
    if balloon:
        s, t = balloon
        x, y, _ = tk[s]
        w = len(t) * 8 + 2
        x0, y0 = min(max(x - w // 2, 0), 320 - w), max(y - 22, 0)
        for yy in range(10):
            for xx in range(w):
                sc.set(x0 + xx, y0 + yy, 0)
        for k, ch in enumerate(t):
            for yy, r in enumerate(mt.glyph_bits3(F, ch)):
                for xx, b in enumerate(r):
                    if b:
                        sc.set(x0 + 1 + k * 8 + xx, y0 + 1 + yy, 1)


def read_tanks(h):
    t = open(h).read()
    col = lambda n: [int(v) for v in re.search(n + r"\[10\] = \{(.*?)\};", t, re.S).group(1).replace("\n", "").split(",") if v.strip()]
    turn = [50, 120, 95, 140, 60, 75, 30, 155, 105, 45]     # (they all start straight up)
    return [(x, y, a // 90 * k) for x, y, a, k in zip(col("fix_tx"), col("fix_ty"), col("fix_ta"), turn)]


def moved(tk, path):            # refview's .tanks: x a byte, the angle halved
    d = open(path, "rb").read()
    out = []
    for i, (x, _, _) in enumerate(tk):
        on, bx, y, a = d[i * 4:i * 4 + 4]
        nx = min((bx, bx + 256), key=lambda c: abs(c - x))
        out.append((nx if on else None, y, a * 2))
    return out


def field(sc, px, sky, dirt, phase=0, flash=False):
    pats = art.patterns()
    sc.pals[:15] = art.field_palettes(sky, dirt, phase, flash)
    sc.scb[:176] = art.field_lines()
    for y in range(176):
        o = pats[2][y]
        for x in range(320):
            v = px[y * 320 + x] + 1             # (refview: sky 0, dirt 1, fire 2)
            k = (x + o) & 511
            sc.px[y][x] = 0 if v == 0 else pats[0][k] if v == 1 else pats[1][k] if v == 2 else art.FIRE


def aim_hud(sc, s, a, p, wpn, n, mine):
    L, V = 13, 1
    sc.hud([[(0, NAMES[s], 1 + s), (10, "ANGLE", L), (16, str(a), V), (21, "POWER", L), (27, str(p), V),
             (33, "E", L), (35, "100", V)],
            [(0, wpn, V), (17, "X", L), (18, str(n), V), (24, "WIND", L), (29, ">", V), (31, "12", V)],
            [(0, "ROUND", L), (6, "3", V), (9, "OF", L), (12, "10", V)]
            + ([(16, "YOUR TURN: AIM, FIRE", V)] if mine else [(16, NAMES[s], 1 + s), (16 + len(NAMES[s]), " AIMS", V)])
            + [(37, "24", V)]])


def text_screen(title_words):
    sc = Screen()
    sc.pals = art.text_palettes()
    for r in range(25):
        sc.row(r, "TEXT", [])
    return sc


def main():
    work, out = sys.argv[1:3]
    os.makedirs(out, exist_ok=True)
    shots = {}
    fields = {n: [open("%s/%s/shot1_%04d.px" % (work, n, f), "rb").read()
                  for f in range(8, 1000, 8) if os.path.exists("%s/%s/shot1_%04d.px" % (work, n, f))]
              for n in ("nuke", "inferno")}
    tk0 = {n: read_tanks("%s/%s.h" % (work, n)) for n in fields}

    sc = Screen()                                   # aiming, with a word
    field(sc, fields["nuke"][0], 1, 0)
    tanks(sc, tk0["nuke"], 0, (4, "TAKE THAT, CLYDE!"))
    aim_hud(sc, 0, 52, 312, "MEGA MIRV", 2, True)
    shots["aim"] = sc.image()

    for name, i in (("nuke", 0), ("inferno", 0)):    # the frame with the most fire
        i = max(range(len(fields[name])), key=lambda k: fields[name][k].count(2))
        sc = Screen()
        field(sc, fields[name][i], 4 if name == "nuke" else 2, 3 if name == "nuke" else 5, 3)
        tanks(sc, moved(tk0[name], "%s/%s/shot1_%04d.tanks" % (work, name, i * 8 + 8)), 0)
        aim_hud(sc, 9 if name == "nuke" else 1, 16, 408, name.upper(), 1, False)
        shots[name] = sc.image()

    sheet = Image.new("RGB", (4 * 328 - 8, 2 * 208 - 8), (40, 40, 40))   # every sky, every dirt
    for k in range(8):
        sc = Screen()
        n = "nuke" if k % 2 == 0 else "inferno"
        field(sc, fields[n][0], k, k)
        tanks(sc, tk0[n], 0)
        aim_hud(sc, k, 45, 300, "MISSILE", 5, False)
        sheet.paste(sc.image(), (k % 4 * 328, k // 4 * 208))

    I, L, D = art.INK, art.LABEL, art.DIM
    sc = text_screen(None)                          # the shop
    sc.row(0, "HEAD", [(1, "SHOP", L), (8, "ROUND", L), (14, "3", I), (24, "CASH", L), (29, "48250", I)])
    sc.row(1, "TEXT", [(1, "ITEM                PRICE  BUNDLE  OWN", L)])
    stock = [("MISSILE", 1875, 5, 12), ("MINI NUKE", 10000, 3, 3), ("NUKE", 12000, 1, 1), ("HOPPER", 10000, 2, 0),
             ("CLUSTER BOMB", 7000, 2, 0), ("MIRV", 10000, 3, 6), ("MEGA MIRV", 20000, 1, 2), ("NAPALM", 10000, 10, 0),
             ("INFERNO", 20000, 2, 0), ("TRACER", 10, 20, 20), ("SMOKE TRACER", 500, 10, 0),
             ("LIGHT ROLLER", 5000, 10, 0), ("ROLLER", 6000, 5, 5), ("HEAVY ROLLER", 6750, 2, 0),
             ("SHOVEL CHARGE", 2000, 10, 0), ("SHOVEL BLAST", 5000, 5, 0), ("DIRT BUSTER", 5000, 5, 0),
             ("HEAVY BUSTER", 7500, 2, 0), ("LIGHT DRILL", 3000, 10, 0)]
    for k, (n, p, b, o) in enumerate(stock):
        sc.row(2 + k, "HILITE" if k == 6 else "TEXT",
               [(1, n, I), (21, str(p), I), (27, "X%d" % b, I)] + ([(34, str(o), I)] if o else []))
    sc.row(22, "TEXT", [(1, "FIRE BUYS  LEFT SELLS  RETURN: DONE", L)])
    sc.row(23, "TEXT", [(36, "41", I)])
    shots["shop"] = sc.image()

    sc = text_screen(None)                          # the waiting room
    sc.row(0, "HEAD", [(1, "FUJIBARRAGE:", L), (14, "MAIN STREET", I)])
    for s in range(10):
        if s < 7:
            sc.row(2 + s * 2, "TEXT", [(2, NAMES[s], 0)] + ([(30, "HOST", 0)] if s == 0 else
                   [(12, "BOT", 0), (16, ["ROOKIE", "GUNNER", "SNIPER"][s % 3], 0)] if s > 2 else []), seat=s)
        else:
            sc.row(2 + s * 2, "TEXT", [(2, "- OPEN -", D)])
    sc.row(23, "TEXT", [(1, "FIRE STARTS (BOTS FILL)  S SETTINGS", L)])
    shots["wait"] = sc.image()

    sc = Screen()
    sc.px, sc.scb, sc.pals = title.picture()
    shots["title"] = sc.image()

    big = lambda im, k: im.resize((im.width * k, round(im.height * k * 1.2)), Image.NEAREST)
    for n, im in shots.items():
        big(im, 3).save("%s/%s.png" % (out, n))
    big(sheet, 1).resize((sheet.width * 2, round(sheet.height * 2.4)), Image.NEAREST).save("%s/skies.png" % out)


main()
