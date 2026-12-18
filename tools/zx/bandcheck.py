#!/usr/bin/env python3
"""bandcheck.py MAME_LOG MAP -- the Z80's band table (st_band, peeked with the
round's STATE: the live scenario's `peek @_st_band@ 252` and `peek @_st@ 24`)
against tools/zx/mklook_zx.py's model for that sky and dirt palette."""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mklook_zx as L  # noqa: E402

OFF_SKY, OFF_PALETTE = 11, 19


def attr(ink, paper):
    b = (paper if paper & 7 else ink) & 8
    return (0x40 if b else 0) | (paper & 7) << 3 | (ink & 7)


def model(sky, pal):
    out = []
    for p, (s, d, m) in enumerate(L.bands(sky, pal)):
        ink = (L.C("W") if p % 3 else L.C("w")) if not s & 7 else 7
        out += [attr(ink, s), attr(d, d), attr(m if s & 7 else d, s)]
    return out


def main():
    log, mapf = sys.argv[1], sys.argv[2]
    syms = {}
    for line in open(mapf):
        m = re.match(r'(\S+)\s+=\s+\$([0-9A-F]+) ;', line)
        if m:
            syms[int(m.group(2), 16)] = m.group(1)
    peeks = {}
    for line in open(log):
        m = re.match(r'PEEK ([0-9A-F]+): (.*)', line)
        if m:
            peeks.setdefault(syms.get(int(m.group(1), 16)), []).append(
                [int(v, 16) for v in m.group(2).split()])
    bad = 0
    for band, st in zip(peeks["_st_band"], peeks["_st"]):
        sky, pal = st[OFF_SKY], st[OFF_PALETTE]
        want = model(sky, pal)
        diff = [i for i in range(len(want)) if want[i] != band[i]]
        print("sky %d (%s), dirt %d (%s): %d of %d bytes differ%s" % (
            sky, L.SKIES[sky][0], pal, L.DIRTS[pal][0], len(diff), len(want),
            (": first at band %d" % (diff[0] // 3)) if diff else ""))
        bad += len(diff)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
