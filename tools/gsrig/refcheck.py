#!/usr/bin/env python3
"""refcheck.py -- the Apple IIgs plays a weapon's shot as the reference does
(tools/a2sim/refcheck.py's, for Super Hi-Res).

    tools/gsrig/refcheck.py [-gate] [-flat] [-seed N] [-shield I] [-jobs N] [-disk PO] [-rom 1|3] OUTDIR [WEAPON...]

For each weapon (proto I_* number) refview makes a shot at this machine's
shape; gsrig (GSplus's core, no FujiNet) boots a disk whose BARRGS is the
TEST=1 build, plays it (test.c's scene 1, stopped after the shot), and the
screen that shows (bank $E1) is put beside refview's field after the shot:
every pixel's exact colour number, the patterns' too (a tank's left out: the
reference has none); then bank 1's copy beside it. Prints the pixels that
differ (0 is the goal) and how many frames the shot ran behind the script.
-gate: every weapon (0-32), hilly, flat and with shields: 99 runs, -jobs
(6) at a time. A fault's pictures go to OUTDIR/<run>/<weapon>/diff.png.

The disk: build/test.po (tools/gsrig/testdisk.sh makes it).
"""
import concurrent.futures
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
TOP = os.path.dirname(os.path.dirname(HERE))
sys.path[:0] = [os.path.join(TOP, "tools", "adamsim"), os.path.join(TOP, "tools", "apple2gs")]
import art  # noqa: E402
import fixture  # noqa: E402

W, H = 320, 176
fixture.SHAPE = ["-w", "320", "-h", "176", "-par", "55", "-tankw", "12", "-tankh", "6", "-buf", "4096", "-plat", "23"]
I_SHIELD = 42
RIG = os.path.join(TOP, "build", "gsrig", "GSplus")
ROMS = os.environ.get("MAMEROMS", os.path.expanduser("~/Workspace/mame/roms"))


def labels(path):
    out = {}
    for row in open(path):
        words = row.split()
        out.setdefault(words[2][1:], int(words[1], 16))
    return out


def rom(ver, out):
    path = os.path.join(out, "rom%d" % ver)

    def part(name):
        return subprocess.run(["unzip", "-p", os.path.join(ROMS, "apple2gs.zip"), name], check=True, capture_output=True).stdout
    if ver == 3:                        # (the second chip's halves are the other way round)
        one, two = part("341-0728"), part("341-0748")
        data = one + two[65536:] + two[:65536]
    else:
        data = part("apple2gsr1/342-0077-b")
    with open(path, "wb") as dest:
        dest.write(data)
    return path


def expected():
    sky, dirt, start = art.patterns()
    size = len(sky)
    return ([[sky[(start[y] + x) % size] for x in range(W)] for y in range(H)],
            [[dirt[(start[y] + x) % size] for x in range(W)] for y in range(H)])


def picture(path, rows):
    from PIL import Image
    pal = [(0, 0, 0)] + [tuple(17 * (c >> k & 15) for k in (8, 4, 0)) for c in art.SEATS] + \
          [(70, 120, 220), (110, 160, 240), (170, 100, 40), (140, 80, 30), (255, 200, 0), (255, 0, 255)]
    im = Image.new("RGB", (W, H))
    im.putdata([pal[v] for r in rows for v in r])
    im.resize((W * 3, H * 4), Image.NEAREST).save(path)


def one(run, w, args, disk, romfile, sym, want):
    d = os.path.join(run, str(w))
    frames = fixture.make(d, args + ["-weapon", str(w)])
    fix = os.path.getsize(os.path.join(d, "fix.bin"))
    segs = open(os.path.join(d, "fix.bin"), "rb").read(3)[2]
    hook = sym["_test_hook"]
    s = ["until 0x%X 0xC3 3000" % (hook + 1), "load %s/fix.bin 0x%X %d" % (d, sym["_fix_ram"], fix),
         "poke 0x%X 1" % (hook + 2), "poke 0x%X 2" % (hook + 3), "poke 0x%X 0x5A" % hook]
    for k in range(segs):
        n = os.path.getsize("%s/seg%d.bin" % (d, k))
        s += ["until 0x%X 0x%X 6000" % (hook, 0x80 | k), "load %s/seg%d.bin 0x%X %d" % (d, k, sym["_script"], n),
              "poke 0x%X %d" % (sym["_seg_len"], n & 255), "poke 0x%X %d" % (sym["_seg_len"] + 1, n >> 8), "poke 0x%X 0" % hook]
    s += ["until 0x%X 0xDD 9000" % hook, "wait 60", "peek 0x%X 2" % sym["_test_t1"],
          "dump e1.bin 0xE12000 0x8000", "dump b1.bin 0x012000 0x8000", "snap end"]
    open(os.path.join(d, "script.txt"), "w").write("\n".join(s) + "\n")
    open(os.path.join(d, "config.txt"), "w").write("g_cfg_rom_path = %s\ns7d1 = %s\n" % (romfile, disk))
    env = dict(os.environ, GSRIG_FN="", GSRIG_OUT=d, GSRIG_SCRIPT=os.path.join(d, "script.txt"), GSRIG_FAST="1")
    with open(os.path.join(d, "gsrig.log"), "w") as log:
        subprocess.run(["timeout", "120", RIG, "-config", os.path.join(d, "config.txt"), "-mem", "0"], cwd=d, env=env,
                       stdout=log, stderr=log)
    text = open(os.path.join(d, "gsrig.out")).read()
    m = re.search(r"peek \w+: (\w\w) (\w\w)", text)
    if "TIMEOUT" in text or not m:
        return w, None, None, 0, "the shot never ended"
    lag = (int(m.group(1), 16) | int(m.group(2), 16) << 8) - frames
    ref = open(os.path.join(d, "ref", "shot1.px"), "rb").read()
    e1, b1 = (open(os.path.join(d, n), "rb").read() for n in ("e1.bin", "b1.bin"))
    bad, rows = 0, []
    for y in range(H):
        row = []
        for x in range(W):
            b = e1[y * 160 + (x >> 1)]
            v = b & 15 if x & 1 else b >> 4
            r = ref[y * W + x]              # (0 sky, 1 dirt, 2 fire)
            e = 15 if r == 2 else want[r][y][x]
            if v > 10 and v != e:
                bad += 1
                v = 16
            row.append(v)
        rows.append(row)
    if bad:
        picture(os.path.join(d, "diff.png"), rows)
    copy = sum(a != b for a, b in zip(e1[:0x7E00], b1[:0x7E00]))
    return w, bad, lag, frames, "bank 1 differs in %d bytes" % copy if copy else ""


def main():
    args, opt, gate, flat = sys.argv[1:], {"-jobs": "6", "-seed": "5", "-rom": "1", "-disk": os.path.join(TOP, "build", "test.po")}, 0, 0
    rest = []
    while args:
        a = args.pop(0)
        if a == "-gate":
            gate = 1
        elif a == "-flat":
            flat = 1
        elif a in ("-jobs", "-seed", "-rom", "-disk", "-shield"):
            opt[a] = args.pop(0)
        else:
            rest.append(a)
    if not rest:
        sys.exit(__doc__)
    out = os.path.abspath(rest[0])
    os.makedirs(out, exist_ok=True)
    fixture.refview()
    sym, want = labels(os.path.join(TOP, "build", "apple2gs-test", "game.bin.lbl")), expected()
    romfile, disk = rom(int(opt["-rom"]), out), os.path.abspath(opt["-disk"])
    seed = ["-seed", opt["-seed"]]
    shield = ["-shield", opt.get("-shield", str(I_SHIELD))]
    weapons = [int(w) for w in rest[1:]] or list(range(33))
    runs = [("hilly", seed), ("flat", seed + ["-flat"]), ("shield", seed + shield)] if gate else \
           [("run", seed + (["-flat"] if flat else []) + (shield if "-shield" in opt else []))]
    fail = 0
    with concurrent.futures.ThreadPoolExecutor(int(opt["-jobs"])) as pool:
        for name, extra in runs:
            jobs = [pool.submit(one, os.path.join(out, name), w, extra, disk, romfile, sym, want) for w in weapons]
            for job in jobs:
                w, bad, lag, frames, note = job.result()
                fail += bad != 0 or bool(note)
                print("%s %2d: %s pixels differ, %s frames behind of %d%s" % (name, w, bad, lag, frames, note and "  (%s)" % note), flush=True)
    print("%d faults" % fail)
    sys.exit(1 if fail else 0)


main()
