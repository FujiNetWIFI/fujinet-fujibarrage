#!/usr/bin/env python3
"""harnesscheck.py OUTDIR WEAPON -- the harness's VRAM picture against refview's shot1.px
(0 sky, 1 dirt, 2 fire): dirt and fire pixels that differ (the Adam's refcheck's measure),
and the lag: the frames the segments took less the script's own."""
import os, re, sys
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
import vcodec
from spikecheck import styles, H, W
from vcodec import SKY, DIRT, FX

out, w = sys.argv[1], sys.argv[2]
vram = open(os.path.join(out, "vram.bin"), "rb").read()
fix = open(os.path.join(out, "fix.bin"), "rb").read()
ref = open(os.path.join(out, "ref", "shot1.px"), "rb").read()
kind, pal = fix[0], fix[1] & 7
st = styles(kind, pal)
c3 = vcodec.Cell3()
for sl in range(128):
    kl, kh, dv = vram[0x3800 + sl * 3:0x3800 + sl * 3 + 3]
    if kh != 0xFF:
        c3.e[kh << 8 | kl] = dv
nd = nf = bad_runs = 0
shown = 0
for y in range(H):
    s, d, t = st[y]
    for cx in range(32):
        key = (y >> 3) << 8 | cx << 3 | (y & 7)
        try:
            run = vcodec.decode(y, vram[key], vram[0x2000 + key], s, d, t, c3, key)
        except Exception as ex:
            bad_runs += 1
            run = [SKY] * 8
            if shown < 4:
                shown += 1
                print("undecodable run y=%d cx=%d: %s" % (y, cx, ex))
        for i in range(8):
            r = {0: SKY, 1: DIRT, 2: FX}[ref[y * W + cx * 8 + i]]
            v = run[i]
            if (v == DIRT) != (r == DIRT):
                nd += 1
            elif (v == FX) != (r == FX):
                nf += 1
log = open(os.path.join(out, "run.log")).read()
m = re.search(r"played: (\d+)", log)
played = int(m.group(1)) if m else -1
frames = int(open(os.path.join(out, "frames.txt")).read())
print("weapon %s: dirt %d fire %d px differ, %d bad runs; played %d frames, script %d: lag %d (%.2f s)" %
      (w, nd, nf, bad_runs, played, frames, played - frames, (played - frames) / 60))
sys.exit(1 if (nd or nf or bad_runs) else 0)
