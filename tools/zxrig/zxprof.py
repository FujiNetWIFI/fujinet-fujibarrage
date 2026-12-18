#!/usr/bin/env python3
"""zxprof.py TRACE MAP [N] -- where a traced stretch's time went (refcheck.py
-trace: each line tagged with slot 1's page): instructions charged to the map's
nearest code symbol below the PC, the FAR pages told apart by the tag (D0 FARA
.. D5 FARF), and summed by module. Instructions, not T-states: rough."""
import bisect
import collections
import re
import sys

PAGES = {0xD0: "FARA", 0xD1: "FARB", 0xD2: "FARC", 0xD3: "FARP", 0xD4: "FARD", 0xD5: "FARF"}
trace, mapf = sys.argv[1], sys.argv[2]
top = int(sys.argv[3]) if len(sys.argv) > 3 else 30
syms = collections.defaultdict(dict)        # section group -> {addr: (name, module)}
for line in open(mapf):
    m = re.match(r'(\S+)\s*=\s*\$([0-9A-F]+)\s*;\s*addr,\s*\w+,\s*[^,]*,\s*([^,]+),\s*(\w+)', line)
    if not m:
        continue
    sec = m.group(4)
    grp = sec if sec.startswith("FAR") else "main"
    if sec.startswith("code") or sec.startswith("FAR") or sec == "NIRVANAP":
        syms[grp][int(m.group(2), 16)] = (m.group(1), m.group(3))
keys = {g: sorted(d) for g, d in syms.items()}
fn, mod = collections.Counter(), collections.Counter()
n = 0
for line in open(trace):
    m = re.match(r'([0-9A-F]{2}) ([0-9A-F]{4}):', line)
    if not m:
        continue
    page, pc = int(m.group(1), 16), int(m.group(2), 16)
    g = PAGES.get(page, "main") if 0x1000 <= pc < 0x2000 else "main"
    ks = keys.get(g, [])
    i = bisect.bisect_right(ks, pc) - 1
    name, module = syms[g][ks[i]] if i >= 0 else ("?", "?")
    if pc >= 0xDC03:
        module = "nirvana"
    fn[name] += 1
    mod[module] += 1
    n += 1
print("%d instructions" % n)
for k, v in mod.most_common(15):
    print("%6.1f%%  %s" % (100.0 * v / n, k))
print()
for k, v in fn.most_common(top):
    print("%6.1f%%  %s" % (100.0 * v / n, k))
