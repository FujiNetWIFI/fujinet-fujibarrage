#!/usr/bin/env python3
"""nopages.py -- BARRAGE or MENU as the disk has it: the memory from $0803 (the
link's AppleSingle file, src/apple2/barrage.cfg) less HGR page 1's
8K of zeros, which loader.s knows aren't there.

    tools/a2loader/nopages.py IN.a2s OUT
"""
import sys

HEADER, LOW, PAGES, HIGH = 0x3A, 0x0803, 0x2000, 0x4000
data = open(sys.argv[1], "rb").read()
if data[:4] != b"\0\5\x16\0":
    raise SystemExit("nopages: %s is not AppleSingle" % sys.argv[1])
data = data[HEADER:]
if any(data[PAGES - LOW:HIGH - LOW]):
    raise SystemExit("nopages: there is something in HGR page 1")
open(sys.argv[2], "wb").write(data[:PAGES - LOW] + data[HIGH - LOW:])
