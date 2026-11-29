#!/usr/bin/env python3
"""vcodec.py -- the ColecoVision field's run codec, as a reference model.

The VRAM picture is the field's model: a "run" is 8 pixels of one cell line
(a pattern byte + a colour byte, fg<<4|bg, bit 1 = fg). Each pixel is SKY, DIRT
or FX (fire). A line y has s (sky colour), d (dirt colour, never s) and, on a
star line, t (the stars' ink). The encoding is canonical and decodable from the
bytes alone plus the line's (s, d, t):

  dirt bits      fg == d,  bg == s          bit 1 = DIRT, bit 0 = SKY (all 0 = sky)
  star bits      fg == t,  bg == s          every pixel SKY (the stars are sky)
  fire + other   fg in A,  bg == s or d     bit 1 = FX, bit 0 = SKY (bg s) / DIRT (bg d)
  fire, 3-state  fg in B,  bg == s or d     bit 1 = FX, bit 0 = the majority value (bg);
                                            the other value's pixels: CELL3's D byte

Fire's colours never equal s, d or t (so no ambiguity with the others), A and B
are disjoint, and a line's fire colour is the first of its set not in {s,d,t}.

    python3 tools/coleco/vcodec.py        # exhaustive self-test
"""
import itertools, sys

SKY, DIRT, FX = 1, 2, 3
A = (15, 11, 10)            # white, light yellow, dark yellow: "hot" fire, cycles
B = (6, 13, 9, 8)           # dark red, magenta, light red, medium red: 3-state runs
SKIES = ([5], [4, 5, 7], [1], [1, 4, 14], [4, 13, 8, 9, 10], [1, 6], [1])
DIRTS = (10, 6, 2, 12, 14, 1, 8, 6, 11, 10, 5, 4, 13, 4, 11, 8)
STAR_INKS = (15, 14)


def fire_fg(group, s, d, t, phase=0):
    """The line's fire colour: the first of group (rotated by phase) not s, d or t."""
    ok = [c for c in group if c not in (s, d, t)]
    assert ok, (group, s, d, t)
    return ok[phase % len(ok)]


def dirt_for(s, d):
    """The Adam's rule: a dirt colour never equals the sky's."""
    return d


class Cell3:
    def __init__(self):
        self.e = {}


def encode(y, px, s, d, t, cell3, key, phase=0):
    """px: 8 values (SKY/DIRT/FX), x = 0 leftmost = bit 7. -> (pattern, colour)."""
    fx = [v == FX for v in px]
    nd = sum(v == DIRT for v in px)
    ns = sum(v == SKY for v in px)
    if not any(fx):
        cell3.e.pop(key, None)
        if t is not None and nd == 0:
            return None  # a star pattern is the caller's (stars are decided by hash): see test
        pat = 0
        for i, v in enumerate(px):
            pat |= (v == DIRT) << (7 - i)
        return pat, d << 4 | s
    pat = 0
    for i, v in enumerate(px):
        pat |= fx[i] << (7 - i)
    if nd == 0 or ns == 0:                      # fire + at most one other
        cell3.e.pop(key, None)
        bg = d if ns == 0 and nd > 0 else s
        return pat, fire_fg(A, s, d, t, phase) << 4 | bg
    bg = s if ns >= nd else d                   # 3-state: the majority's colour
    dbyte = 0
    for i, v in enumerate(px):
        dbyte |= (v == DIRT) << (7 - i)
    cell3.e[key] = dbyte
    return pat, fire_fg(B, s, d, t) << 4 | bg


def decode(y, pat, col, s, d, t, cell3, key):
    fg, bg = col >> 4, col & 15
    if fg == d and bg == s:
        return [DIRT if pat >> (7 - i) & 1 else SKY for i in range(8)]
    if t is not None and fg == t and bg == s:
        return [SKY] * 8
    if fg in A:
        other = SKY if bg == s else DIRT
        return [FX if pat >> (7 - i) & 1 else other for i in range(8)]
    if fg in B:
        maj = SKY if bg == s else DIRT
        mino = DIRT if maj == SKY else SKY
        db = cell3.e[key]
        out = []
        for i in range(8):
            if pat >> (7 - i) & 1:
                out.append(FX)
            else:
                out.append(DIRT if db >> (7 - i) & 1 else SKY)
        return out
    raise ValueError("undecodable %02X %02X (s=%d d=%d t=%s)" % (pat, col, s, d, t))


def selftest():
    skies = sorted({c for g in SKIES for c in g})
    n = bad = 0
    for s in skies:
        for d in sorted(set(DIRTS)):
            if d == s:
                continue                            # the Adam never makes them equal
            for t in ((None,) + STAR_INKS if s == 1 else (None,)):
                if t is not None and t in (s, d):
                    continue                        # the star ink avoids the dirt (a line picks the other)
                # every fire colour must exist
                for g in (A, B):
                    fire_fg(g, s, d, t)
                c3 = Cell3()
                for mask in range(256):             # which pixels are fire
                    for dm in range(256):           # of the rest, which are dirt
                        px = []
                        for i in range(8):
                            b = 7 - i
                            if mask >> b & 1:
                                px.append(FX)
                            else:
                                px.append(DIRT if dm >> b & 1 else SKY)
                        if t is not None and not any(v != SKY for v in px):
                            continue                # an all-sky star line run is the star case
                        e = encode(0, px, s, d, t, c3, 0)
                        pat, col = e
                        if (col >> 4) == (col & 15):
                            bad += 1
                            print("invisible fg==bg", s, d, t, px)
                            continue
                        got = decode(0, pat, col, s, d, t, c3, 0)
                        n += 1
                        if got != px:
                            bad += 1
                            if bad < 10:
                                print("MISMATCH", s, d, t, px, got)
    print("%d runs checked, %d bad" % (n, bad))
    return bad


if __name__ == "__main__":
    sys.exit(1 if selftest() else 0)
