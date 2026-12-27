#!/usr/bin/env python3
"""ledger.py RAM.INC LISTING -- the Odyssey 2's memory, every byte: external
RAM's variables (ram.inc's BYTES) must not share a place, and what is left of
each page of the cartridge's fixed half is said."""
import re
import subprocess
import sys

have, bad, used = {}, 0, 0
for line in open(sys.argv[1]):
    got = re.match(r"(\w+)\s+equ\s+([0-9A-F]+)h\s*; BYTES (\d+)", line)
    if got:
        for at in range(int(got.group(2), 16), int(got.group(2), 16) + int(got.group(3))):
            if at in have or at > 0x7F:
                print("ledger: %s at %02X is %s's or no RAM" % (got.group(1), at, have.get(at)), file=sys.stderr)
                bad = 1
            have[at] = got.group(1)
print("external RAM: %d of 128 bytes used" % len(have))
ends = {}
for line in open(sys.argv[2], errors="ignore"):
    got = re.match(r"^(?:\(\d+\))?\s*\d+/\s*([0-9A-F]{3,4}) : ((?:[0-9A-F]{2} )+)", line)
    if got and 0x400 <= int(got.group(1), 16) < 0x800:
        at = int(got.group(1), 16)
        ends[at >> 8] = max(ends.get(at >> 8, 0), (at & 255) + len(got.group(2).split()))
syms = {m[0]: int(m[1], 16) for m in re.findall(r"\b([A-Z][A-Z_0-9]*)\s*:\s+([0-9A-F]+) [A-Z-] ", open(sys.argv[2], errors="ignore").read())}
for page in (4, 6, 7):     # (long dups are listed short)
    ends[page] = max(ends[page], syms["P%d_END" % page] - 256 * page)
print("fixed half: " + ", ".join("$%X00 %d free" % (page, 256 - end) for page, end in sorted(ends.items())))
sys.exit(bad)
