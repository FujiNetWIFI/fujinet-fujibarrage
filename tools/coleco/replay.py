#!/usr/bin/env python3
"""replay.py TAPLOG OUTDIR SKY PAL -- a live game's first shot as a harness fixture: the terrain from
the G frames (the whole field, as column entries) and the script from the S frames (the segments), in
the layout tools/coleco/harness.sh's scenario loads (fix.bin: sky, pal, nseg, tx16 x10, ty x10, ta x10,
then 256 column entries; segK.bin). Then run the harness on it (replay.sh) and compare its field with the
client's (compare.py)."""
import os, sys

log, out, sky, pal = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
os.makedirs(out, exist_ok=True)
H = 168
cols = {}
segs = {}                       # (sid, seg) -> bytearray, by offset
for line in open(log):
    p = line.split()
    if len(p) != 3 or p[0] == ">":
        continue
    typ = p[1]
    b = bytes.fromhex(p[2])
    if typ == "G":
        base, new, flags = b[0], b[1], b[2]
        if base != 0xFF:
            continue            # a diff: the first whole field is the shot's start
        x = b[3] | b[4] << 8
        i = 5
        while i < len(b):
            e = b[i]
            n = 1 if e <= 0xF0 else 1 + 2 * (e & 15)
            if x < 256 and x not in cols:
                cols[x] = b[i:i + n]
            i += n
            x += 1
    elif typ == "S":
        sid, seg, flags = b[0], b[1], b[2]
        off = b[3] | b[4] << 8
        data = segs.setdefault((sid, seg), bytearray())
        if off == len(data):
            data += b[5:]
shots = sorted(segs)
first = [k for k in shots if k[0] == shots[0][0]]
print("terrain columns %d, segments %s sizes %s" % (len(cols), first, [len(segs[k]) for k in first]))
fix = bytearray(2048)
fix[0], fix[1], fix[2] = sky, pal, len(first)
pos = 43
for x in range(256):
    e = cols.get(x, bytes([0xF0]))
    fix[pos:pos + len(e)] = e
    pos += len(e)
open(os.path.join(out, "fix.bin"), "wb").write(fix)
for k, key in enumerate(first):
    open(os.path.join(out, "seg%d.bin" % k), "wb").write(bytes(segs[key]))
