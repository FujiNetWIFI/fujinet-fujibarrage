#!/usr/bin/env python3
"""checkram.py MAP -- the client's RAM ledger: the variables (7000h to ramend) against the room under
the stack (STKLOW 73A8h), and the stack's. Fails when the variables run into the stack."""
import re, sys
syms = {}
for line in open(sys.argv[1]):
    m = re.match(r"(\S+)\s*=\s*\$([0-9A-Fa-f]+)", line)
    if m:
        syms[m.group(1)] = int(m.group(2), 16)
BASE, STKLOW, TOP = 0x7000, 0x73A8, 0x7400
end = syms["ramend"]
used = end - BASE
room = STKLOW - BASE
print("checkram: variables %d of %d bytes (%d free), stack %d bytes" % (used, room, room - used, TOP - STKLOW))
if end > STKLOW:
    sys.exit("checkram: the variables run into the stack by %d bytes" % (end - STKLOW))
