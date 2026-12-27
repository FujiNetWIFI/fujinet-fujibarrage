#!/usr/bin/env python3
"""sndwav.py -- the Odyssey 2's sounds as WAVs, recorded from MAME: the
image's own player, with no FujiNet behind it.

    sndwav.py OUTDIR [IMAGE]        (O2SIM_MACHINE=videopac: the PAL console's)

title.wav: the title's tune, once round. Then the client gets as far as NO
ANSWER, where each cue is asked for (SNDQ) and cut out
as fx-NAME.wav. What each one sounds like is printed: how long, how loud.
"""
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
import mksnd  # noqa: E402

EACH = 150                      # frames a cue
TUNE = 256 * 7                  # the tune's jiffies


def record(steps, wav, image):
    with tempfile.TemporaryDirectory() as tmp:
        scen = os.path.join(tmp, "snd.scn")
        open(scen, "w").write(steps)
        env = dict(os.environ, O2SIM_WAV=wav, O2SIM_SECONDS="300")
        env.setdefault("O2SIM_LST", os.path.join(ROOT, "build", "o2", "barrage_p1.lst"))
        env.pop("O2SIM_FUJINET", None)
        subprocess.run([sys.executable, os.path.join(ROOT, "tools", "o2sim", "o2sim.py"), scen,
                        os.path.join(tmp, "out"), image], env=env, check=True,
                       stdout=subprocess.DEVNULL)
    with wave.open(wav) as src:
        rate = src.getframerate()
        return rate, np.frombuffer(src.readframes(src.getnframes()), dtype="<i2")


def save(path, rate, data):
    with wave.open(path, "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(rate)
        out.writeframes(data.astype("<i2").tobytes())


def loud(data):
    return np.nonzero(np.abs(data.astype(int)) > 300)[0]


def main(out, image):
    fps = 50.0 if os.environ.get("O2SIM_MACHINE") == "videopac" else 59.92
    os.makedirs(out, exist_ok=True)
    tmp = os.path.join(out, "all.wav")
    rate, data = record("wait %d\n" % (TUNE * fps / 60 + 120), tmp, image)
    first = loud(data)[0]
    first = next(at for at in loud(data) if at > first + rate // 60)     # (the boot's click)
    save(os.path.join(out, "title.wav"), rate, data[first:first + int(rate * TUNE / 60)])
    names = [name for name, _ in mksnd.CUES if name != "none"]
    steps = "wait 100\npress fire\nwait 900\n"
    for num in range(len(names)):
        steps += "xpoke SNDQ %d\nwait %d\n" % (num + 1, EACH)
    rate, data = record(steps, tmp, image)
    os.remove(tmp)
    heard = loud(data)              # (silence between them: more than half a second)
    begins = [heard[0]] + [new for old, new in zip(heard, heard[1:]) if new - old > rate // 2]
    for start, name in zip(begins[-len(names):], names):
        cut = data[max(0, start - rate // 20):start + 2 * rate]
        at = loud(cut)
        save(os.path.join(out, "fx-%s.wav" % name), rate, cut)
        print("%-10s %4.0f ms, peak %5d" % (name, (at[-1] - at[0]) / rate * 1000,
                                            np.abs(cut.astype(int)).max()))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "r2r", "o2", "barrage.bin"))
