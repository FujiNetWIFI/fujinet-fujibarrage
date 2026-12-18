#!/usr/bin/env python3
"""prof.py TRACE MAP [N] -- time per function from a MAME trace (prof.lua): each
traced instruction's PC, charged to the map's nearest symbol below it (code
symbols only), counted by instructions (a rough stand-in for T-states). The
FAR pages (1000h-1FFFh) are named by the map too, but two pages share the
addresses: their names are joined."""
import collections
import re
import sys

trace, mapf = sys.argv[1], sys.argv[2]
top = int(sys.argv[3]) if len(sys.argv) > 3 else 40
syms = collections.defaultdict(list)
for line in open(mapf):
    m = re.match(r'(\S+)\s*=\s*\$([0-9A-F]+)\s*;\s*addr,\s*\w+,\s*[^,]*,\s*[^,]+,\s*(\w+)', line)
    if m and (m.group(3).startswith("code") or m.group(3) in ("FARA", "FARB", "FARC", "NIRVANAP")):
        syms[int(m.group(2), 16)].append(m.group(1))
addrs = sorted(syms)
import bisect
count = collections.Counter()
n = 0
for line in open(trace):
    m = re.match(r'\s*([0-9A-F]{4}):', line)
    if not m:
        continue
    pc = int(m.group(1), 16)
    i = bisect.bisect_right(addrs, pc) - 1
    name = "/".join(syms[addrs[i]][:2]) if i >= 0 else "?"
    count[name] += 1
    n += 1
ENGINE = ("race_raster", "_race_raster/race_raster", "_NIRVANAP_TILE_IMAGES", "_NIRVANAP_WIDE_IMAGES",
          "delay_sprite", "wait_raster", "asm_NIRVANAP_drawT", "asm_NIRVANAP_drawW", "loop_wide",
          "wide_1st", "wide_2nd", "wide_3rd", "main_engine", "exit_raster", "exit_wide", "exit_draw",
          "skip_wide", "delay_wide/delay_128k", "delay_128k/delay_wide", "asm_NIRVANAP_drawTW",
          "_NIRVANAP_ISR_HOOK", "_NIRVANAP_ISR_STOP", "loop_8_0")
eng = sum(c for k, c in count.items() if k in ENGINE or k.startswith("loop_"))
print("%d instructions; the engine's interrupt %.1f%%" % (n, 100.0 * eng / n))
game = n - eng
print("the game's %d (%% of the game's time):" % game)
for name, c in count.most_common():
    if name in ENGINE or name.startswith("loop_"):
        continue
    print("%6.2f%%  %8d  %s" % (100.0 * c / game, c, name))
    top -= 1
    if not top:
        break
