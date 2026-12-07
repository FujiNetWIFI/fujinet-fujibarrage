#!/usr/bin/env python3
"""sndwav.py OUTDIR -- Checkpoint 2's WAVs: every effect and tune of the 2600
build (tools/a26/mksnd.py's), played by MAME's TIA in the TEST image's
offline scene (tools/a26sim/sndwav.lua), cut into OUTDIR/NN-name.wav.
Builds the TEST image (build/a26-test) first."""
import os
import re
import subprocess
import sys
import wave

HERE = os.path.dirname(os.path.abspath(__file__))
TOP = os.path.dirname(os.path.dirname(HERE))
MAME = os.environ.get("MAME", os.path.expanduser("~/Workspace/mame"))
OUT = os.path.join(TOP, "build/a26-test")


def main():
    od = os.path.abspath(sys.argv[1])
    os.makedirs(od, exist_ok=True)
    subprocess.run(["bash", "tools/a26/build.sh"], cwd=TOP, check=True, capture_output=True,
                   env=dict(os.environ, TEST="1", OUT="build/a26-test"))
    defs = {}
    for line in open(os.path.join(OUT, "snddefs.inc")):
        m = re.match(r"(SFX|MUS)_(\w+)\s+EQU\s+(\d+)", line)
        if m:
            defs[(m.group(1), m.group(2))] = int(m.group(3))
    steps = {}
    cv = open(os.path.join(OUT, "snd.inc")).read().split("SNDCV:")[1].split("\n")[0]
    cv = [int(x.strip().lstrip("$"), 16) for x in cv.replace("db", "").split(",")]
    items = []
    for (k, n), v in defs.items():
        if k == "SFX":
            n_steps = cv.index(0xFF, v) - v
            items.append((n.lower(), "e", v, n_steps * 2 + 6))
    lens = {"TITLE": 32 * 60, "SHOP": 70, "WIN": 160, "OVER": 240}
    for (k, n), v in defs.items():
        if k == "MUS":
            items.append(("mus_" + n.lower(), "t", v, lens[n]))
    wav = os.path.join(od, "all.wav")
    sched = os.path.join(od, "sched.txt")
    env = dict(os.environ, SDL_VIDEODRIVER="dummy", A26_ZP=os.path.join(OUT, "zp.lua"), FUJINET_TCP="127.0.0.1:1",
               SND_LIST=",".join("%s:%s:%d:%d" % it for it in items), SND_SCHED=sched)
    subprocess.run(["./mame", "a2600", "-cartslot", "fujinet", "-cart", os.path.join(OUT, "barrage.bin"),
                    "-video", "none", "-nothrottle", "-seconds_to_run", "300", "-wavwrite", wav,
                    "-autoboot_script", os.path.join(TOP, "tools/a26sim/sndwav.lua"),
                    "-nvram_directory", os.path.join(od, "nv"), "-cfg_directory", os.path.join(od, "cfg")],
                   cwd=MAME, env=env, capture_output=True)
    w = wave.open(wav)
    rate, ch, sw = w.getframerate(), w.getnchannels(), w.getsampwidth()
    data = w.readframes(w.getnframes())
    w.close()
    for k, line in enumerate(open(sched)):
        name, t, frames = line.split()
        a = int(float(t) * rate)
        b = a + int((int(frames) / 60 + 0.25) * rate)
        o = wave.open(os.path.join(od, "%02d-%s.wav" % (k + 1, name)), "w")
        o.setnchannels(ch)
        o.setsampwidth(sw)
        o.setframerate(rate)
        o.writeframes(data[a * ch * sw:b * ch * sw])
        o.close()
    os.remove(wav)
    print("%d WAVs in %s" % (k + 1, od))


if __name__ == "__main__":
    main()
