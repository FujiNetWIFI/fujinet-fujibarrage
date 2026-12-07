#!/usr/bin/env python3
"""fieldcheck.py TAPLOG DUMPS... -- the 2600 client's field (dumps of its
planes with its terrain version: tools/a26sim/pfdump.lua's PFDUMP files)
against the TERRAIN the server sent (tools/rigs/tapproxy.py's log, rebuilt
by tools/arc/fieldcheck.py's versions(): G frames plus the shots' settles).
Exit 1 on a difference."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "arc"))
import pfmodel as M  # noqa: E402
import fieldcheck as F  # noqa: E402

F.FW, F.FH = M.FW, M.FH


def px_of(cols):
    px = bytearray(M.FW * M.FH)
    for x, col in enumerate(cols):
        for top, end in col:
            for y in range(top, min(end, M.FH)):
                px[y * M.FW + x] = 1
    return px


def main():
    vers = dict(F.versions(sys.argv[1]))
    rc = 0
    for d in sys.argv[2:]:
        b = open(d, "rb").read()
        tv, pl = b[0], b[1:]
        if tv not in vers:
            print("%s: tv %02X: not in the log" % (d, tv))
            rc = 1
            continue
        want = px_of(vers[tv])
        got = M.planes_field(pl)
        marks = set()   # a tank's mark (no sprite: a dirt bump) is not the field's
        for k in range(10):
            tx, ty = pl[3 * 128 + 114 + k], pl[4 * 128 + 114 + k]
            if tx & 0x40:
                marks |= {(ty - 2) * M.FW + (tx & 0x3F), (ty - 1) * M.FW + (tx & 0x3F)}
        bad = [(i % M.FW, i // M.FW) for i in range(len(want)) if got[i] != want[i] and i not in marks]
        print("%s: tv %02X: %d of %d pixels differ%s" % (d, tv, len(bad), len(want),
                                                         (" e.g. %s" % bad[:6]) if bad else ""))
        rc |= 1 if bad else 0
    sys.exit(rc)


if __name__ == "__main__":
    main()
