#!/usr/bin/env python3
"""hudcheck.py DUMPDIR MAP -- the HUD (rows 21-23) on the screen against its
cache (field.asm hud_ch/hud_at): each dump's cells (zxprobe's NNN.mem), the
bitmap the game's font's glyph for the cached character (its label bit 7
off), the attribute the cached one. A text screen's dump (the engine off) is
skipped. Prints each dump's cells that differ; exit 1 if any did."""
import glob
import os
import re
import sys

def symbols(path):
    syms = {}
    for line in open(path):
        m = re.match(r'(\S+)\s+=\s+\$([0-9A-F]+) ;', line)
        if m:
            syms[m.group(1)] = int(m.group(2), 16)
    return syms

def main():
    d, mp = sys.argv[1], sys.argv[2]
    S = symbols(mp)
    here = os.path.dirname(os.path.abspath(__file__))
    font = open(os.path.join(here, "../../gfx/coco/namco.bin"), "rb").read()
    bad_all = 0
    for path in sorted(glob.glob(os.path.join(d, "*.mem"))):
        mem = open(path, "rb").read()
        if not mem[S["_zx_engine"]] or not mem[S["_fld_live"]]:
            continue
        bad = []
        for r in range(3):
            row = 21 + r
            for c in range(32):
                ch = mem[S["hud_ch"] + r * 32 + c] & 0x7F
                at = mem[S["hud_at"] + r * 32 + c]
                cell = bytes(mem[0x4000 | ((row & 0x18) << 8) | (l << 8) | ((row & 7) << 5) | c] for l in range(8))
                glyph = font[(ch - 32) * 8:(ch - 32) * 8 + 8] if 32 <= ch < 128 else None
                if cell != glyph or mem[0x5800 + row * 32 + c] != at:
                    bad.append((r, c, chr(ch), at, mem[0x5800 + row * 32 + c]))
        print("%s: %d cells differ%s" % (os.path.basename(path), len(bad), " " + str(bad[:4]) if bad else ""))
        bad_all += len(bad)
    sys.exit(1 if bad_all else 0)

main()
