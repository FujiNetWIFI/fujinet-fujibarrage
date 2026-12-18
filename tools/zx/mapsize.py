#!/usr/bin/env python3
"""mapsize.py MAP [N] -- a z88dk map's resident bytes by module and kind
(code, rodata, data, bss), biggest first: what the program is made of."""
import collections
import re
import sys

rows = []
for line in open(sys.argv[1]):
    m = re.match(r'(\S+)\s+=\s+\$([0-9A-F]+) ; addr, \w+, \S*, (\S*), (\S*),', line)
    if m:
        rows.append((int(m.group(2), 16), m.group(3), m.group(4)))
rows.sort()
size = collections.Counter()
for i, (a, mod, sec) in enumerate(rows[:-1]):
    if a < 0x4000 or sec.startswith("FAR"):
        continue                # (FAR pages: their own)
    nxt = rows[i + 1][0]
    if nxt - a < 0x2000:
        kind = "bss" if "bss" in sec else "code" if "code" in sec else sec
        size[(mod, kind)] += nxt - a
for (mod, kind), n in size.most_common(int(sys.argv[2]) if len(sys.argv) > 2 else 40):
    print("%6d  %-30s %s" % (n, mod, kind))
