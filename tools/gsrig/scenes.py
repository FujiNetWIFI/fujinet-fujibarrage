#!/usr/bin/env python3
"""scenes.py -- the IIgs's test scenes (src/test.c) that need no server, each
in a gsrig of its own, side by side (build/test.po: testdisk.sh).

    tools/gsrig/scenes.py OUTDIR

The shop's text timed (scene 10: jiffies a cursor step, a scroll), and WAVs:
every effect (7: one file each), the whistle (9), the tunes (6); each WAV's
peak and loudness, and whether it was silent or clipped.
"""
import concurrent.futures
import os
import re
import struct
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
TOP = os.path.dirname(os.path.dirname(HERE))
RIG = os.path.join(TOP, "build", "gsrig", "GSplus")
ROMS = os.environ.get("MAMEROMS", os.path.expanduser("~/Workspace/mame/roms"))
out = os.path.abspath(sys.argv[1])
os.makedirs(out, exist_ok=True)
sym = {}
for row in open(os.path.join(TOP, "build/apple2gs-test/game.bin.lbl")):
    words = row.split()
    sym.setdefault(words[2][1:], int(words[1], 16))
hook = sym["_test_hook"]
with open(out + "/rom1", "wb") as f:
    f.write(subprocess.run(["unzip", "-p", ROMS + "/apple2gs.zip", "apple2gsr1/342-0077-b"], check=True, capture_output=True).stdout)


def scene(num, arg):
    return ["until 0x%X 0xC3 3000" % (hook + 1), "poke 0x%X %d" % (hook + 2, num),
            "poke 0x%X %d" % (hook + 3, arg), "poke 0x%X 0x5A" % hook, "until 0x%X 0xA5 300" % hook]


def play(name, script):
    d = os.path.join(out, name)
    os.makedirs(d, exist_ok=True)
    open(d + "/script.txt", "w").write("\n".join(script) + "\n")
    open(d + "/config.txt", "w").write("g_cfg_rom_path = %s/rom1\ns7d1 = %s/build/test.po\n" % (out, TOP))
    env = dict(os.environ, GSRIG_FN="", GSRIG_OUT=d, GSRIG_SCRIPT=d + "/script.txt", GSRIG_FAST="1")
    with open(d + "/log", "w") as log:
        subprocess.run(["timeout", "120", RIG, "-config", d + "/config.txt", "-mem", "0"], cwd=d, env=env, stdout=log, stderr=log)
    return open(d + "/gsrig.out").read()


def level(path):
    data = open(path, "rb").read()[44:]
    v = struct.unpack("<%dh" % (len(data) // 2), data)
    mean = sum(v) / max(1, len(v))
    rms = (sum((s - mean) ** 2 for s in v) / max(1, len(v))) ** .5
    peak = max(map(abs, v), default=0)
    return peak, rms, sum(abs(s) >= 32767 for s in v)


cat = out + "/catalog.bin"
subprocess.run(["go", "run", "./cmd/barraged", "-catalog", cat, "-skill"], cwd=TOP + "/server", check=True)
n = os.path.getsize(cat)
jobs = {
    "shop": scene(10, 0) + ["load %s 0x%X %d" % (cat, sym["_catalog"], n), "poke 0x%X %d" % (sym["_cat_len"], n & 255),
                            "poke 0x%X %d" % (sym["_cat_len"] + 1, n >> 8), "until 0x%X 0xDD 6000" % hook,
                            "peek 0x%X 2" % sym["_test_t0"], "peek 0x%X 2" % sym["_test_t1"], "snap shop"],
    "whistle": scene(9, 0) + ["wav 360 whistle.wav"],
    "win": scene(6, 0) + ["wav 600 win.wav"],
    "over": scene(6, 1) + ["wav 600 over.wav"],
    "shoptune": scene(6, 2) + ["wav 1800 shop.wav"],
    "effects": scene(7, 0) + ["wav 180 fx-%02d.wav" % k for k in range(24)],
}
with concurrent.futures.ThreadPoolExecutor(6) as pool:
    text = dict(zip(jobs, pool.map(lambda j: play(j, jobs[j]), jobs)))
t = [int(a, 16) + 256 * int(b, 16) for a, b in re.findall(r"peek \w+: (\w\w) (\w\w)", text["shop"])]
print("shop: 18 cursor steps %s jiffies, 22 scrolls %s jiffies" % tuple(t or ["?", "?"]))
for name, said in text.items():
    if "TIMEOUT" in said:
        print(name, "TIMEOUT")
    for w in sorted(f for f in os.listdir(os.path.join(out, name)) if f.endswith(".wav")):
        print("%-14s peak %5d  rms %5d  clipped %d" % ((w,) + level(os.path.join(out, name, w))))
