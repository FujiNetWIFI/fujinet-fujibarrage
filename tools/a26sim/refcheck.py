#!/usr/bin/env python3
"""refcheck.py -- the 2600 plays a weapon's shot as the reference does.

usage: tools/a26sim/refcheck.py [-flat] [-seed N] [-shield I] [-angle A] [-power P] [-gate] OUTDIR [WEAPON...]

For each weapon (proto I_* number; default all 33): refview makes a shot
with it at the 2600's caps (40x80, PAR 218, tank 2x3, a 256-byte buffer,
two tracks, PLAT_ATARI2600) as an asm fixture; tools/a26/mkfix.py puts it
in the TEST image's bank 14 (only that bank is assembled again); MAME plays
it offline (the field loads, each segment goes through the player as in a
room). Then the field's planes against refview's field after the shot
(shot1.px: 1 dirt, else not) must be 0 px; the frames the segments took
against the script's own frames is the lag. Every frame must be 262 lines
with no blit during the picture.
-gate: all 33 on hilly ground, flat ground and with a shield (item 42) each:
99 shots. Exit 1 on any difference.

Builds the TEST image into build/a26-test (TEST=1).
"""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
TOP = os.path.dirname(os.path.dirname(HERE))
CAPS = ["-w", "40", "-h", "80", "-par", "218", "-buf", "256", "-tankw", "2", "-tankh", "3", "-plat", "19"]
W, H = 40, 80
OUT = os.path.join(TOP, "build/a26-test")
AS, P2BIN = os.path.expanduser("~/asl/asl"), os.path.expanduser("~/asl/p2bin")
MAME = os.environ.get("MAME", os.path.expanduser("~/Workspace/mame"))
COLREG = [0] * 4 + [1] * 8 + [2] * 8 + [3] * 4 + [4] * 8 + [5] * 8
COLMSK = ([0x10, 0x20, 0x40, 0x80] + [0x80 >> i for i in range(8)] + [1 << i for i in range(8)]) * 2
LEN = {0x01: 1, 0x10: 18, 0x12: 1, 0x20: 8, 0x21: 7, 0x23: 10, 0x31: 2, 0x32: 3, 0x33: 3, 0x34: 6,
       0x35: 2, 0x36: 5, 0x37: 2, 0x38: 1, 0x39: 2, 0x3A: 5}


def run(cmd, **kw):
    return subprocess.run(cmd, check=True, capture_output=True, text=True, **kw)


def frames(b):
    """the script's own frames (as the reference plays it): WAITs, and a
    frame for every segment's END"""
    i, f = 0, 0
    while i < len(b):
        o = b[i]
        i += 1
        if o == 0:
            f += 1
        elif o == 1:
            f += b[i] or 256
            i += 1
        elif o in LEN:
            i += LEN[o]
        elif o == 0x11:
            i += 7 + b[i + 6]
        elif o == 0x24:
            i += 4 + 3 * b[i + 3]
        elif o == 0x30:
            i += 2 + b[i + 1]
        elif o == 0x25:
            n = b[i + 2]
            i += 4
            for _ in range(n):
                e = b[i]
                i += 1 + (2 * (e & 15) if e > 0xF0 else 0)
        else:
            break
    return f


def one(base, w, seed, extra, tag, outdir):
    d = os.path.join(outdir, "%s-%d" % (tag, w))
    os.makedirs(d, exist_ok=True)
    raw = os.path.join(d, "fixture.raw")
    log = run([os.path.join(outdir, "refview")] + CAPS + ["-shots", "1", "-seed", seed, "-weapon", str(w),
              "-fixture-asm", raw, "-out", d] + extra).stdout.strip().splitlines()[-1]
    src = os.path.join(TOP, "src/atari2600")
    run(["python3", os.path.join(TOP, "tools/a26/mkfix.py"), raw, os.path.join(d, "fixture.inc")])
    # (from the shot's directory: its fixture.inc is found before the build's)
    run(["cp", os.path.join(src, "test.asm"), os.path.join(d, "test.asm")])
    run([AS, "-q", "-L", "-i", src, "-i", OUT, "-D", "TEST=1", "test.asm"], cwd=d)
    run([P2BIN, os.path.join(d, "test.p"), os.path.join(d, "test.bin"), "-r", "$1000-$17FF", "-l", "0"])
    img = bytearray(base)
    img[14 * 2048:15 * 2048] = open(os.path.join(d, "test.bin"), "rb").read()
    rom = os.path.join(d, "fix.bin")
    open(rom, "wb").write(img)
    ref = os.path.join(d, "ref.bin")
    if os.path.exists(ref):
        os.remove(ref)
    env = dict(os.environ, SDL_VIDEODRIVER="dummy", A26_ZP=os.path.join(OUT, "zp.lua"), REF_OUT=ref,
               FUJINET_TCP="127.0.0.1:1")
    r = subprocess.run(["./mame", "a2600", "-cartslot", "fujinet", "-cart", rom, "-video", "none", "-sound", "none",
                        "-nothrottle", "-seconds_to_run", "240", "-autoboot_script",
                        os.path.join(HERE, "refcheck.lua"), "-nvram_directory", os.path.join(d, "nv"),
                        "-cfg_directory", os.path.join(d, "cfg")], capture_output=True, text=True, cwd=MAME, env=env)
    open(os.path.join(d, "mame.txt"), "w").write(r.stdout + r.stderr)
    if not os.path.exists(ref):
        return None, None, log, r.stdout
    pl = open(ref, "rb").read()
    taken = pl[768] | pl[769] << 8
    px = open(os.path.join(d, "shot1.px"), "rb").read()
    marks = set()       # a tank's mark (no sprite: a dirt bump) is not the field's
    for k in range(10):
        tx, ty = pl[3 * 128 + 114 + k], pl[4 * 128 + 114 + k]
        if tx & 0x40:
            marks |= {(tx & 0x3F, ty - 2), (tx & 0x3F, ty - 1)}
    diff = []
    for y in range(H):
        for x in range(W):
            if (x, y) in marks:
                continue
            ours = (pl[COLREG[x] * 128 + y] & COLMSK[x]) != 0
            theirs = px[y * W + x] == 1
            if ours != theirs:
                diff.append((x, y, ours))
    lag = taken - frames(open(os.path.join(d, "shot1.bin"), "rb").read())
    info = [l for l in r.stdout.splitlines() if l.startswith(("FRAMES", "LINES", "BADFRAME"))]
    return diff, lag, log, " ".join(info)


def main():
    a = sys.argv[1:]
    seed, extra, gate = "5", [], False
    while a and a[0].startswith("-"):
        o = a.pop(0)
        if o == "-flat":
            extra.append("-flat")
        elif o == "-gate":
            gate = True
        elif o in ("-seed",):
            seed = a.pop(0)
        elif o in ("-shield", "-angle", "-power"):
            extra += [o, a.pop(0)]
    outdir = os.path.abspath(a.pop(0))
    os.makedirs(outdir, exist_ok=True)
    ws = [int(x) for x in a] or list(range(33))
    run(["go", "build", "-o", os.path.join(outdir, "refview"), "./cmd/refview"], cwd=os.path.join(TOP, "server"))
    env = dict(os.environ, TEST="1", OUT="build/a26-test")
    run(["bash", "tools/a26/build.sh"], cwd=TOP, env=env)
    base = open(os.path.join(OUT, "barrage.bin"), "rb").read()
    modes = [("h", extra)] if not gate else [("h", []), ("f", ["-flat"]), ("s", ["-shield", "42"])]
    bad, n, lags = 0, 0, []
    for tag, ex in modes:
        for w in ws:
            diff, lag, log, info = one(base, w, seed, ex, tag, outdir)
            n += 1
            if diff is None:
                bad += 1
                print("%s %2d: NO RESULT  %s" % (tag, w, log))
                continue
            lags.append((lag, tag, w))
            if diff:
                bad += 1
            print("%s %2d: %3d px  lag %4d  %s  [%s]" % (tag, w, len(diff), lag, log, info))
    lags.sort()
    if lags:
        print("lag: worst %d (%s %d), mean %.1f" % (lags[-1][0], lags[-1][1], lags[-1][2],
                                                    sum(x[0] for x in lags) / len(lags)))
    print("%d of %d shots at 0 px" % (n - bad, n))
    sys.exit(1 if bad else 0)


main()
