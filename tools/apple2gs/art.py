"""art.py -- the Apple IIgs's colours and patterns: what the client's tables
(mkgfx.py) and the pictures of the look (look.py) are both made from.

A field pixel is a colour number, 0-15, and the number says what it is:

     0        a tank: black (treads, balloons)
     1-10     a tank: the ten seats (1, seat 0's, is the white of highlights)
    11, 12    sky (12: the stars, or the same sky)
    13, 14    dirt (its two shades, a grain)
    15        fire

Each of the field's 176 lines has one of 15 palettes, which differ in the
last five only; palette 15 is the HUD's. The text screens have 16 palettes
of their own: four looks, a letter's two lines each.
Colours here are $RGB, four bits a gun, as the machine's.
"""
import random

W, FH, H = 320, 176, 200
NPAL = 15
SEATS = [0xFFF, 0xE22, 0x47F, 0xF90, 0x3C3, 0xFE2, 0x2DE, 0xE4E, 0xA74, 0x99A]
TANK, SKY, STAR, DIRT, GRAIN, FIRE = 0, 11, 12, 13, 14, 15


def rgb(*c):                    # 0-255 a gun -> $RGB
    r, g, b = (min(15, max(0, int(v / 17 + 0.5))) for v in c)
    return r << 8 | g << 4 | b


def shade(*c):                  # the same, keeping a dark colour's hue: its strongest gun sets the others
    m = max(c)
    k = min(15, int(m / 17 + 0.5))
    r, g, b = (int(v / m * k + 0.5) if m else 0 for v in c)
    return r << 8 | g << 4 | b


def rgb8(c):
    return (c >> 8 & 15) * 17, (c >> 4 & 15) * 17, (c & 15) * 17


def stops(st, t):
    for (a, ca), (b, cb) in zip(st, st[1:]):
        if t <= b:
            f = (t - a) / (b - a)
            return tuple(ca[k] + (cb[k] - ca[k]) * f for k in range(3))
    return st[-1][1]


# SKY_*: plain, gradient, stars, storm, sunset, cavern, black, random
SKIES = [
    [(0, (70, 140, 230)), (1, (140, 200, 255))],
    [(0, (10, 34, 150)), (.5, (50, 120, 225)), (1, (175, 225, 255))],
    [(0, (0, 0, 20)), (.6, (18, 12, 62)), (1, (60, 34, 104))],
    [(0, (26, 28, 42)), (.5, (68, 72, 92)), (1, (128, 132, 140))],
    [(0, (40, 14, 96)), (.35, (140, 34, 120)), (.65, (235, 80, 70)), (1, (255, 196, 80))],
    [(0, (52, 30, 18)), (1, (17, 10, 10))],
    [(0, (0, 0, 0)), (1, (0, 0, 0))],
    [(0, (10, 34, 150)), (.5, (50, 120, 225)), (1, (175, 225, 255))],
]
DIRTS = [(186, 112, 44), (78, 160, 52), (146, 146, 150), (208, 84, 36),
         (222, 176, 52), (70, 96, 178), (146, 68, 164), (236, 156, 40)]
# fire: a cycle; a palette is its number further on
FIRES = [0xFFC, 0xFF6, 0xFD2, 0xFB0, 0xF80, 0xF50, 0xE20, 0xC10, 0xE20, 0xF50, 0xF80, 0xFB0, 0xFD2, 0xFF6, 0xFFC]


def field_palettes(sky, dirt, phase=0, flash=False):
    out = []
    for p in range(NPAL):
        t = p / (NPAL - 1)
        s = (shade if sky == 5 else rgb)(*stops(SKIES[sky], t))
        star = s
        if sky == 2:
            star = [0xFFF, 0xCDF, 0xFEB][p % 3]
        elif sky == 4 and p < 6:
            star = rgb(*(v + (235 - v) * (6 - p) / 7 for v in rgb8(s)))
        # the dirt: darker down, in beds (a lighter one every few palettes)
        k = 1.12 - .62 * t + (.10 if p % 4 == 1 else 0) - (.06 if p % 4 == 3 else 0)
        d = [v * k for v in DIRTS[dirt]]
        c = [0] + SEATS + [s, star, shade(*d), shade(*(v * .80 for v in d)), FIRES[(p * 2 + phase) % len(FIRES)]]
        if flash:
            c[SKY] = c[STAR] = c[DIRT] = c[GRAIN] = 0xFFF
        out.append(c)
    return out


def field_lines():
    """each field line's palette: neighbours take turns where they meet"""
    turn = [0.0, 0.5, 0.25, 0.75]
    return [min(NPAL - 1, int(y * (NPAL - 1) / (FH - 1) + turn[y & 3])) for y in range(FH)]


HUD = [0] + SEATS + [0x113, 0xACE, 0xFE4, 0xDA0, 0x68A]     # ground, letters' foot, labels (2), dim


def patterns():
    """sky and dirt a line: 512 pixels that repeat, and where each line starts (even)"""
    r = random.Random(3)
    sky = [SKY] * 512
    for x in (37, 171, 298, 433):
        sky[x] = STAR
    dirt = [GRAIN if r.random() < .30 else DIRT for _ in range(512)]
    start = [r.randrange(256) * 2 for _ in range(FH)]
    return sky, dirt, start


# ---- the text screens: a look is four palettes, a glyph's lines 0-1, 2-3 ...
LOOKS = ["TEXT", "TITLE", "HEAD", "HILITE"]
INK, LABEL, DIM, GROUND, SPARE = 11, 12, 13, 14, 15


def text_palettes():
    ink = {"TEXT": ((255, 255, 255), (170, 196, 232)), "TITLE": ((255, 255, 180), (255, 176, 40)),
           "HEAD": ((255, 255, 255), (200, 210, 235)), "HILITE": ((0, 0, 0), (0, 0, 0))}
    gnd = {"TEXT": ((17, 34, 102), (17, 34, 85)), "TITLE": ((190, 34, 34), (110, 14, 14)),
           "HEAD": ((104, 70, 168), (52, 30, 104)), "HILITE": ((255, 232, 90), (240, 168, 20))}
    out = []
    for lk in LOOKS:
        for k in range(4):
            f = lambda a, b: rgb(*(a[i] + (b[i] - a[i]) * k / 3 for i in range(3)))
            lab = 0 if lk == "HILITE" else f((255, 240, 100), (240, 170, 20))
            dim = 0x530 if lk == "HILITE" else f((130, 150, 200), (90, 108, 160))
            out.append([0] + SEATS + [f(*ink[lk]), lab, dim, f(*gnd[lk]), 0])
    return out
