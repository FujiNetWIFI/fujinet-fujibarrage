#!/usr/bin/env python3
"""blockcheck.py DUMPDIR MAP [N ...] -- the field on the screen against its store:
each dump the rig took (shots.lua, ZX_DUMP_EVERY: NNN.mem, the CPU's 64K;
NNN.store, the store's three card RAM pages), every cell not waiting to be
drawn, its blocks' bitmap and attribute against what render.asm's rules make of
the store's D and F, the tanks' list (ovl), the band table (st_band: bandcheck.py
holds it to tools/zx/mklook_zx.py) and the fire's colour.

Skipped: a cell still dirty, the balloon's (CF_COVER), the one being drawn.
Prints each dump's count of blocks that differ (and the first few); exit 1 if
any did."""
import glob
import os
import re
import sys

POP = [bin(i).count("1") for i in range(256)]


def symbols(path):
    syms = {}
    for line in open(path):
        m = re.match(r'(\S+)\s+=\s+\$([0-9A-F]+) ;', line)
        if m:
            syms[m.group(1)] = int(m.group(2), 16)
    return syms


def code_of(attr):
    return (attr >> 3) & 7 | (8 if attr & 0x40 else 0)


def mkattr(ink, paper):
    b = (paper if paper & 7 else ink) & 8
    return (0x40 if b else 0) | (paper & 7) << 3 | (ink & 7)


def check(mem, store, S, limit=8):
    def b(sym, i=0):
        return mem[S[sym] + i]
    if not b("_fld_live"):
        return None
    seat_hue = [b("_seat_hue", i) for i in range(10)]
    stars = b("_st_stars")
    fire_ph = b("_fire_ph")
    nov = b("ovl_n")
    ovl = [mem[S["ovl"] + 12 * i: S["ovl"] + 12 * i + 12] for i in range(nov)]
    attribs, deltas = S["attribs"], S["deltas"]
    rc_r, rc_c = b("rc_r"), b("rc_c")
    bad = []
    for r in range(21):
        page = store[(r >> 3) * 4096:(r >> 3) * 4096 + 4096]
        dpage = 2 * (r & 7) * 256
        for c in range(32):
            flag = mem[S["_fld_dirty"] + r * 32 + c]
            if flag & 1 or flag & 2 or (r, c) == (rc_r, rc_c):
                continue
            blocks = [(0, 8)] if r == 0 else [(2 * k, 2) for k in range(4)]
            for (l0, n) in blocks:
                p = 4 * r + l0 // 2 if r else 0
                asky, adirt, amix = (b("_st_band", 3 * p + i) for i in range(3))
                D = [page[dpage + c * 8 + l0 + i] for i in range(n)]
                F = [page[dpage + 256 + c * 8 + l0 + i] for i in range(n)]
                T, seat = [], None
                for i in range(n):
                    y = 8 * r + l0 + i
                    bits = 0
                    for rec in ovl:
                        x = rec[0] | rec[1] << 8
                        j = y - rec[2] + 8
                        if not 0 <= j < 8:
                            continue
                        dx = x - (8 * c + 3)
                        if dx >= 65536 - 8:
                            dx -= 65536
                        if not -7 <= dx <= 7:
                            continue
                        row = rec[4 + j]
                        bb = (row >> dx if dx >= 0 else row << -dx) & 255
                        if bb and seat is None:
                            seat = rec[3]
                        bits |= bb
                    T.append(bits)
                fire = mem[S["zl_fire"] + ((r + fire_ph) & 7)]
                if any(T):
                    pat = T
                    nt = [~t & 255 for t in T]
                    ns = sum(POP[~(D[i] | F[i]) & nt[i] & 255] for i in range(n))
                    nd = sum(POP[D[i] & nt[i]] for i in range(n))
                    nf = sum(POP[F[i] & nt[i]] for i in range(n))
                    if nf > ns and nf > nd:
                        paper = fire
                    else:
                        paper = code_of(adirt) if nd > ns else code_of(asky)
                    ink = seat_hue[seat]
                    if ink == paper & 7:
                        ink = 7 if paper & 7 != 7 else 0
                    ink |= 8 if not paper & 7 else paper & 8
                    attr = mkattr(ink, paper)
                elif any(F):
                    pat = F
                    ns = sum(POP[~(D[i] | F[i]) & 255] for i in range(n))
                    nd = sum(POP[D[i]] for i in range(n))
                    ph = (code_of(adirt) if nd > ns else code_of(asky)) & 7
                    if ph == fire & 7:
                        ph = 0
                    attr = mkattr(fire, ph | (fire & 8))
                elif not any(D):
                    if stars:
                        pat = [mem[S["zl_starb"] + ((37 * (8 * r + l0 + i) + 11 + c) & 255)]
                               for i in range(n)]
                    else:
                        pat = [0] * n
                    attr = asky
                elif all(d == 255 for d in D):
                    pat, attr = [0] * n, adirt
                else:
                    pat, attr = D, amix
                # the screen
                got = []
                for i in range(n):
                    y = 8 * r + l0 + i
                    addr = 0x4000 | (y & 0xC0) << 5 | (y & 7) << 8 | (y & 0x38) << 2 | c
                    got.append(mem[addr])
                if r == 0:
                    gattr = mem[0x5800 + c]
                else:
                    lin = 8 + 8 * r + l0
                    base = mem[attribs + lin] | mem[attribs + lin + 1] << 8
                    gattr = mem[(base + mem[deltas + c]) & 0xFFFF]
                if got != list(pat) or gattr != attr:
                    bad.append((r, c, l0, [hex(v) for v in pat], hex(attr),
                                [hex(v) for v in got], hex(gattr)))
    return bad


def main():
    ddir, mapf = sys.argv[1], sys.argv[2]
    S = symbols(mapf)
    names = sys.argv[3:] or sorted(os.path.basename(f)[:-4] for f in glob.glob(os.path.join(ddir, "*.mem")))
    total = 0
    for nm in names:
        mem = open(os.path.join(ddir, nm + ".mem"), "rb").read()
        store = open(os.path.join(ddir, nm + ".store"), "rb").read()
        bad = check(mem, store, S)
        if bad is None:
            print("%s: no field" % nm)
            continue
        print("%s: %d blocks differ" % (nm, len(bad)))
        for x in bad[:6]:
            print("   row %d col %d line %d: want %s %s, got %s %s" % x)
        total += len(bad)
    sys.exit(1 if total else 0)


if __name__ == "__main__":
    main()
