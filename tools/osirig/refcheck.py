#!/usr/bin/env python3
"""refcheck.py -- the Challenger 1P's player against the server's reference
view, on the FujiNet Go OSI desktop's core (tools/osirig/rig.sh's runner;
the Spectrum's tools/zxgo/refcheck.py's way: one TEST=1 build serves every
run).

usage: tools/osirig/refcheck.py [-gate] [-flat] [-seed N] [-shield I]
           [-aim ANGLE POWER] [-layout 24|48] [-j N] OUTDIR [WEAPON...]

For each weapon (proto I_* number): refview makes a shot with it at the
layout's shape (tools/adamsim/fixture.py's blob), the runner boots the TEST=1
disk (tools/osi/build.sh with TEST=1: r2r/osic1p-test/barrage-test.65d)
through CONFIG, loads the fixture, plays scene 1 serving the shot's
segments, and dumps the store (fld.s's planes); it is compared with
refview's field after the shot, pixel for pixel: dirt and fire. The lag:
the jiffies the shot took to play (test_t1) less the script's own frames.
OUTDIR/<run>/W/{c1p,ref,diff}.png and the run's screen.
-gate: every weapon (0-32), hilly, flat and with shields (I_SHIELD on the
even seats): 99 runs. Exits non-zero if any pixel differs.
"""
import os
import queue
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
TOP = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(TOP, "tools", "adamsim"))
import fixture  # noqa: E402

I_SHIELD = 42
SHAPES = {
    24: (48, 42, ["-w", "48", "-h", "42", "-par", "85", "-tankw", "2", "-tankh", "2", "-buf", "1024"]),
    48: (48, 80, ["-w", "48", "-h", "80", "-par", "171", "-tankw", "1", "-tankh", "5", "-buf", "1024"]),
}
DISK = os.path.abspath(os.environ.get("DISK", os.path.join(TOP, "r2r", "osic1p-test", "barrage-test.65d")))


def field(dirt_plane, fire_plane, width, height):
    """the store's pixels: 1 sky, 2 dirt, 3 fire"""
    out = []
    for ypos in range(height):
        base = (ypos >> 3) * width
        mask = 1 << (ypos & 7)
        out.append([3 if fire_plane[base + xpos] & mask else 2 if dirt_plane[base + xpos] & mask else 1 for xpos in range(width)])
    return out


def picture(path, rows):
    from PIL import Image
    colours = {1: (40, 60, 160), 2: (200, 160, 60), 3: (255, 80, 40), 9: (255, 255, 255)}
    img = Image.new("RGB", (len(rows[0]), len(rows)))
    for ypos, row in enumerate(rows):
        for xpos, value in enumerate(row):
            img.putpixel((xpos, ypos), colours.get(value, (0, 0, 0)))
    img.resize((len(rows[0]) * 8, len(rows) * 4), Image.NEAREST).save(path)


def one(slot, outdir, weapon, layout, seed, extra):
    os.makedirs(outdir, exist_ok=True)
    fld_w, fld_h, shape = SHAPES[layout]
    fixture.SHAPE = shape
    fixture.FIX_RAM = 512
    frames = fixture.make(os.path.join(outdir, "fix"), ["-seed", seed, "-weapon", str(weapon)] + extra)
    nseg = len([fname for fname in os.listdir(os.path.join(outdir, "fix")) if fname.startswith("seg")])
    psz = fld_w * ((fld_h + 7) // 8)
    fixd = os.path.join(outdir, "fix")
    steps = ["waitmem @_test_hook+1@ FF C3 120",
             "load @_fix_ram@ %s/fix.bin" % fixd,
             "poke @_test_hook+2@ 01",
             "poke @_test_hook+3@ 02",
             "poke @_test_hook@ 5A"]
    for seg in range(nseg):
        size = os.path.getsize(os.path.join(fixd, "seg%d.bin" % seg))
        steps += ["waitmem @_test_hook@ FF %02X 120" % (0x80 | seg),
                  "load @_script@ %s/seg%d.bin" % (fixd, seg),
                  "poke @_seg_len@ %02X" % (size & 255),
                  "poke @_seg_len+1@ %02X" % (size >> 8),
                  "poke @_test_hook@ 00"]
    steps += ["waitmem @_test_hook@ FF DD 300",
              "save @_fld_pd@ %X %s/pd.bin" % (psz, outdir),
              "save @_fld_pf@ %X %s/pf.bin" % (psz, outdir),
              "peek @_test_t1@ 2",
              "sleep 1",
              "shot @/screen.ppm",
              "pass"]
    open(os.path.join(outdir, "check.steps"), "w").write("\n".join(steps) + "\n")
    env = dict(os.environ, DISK=DISK, DEVSET="none", ROOM="none", TEST="1",
               PREFS=str(2 if layout == 24 else 3), TMO="400")
    proc = subprocess.run([os.path.join(HERE, "rig.sh"), os.path.join(outdir, "check.steps"), os.path.join(outdir, "run")],
                       env=env, capture_output=True, text=True)
    log = proc.stdout
    played = None
    for line in log.splitlines():
        if line.startswith("PEEK"):
            words = line.split(":")[1].split()
            played = int(words[0], 16) | int(words[1], 16) << 8
    if "PASS" not in log or not os.path.exists(os.path.join(outdir, "pd.bin")):
        return False, None, "weapon %2d: the run failed (%s)" % (weapon, log.strip().splitlines()[-2:] if log else "?")
    ours = field(open(os.path.join(outdir, "pd.bin"), "rb").read(), open(os.path.join(outdir, "pf.bin"), "rb").read(),
                 fld_w, fld_h)
    ref = open(os.path.join(fixd, "ref", "shot1.px"), "rb").read()
    theirs = [[{0: 1, 1: 2, 2: 3}.get(ref[ypos * fld_w + xpos], 1) for xpos in range(fld_w)] for ypos in range(fld_h)]
    ndirt = nfire = 0
    diff = []
    for ypos in range(fld_h):
        row = []
        for xpos in range(fld_w):
            mine, refs = ours[ypos][xpos], theirs[ypos][xpos]
            if mine != refs:
                if 2 in (mine, refs):
                    ndirt += 1
                else:
                    nfire += 1
                row.append(9)
            else:
                row.append(mine)
        diff.append(row)
    picture(os.path.join(outdir, "c1p.png"), ours)
    picture(os.path.join(outdir, "ref.png"), theirs)
    picture(os.path.join(outdir, "diff.png"), diff)
    lag = None if played is None else played - frames
    return ndirt == 0 and nfire == 0, lag, "weapon %2d: %4d dirt, %4d fire pixels differ, %s jiffies behind (%d)" % (
        weapon, ndirt, nfire, "?" if lag is None else "%4d" % lag, frames)


def main():
    args = sys.argv[1:]
    gate = "-gate" in args
    flat = "-flat" in args
    args = [arg for arg in args if arg not in ("-gate", "-flat")]
    seed, extra, jobs, layout = "5", [], 4, 24
    while args and args[0] in ("-seed", "-aim", "-shield", "-j", "-layout"):
        if args[0] == "-seed":
            seed, args = args[1], args[2:]
        elif args[0] == "-aim":
            extra, args = extra + ["-angle", args[1], "-power", args[2]], args[3:]
        elif args[0] == "-shield":
            extra, args = extra + ["-shield", args[1]], args[2:]
        elif args[0] == "-layout":
            layout, args = int(args[1]), args[2:]
        else:
            jobs, args = int(args[1]), args[2:]
    if not args:
        sys.exit(__doc__)
    out = os.path.abspath(args[0])
    weapons = [int(arg) for arg in args[1:]] or list(range(33))
    runs = [("hilly", []), ("flat", ["-flat"]), ("shield", ["-shield", str(I_SHIELD)])] if gate else \
        [("flat" if flat else "run", ["-flat"] if flat else [])]
    fixture.refview()
    # the runner once, before the runs (each would build it at once)
    probe = os.path.join(TOP, "build", "osirig", "osiprobe")
    if not os.path.exists(probe) or os.path.getmtime(probe) < os.path.getmtime(os.path.join(HERE, "mkprobe.py")):
        os.makedirs(os.path.dirname(probe), exist_ok=True)
        subprocess.run([sys.executable, "-I", os.path.join(HERE, "mkprobe.py"),
                        os.path.expanduser("~/Workspace/fujinet-go-osi-desktop"), probe + ".new"], check=True)
        os.replace(probe + ".new", probe)
    jobsl = [(name, more, weapon) for name, more in runs for weapon in weapons]
    slots = queue.Queue()
    for slot_no in range(1, jobs + 1):
        slots.put(slot_no)

    def run(job):
        slot_no = slots.get()
        try:
            return job, one(slot_no, os.path.join(out, job[0], str(job[2])), job[2], layout, seed, extra + job[1])
        finally:
            slots.put(slot_no)
    with ThreadPoolExecutor(jobs) as pool:
        res = list(pool.map(run, jobsl))
    bad, lags = 0, []
    cur = None
    for (name, _more, weapon), (good, lag, msg) in res:
        if name != cur:
            print("--", name)
            cur = name
        print(msg + ("" if good else "  <--"))
        bad += not good
        if lag is not None:
            lags.append((lag, name, weapon))
    if lags:
        worst = max(lags)
        print("lag: worst %d jiffies (%s, weapon %d), mean %.1f" % (worst[0], worst[1], worst[2],
                                                                  sum(entry[0] for entry in lags) / len(lags)))
    print("%d of %d runs differ" % (bad, len(res)))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
