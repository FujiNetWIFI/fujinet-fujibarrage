#!/usr/bin/env python3
"""pcsym.py LSTDIR [LOG] -- name the "b=N pc=XXXX" in a harness log (stdin or
LOG) by the nearest label at or before it in that bank's listing (build.sh's
bank order; $1800 up: the fixed tail)."""
import re
import sys

BANKS = ["boot", "field", "terrain", "net", "netdec", "screens", "play", "jobs", "player",
         "ui", "shop", "settings", "sound", None, "test"]
LAB = re.compile(r"^\s*(?:\(\d+\))?\s*\d+/\s*([0-9A-F]+) :[^;]*?\s([A-Za-z_][A-Za-z0-9_]*):")


def labels(path):
    out = []
    try:
        for line in open(path, errors="replace"):
            m = LAB.match(line)
            if m:
                out.append((int(m.group(1), 16), m.group(2)))
    except OSError:
        pass
    return sorted(out)


def main():
    d = sys.argv[1]
    tabs = {i: labels("%s/%s.lst" % (d, b)) for i, b in enumerate(BANKS) if b}
    tail = labels(d + "/mtail.lst")
    src = open(sys.argv[2]) if len(sys.argv) > 2 else sys.stdin

    def name(m):
        b, pc = int(m.group(1)), int(m.group(2), 16)
        t = tail if pc >= 0x1800 else tabs.get(b, [])
        best = None
        for a, n in t:
            if a <= pc:
                best = (a, n)
        s = "%s+%d" % (best[1], pc - best[0]) if best else "?"
        return "%s pc=%04X(%s)" % (m.group(0).split(" pc=")[0], pc, s)
    for line in src:
        sys.stdout.write(re.sub(r"b=(\d+) pc=([0-9A-F]{4})", name, line))


main()
