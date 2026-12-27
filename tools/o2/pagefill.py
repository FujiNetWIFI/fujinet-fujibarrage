#!/usr/bin/env python3
"""pagefill.py LISTING... -- how much of each 256 bytes a listing fills.

What says "page $B has run out" by how much, and where there is room.
"""
import re
import sys

LINE = re.compile(r"^(?:\(\d+\))?\s*\d+/\s*([0-9A-F]{3,4}) : ((?:[0-9A-F]{2} )+)")

for path in sys.argv[1:]:
    ends = {}
    page = 0
    for line in open(path, errors="ignore"):
        org = re.search(r"\borg\s+0?([0-9A-F]+)h", line, re.I)
        if org:
            page = int(org.group(1), 16) >> 8
            continue
        got = LINE.match(line)
        if got and page:
            end = int(got.group(1), 16) + len(got.group(2).split())
            ends[page] = max(ends.get(page, 0), end)
    print(path.split("/")[-1], " ".join("%X:%d" % (num, 256 - (end - num * 256)) for num, end in sorted(ends.items())))
