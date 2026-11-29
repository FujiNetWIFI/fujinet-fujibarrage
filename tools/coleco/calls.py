#!/usr/bin/env python3
"""calls.py OUTDIR [-flat] WEAPON... -- the Adam player's field-primitive traffic for a
weapon's shot (tools/adamsim/adamrun `calls`): get/plot/swap calls, ellipse spans
(partial edge cells, full interior cells), settled columns. Sizes the ColecoVision's
VRAM-model cost: calls x the measured cost of each kind of run access."""
import os, subprocess, sys
TOP = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(TOP, "tools", "adamsim"))
import fixture
ADAMRUN = os.path.join(TOP, "tools", "adamsim", "adamrun")
DDP = os.path.join(TOP, "r2r", "adam", "barrage.ddp")
MAP = os.path.join(TOP, "build", "adam", "game.map")
SYMS = "_fld_get _fld_plot _fld_swap _fld_cols _fld_hspan fld_espan"


def one(out, w, flat, seed="1"):
    d = os.path.join(out, "w%02d%s" % (w, "f" if flat else ""))
    os.makedirs(d, exist_ok=True)
    extra = ["-flat"] if flat else []
    fixture.make(d, ["-seed", seed, "-weapon", str(w)] + extra)
    scen = os.path.join(d, "scene")
    open(scen, "w").write(
        "until _test_hook+1 0xC3 600\nload _fix_ram %s\nserve _test_hook %s\npoke _test_hook+2 1 2\n"
        "poke _test_hook 0x5A\ncalls 1500 %s\npeekw _test_t1\n" % (os.path.join(d, "fix.bin"), d, SYMS))
    r = subprocess.run([ADAMRUN, DDP, MAP, scen, d], capture_output=True, text=True)
    if r.returncode:
        return None
    res = {}
    for line in r.stdout.splitlines():
        p = line.split()
        if p[:1] == ["calls"] and p[1] == "span-cells":
            res.update(partial=int(p[3]), full=int(p[5]), pixels=int(p[7]), cols=int(p[9]))
        elif p[:1] == ["calls"]:
            res[p[1]] = int(p[2])
        elif line.startswith("_test_t1:"):
            res["frames"] = int(p[1])
    return res


def main():
    a = sys.argv[1:]
    out = a.pop(0)
    flat = "-flat" in a
    ws = [int(x) for x in a if x != "-flat"]
    print("%-3s %6s | %6s %6s %6s | %6s %7s %7s | %6s" %
          ("w", "frames", "get", "plot", "swap", "spans", "partial", "full", "cols"))
    for w in ws:
        r = one(out, w, flat)
        if not r:
            print("w%d failed" % w)
            continue
        print("%-3d %6d | %6d %6d %6d | %6d %7d %7d | %6d" %
              (w, r.get("frames", 0), r["_fld_get"], r["_fld_plot"], r["_fld_swap"],
               r["_fld_hspan"] + r["fld_espan"], r["partial"], r["full"], r["cols"]))


main()
