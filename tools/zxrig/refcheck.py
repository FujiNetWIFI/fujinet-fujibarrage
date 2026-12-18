#!/usr/bin/env python3
"""refcheck.py -- the Spectrum's player against the server's reference view
(tools/adamsim/refcheck.py on the MAME rig: one TEST=1 build serves every run).

usage: [ZX_MODEL=spec128] tools/zxrig/refcheck.py [-gate] [-flat] [-trace] [-seed N] [-shield I]
           [-aim ANGLE POWER] [-j N] OUTDIR [WEAPON...]

For each weapon (proto I_* number): refview makes a shot with it at the
Spectrum's shape (256x168, 50 Hz: tools/adamsim/fixture.py's blob), the rig
(tools/zxrig/run.sh with refcheck.lua) boots the TEST=1 tape
(make zxspectrum TEST=1: r2r/zxspectrum-test), loads the fixture, plays scene
1 serving the shot's segments, and dumps the store; it is compared with
refview's field after the shot, pixel for pixel: dirt and fire. The lag: the
frames the shot took to play less the script's own. OUTDIR/<run>/W/{zx,ref,diff}.png.
-gate: every weapon (0-32), hilly, flat and with shields (I_SHIELD on the
even seats): 99 runs. Exits non-zero if any pixel differs.
"""
import os
import queue
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
TOP = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(TOP, "tools", "adamsim"))
import fixture  # noqa: E402

fixture.SHAPE = ["-w", "256", "-h", "168", "-par", "67", "-tankw", "7", "-tankh", "5",
                 "-buf", "1536", "-hz", "50"]
W, H = 256, 168
I_SHIELD = 42
TAP = os.path.join(TOP, "r2r", "zxspectrum-test", "barrage.tap")
MAP = os.path.join(TOP, "r2r", "zxspectrum-test", "barrage.map")
STEPS = os.path.join(HERE, "scenarios", "refcheck.steps")
TRACE = False
MODEL = os.environ.get("ZX_MODEL")     # (MAME's driver: spectrum, the 48K, by default)


def symbols():
    syms = {}
    for line in open(MAP):
        m = re.match(r'(\S+)\s+=\s+\$([0-9A-F]+) ;', line)
        if m:
            syms[m.group(1)] = m.group(2)
    return ",".join(syms[n] for n in ("_test_hook", "_fix_ram", "_script", "_seg_len", "_test_t1",
                                      "_zx_slot2", "_zx_slot1"))


def field(store):
    """the store's pixels: 1 sky, 2 dirt, 3 fire"""
    out = []
    for y in range(H):
        r = y >> 3
        base = (r >> 3) * 4096 + 2 * (r & 7) * 256 + (y & 7)
        row = []
        for x in range(W):
            b = 0x80 >> (x & 7)
            d = store[base + (x & 0xF8)] & b
            f = store[base + 256 + (x & 0xF8)] & b
            row.append(3 if f else 2 if d else 1)
        out.append(row)
    return out


def picture(path, px):
    from PIL import Image
    pal = {1: (90, 160, 230), 2: (150, 100, 40), 3: (255, 220, 60), 4: (255, 0, 255)}
    im = Image.new("RGB", (W, H))
    im.putdata([pal[v] for row in px for v in row])
    im.save(path)


def one(i, d, w, seed, extra, syms):
    os.makedirs(d, exist_ok=True)
    frames = fixture.make(d, ["-seed", seed, "-weapon", str(w)] + extra)
    env = dict(os.environ, ZX_TAG="rc%d" % i, BOIP=str(2100 + 2 * i), WEB=str(8200 + 2 * i),
               ZX_AUTOBOOT=os.path.join(HERE, "refcheck.lua"), ZX_RC_DIR=d, ZX_RC_SYMS=syms)
    if TRACE:                               # (-trace: the shot traced, for zxprof.py)
        env.update(ZX_RC_TRACE=os.path.join(d, "trace.log"), MAME_EXTRA="-debug -debugger none")
    store = os.path.join(d, "zx.store")
    if os.path.exists(store):
        os.remove(store)
    cmd = [os.path.join(HERE, "run.sh"), STEPS, TAP] + (["--model", MODEL] if MODEL else [])
    r = subprocess.run(cmd, env=env, capture_output=True, text=True)
    log = os.path.join(TOP, "build", "zxrig", "refcheck%s-rc%d" % ("-" + MODEL if MODEL else "", i), "mame.log")
    played = None
    if os.path.exists(log):
        for line in open(log, errors="replace"):
            if line.startswith("RC t1 "):
                played = int(line.split()[2])
    if not os.path.exists(store):
        return False, None, "weapon %2d: no store (see %s)" % (w, log)
    f = field(open(store, "rb").read())
    ref = open(os.path.join(d, "ref", "shot1.px"), "rb").read()
    nd = nf = 0
    theirs, diff = [], []
    for y in range(H):
        tr, dr = [], []
        for x in range(W):
            v = f[y][x]
            rd = {0: 1, 1: 2, 2: 3}.get(ref[y * W + x], 1)     # refview: 0 sky, 1 dirt, 2 fire
            tr.append(rd)
            if (v == 2) != (rd == 2):
                nd += 1
            elif (v == 3) != (rd == 3):
                nf += 1
            dr.append(4 if v != rd else v)
        theirs.append(tr)
        diff.append(dr)
    picture(os.path.join(d, "zx.png"), f)
    picture(os.path.join(d, "ref.png"), theirs)
    picture(os.path.join(d, "diff.png"), diff)
    lag = None if played is None else played * 50 // 60 - frames
    return nd == 0 and nf == 0, lag, "weapon %2d: %4d dirt, %4d fire pixels differ, %s frames behind (%d)" % (
        w, nd, nf, "?" if lag is None else "%4d" % lag, frames)


def main():
    args = sys.argv[1:]
    global TRACE
    gate = "-gate" in args
    flat = "-flat" in args
    TRACE = "-trace" in args
    args = [a for a in args if a not in ("-gate", "-flat", "-trace")]
    seed, extra, jobs = "5", [], 6
    while args and args[0] in ("-seed", "-aim", "-shield", "-j"):
        if args[0] == "-seed":
            seed, args = args[1], args[2:]
        elif args[0] == "-aim":
            extra, args = extra + ["-angle", args[1], "-power", args[2]], args[3:]
        elif args[0] == "-shield":
            extra, args = extra + ["-shield", args[1]], args[2:]
        else:
            jobs, args = int(args[1]), args[2:]
    if not args:
        sys.exit(__doc__)
    out = os.path.abspath(args[0])
    weapons = [int(a) for a in args[1:]] or list(range(33))
    runs = [("hilly", []), ("flat", ["-flat"]), ("shield", ["-shield", str(I_SHIELD)])] if gate else \
        [("flat" if flat else "run", ["-flat"] if flat else [])]
    fixture.refview()
    syms = symbols()
    jobsl = [(name, more, w) for name, more in runs for w in weapons]
    slots = queue.Queue()                   # (each run its own ports and output)
    for k in range(1, jobs + 1):
        slots.put(k)

    def run(j):
        k = slots.get()
        try:
            return j, one(k, os.path.join(out, j[0], str(j[2])), j[2], seed, extra + j[1], syms)
        finally:
            slots.put(k)
    with ThreadPoolExecutor(jobs) as ex:
        res = list(ex.map(run, jobsl))
    bad, lags = 0, []
    cur = None
    for (name, _, w), (ok, lag, msg) in res:
        if name != cur:
            print("--", name)
            cur = name
        print(msg + ("" if ok else "  <--"))
        bad += not ok
        if lag is not None:
            lags.append((lag, name, w))
    if lags:
        worst = max(lags)
        print("lag: worst %d frames (%s, weapon %d), mean %.1f" % (worst[0], worst[1], worst[2],
                                                                 sum(l for l, _, _ in lags) / len(lags)))
    print("%d of %d runs differ" % (bad, len(res)))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
