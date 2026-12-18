#!/usr/bin/env python3
"""lagreport.py OUTDIR [OUTDIR...] -- what a zxprobe run's samples.csv says about
the game's speed (a STATS=1 tape, tools/zxgo/zxprobe.sh):

  segments  each script segment: its script frames (50 Hz) against the frames
            it took to play (lag = the difference), the gap before it (the D,
            the server, the link), its bytes
  shots     a shot's segments together, and the frames from its end until the
            field's dirty list was empty (the screen caught up)
  render    cells drawn a frame, frames that ended with cells waiting, the
            fire's re-marks
  phases    where the frames' ends found the program (stats.asm zs_hist): in
            scripts, and out of them while the field shows
  net       card requests, their mean and longest reply (60ths)
With several OUTDIRs, a table of the headline numbers side by side."""
import csv
import os
import statistics
import sys

PH = ["other", "wait", "render", "player", "net", "frame", "hud", "terrain", "decode", "state",
      "aim", "room"]


def load(d):
    rows = []
    with open(os.path.join(d, "samples.csv")) as f:
        for r in csv.DictReader(f):
            if None in r.values():
                break                   # (a run still writing: its last line)
            rows.append({k: float(v) if k == "t" else int(v) for k, v in r.items()})
    return rows


def d16(a, b):
    return (b - a) & 0xFFFF


def analyse(rows):
    out = {}
    segs = []
    start = None
    gap_from = None
    last = rows[0]                      # (the sums at the last segment's end)
    for i in range(1, len(rows)):
        p, r = rows[i - 1], rows[i]
        if not p["script"] and r["script"]:
            start = r
            if gap_from is not None:
                start = dict(r, gap=d16(gap_from["zxf"], r["zxf"]) % 256)
        if d16(p["sn"], r["sn"]):
            real = d16(last["sreal"], r["sreal"]) * 50 / 60
            frames = d16(last["sframes"], r["sframes"])
            last = r
            segs.append({
                "t": r["t"], "sid": r["segsid"], "no": r["segno"], "bytes": r["seglen"],
                "frames": frames, "real": real, "lag": real - frames,
                "gap": (start or {}).get("gap"), "end_i": i,
            })
            gap_from = r
            start = None
    out["segs"] = segs
    # shots: segments by sid in a row; the settle: frames from the last
    # segment's end until nd is 0 (or the next script starts)
    shots = []
    for s in segs:
        if shots and shots[-1]["sid"] == s["sid"]:
            sh = shots[-1]
        else:
            sh = {"sid": s["sid"], "segs": 0, "frames": 0, "real": 0.0, "lag": 0.0, "t": s["t"]}
            shots.append(sh)
        sh["segs"] += 1
        sh["frames"] += s["frames"]
        sh["real"] += s["real"]
        sh["lag"] += s["lag"]
        sh["end_i"] = s["end_i"]
    for sh in shots:
        # (until the dirty list is empty, or the next segment plays: its
        # script frames move)
        i = e = sh["end_i"]
        n = 0
        while i + 1 < len(rows) and rows[i]["nd"] and rows[i + 1]["sframes"] == rows[e]["sframes"]:
            i += 1
            n += (rows[i]["zxf"] - rows[i - 1]["zxf"]) & 0xFF
        sh["settle"] = n
        sh["settle_cut"] = bool(rows[i]["nd"]) and i + 1 < len(rows)
        sh["nd_end"] = rows[e]["nd"]
    out["shots"] = shots
    # skips: net_tv to FFh (a resync: the field all again)
    out["resyncs"] = sum(1 for i in range(1, len(rows)) if rows[i]["tv"] == 0xFF and rows[i - 1]["tv"] != 0xFF and rows[i - 1]["live"])
    # render, phases, net over the field's time
    live = [i for i in range(1, len(rows)) if rows[i]["live"] and rows[i - 1]["live"] and rows[i]["engine"]]
    def sums(idx):
        frames = cells = fire = full = 0
        hist = [0] * len(PH)
        states = huds = 0
        for i in idx:
            p, r = rows[i - 1], rows[i]
            frames += (r["zxf"] - p["zxf"]) & 0xFF
            cells += d16(p["cells"], r["cells"])
            fire += d16(p["fire"], r["fire"])
            full += d16(p["full"], r["full"])
            for k in range(len(PH)):
                hist[k] += d16(p["h_" + PH[k]], r["h_" + PH[k]])
            states += d16(p["states"], r["states"])
            huds += d16(p["huds"], r["huds"])
        return {"frames": frames, "cells": cells, "fire": fire, "full": full, "hist": hist,
                "states": states, "huds": huds}
    out["live"] = sums(live)
    out["script"] = sums([i for i in live if rows[i]["script"]])
    out["noscript"] = sums([i for i in live if not rows[i]["script"]])
    a, b = rows[0], rows[-1]
    req = d16(a["req"], b["req"])
    out["net"] = {"req": req, "lat": d16(a["lat"], b["lat"]) / req if req else 0, "latmax": b["latmax"]}
    out["fscan"] = d16(a["fscan"], b["fscan"])
    out["seconds"] = b["t"] - a["t"]
    return out


def pct(h):
    n = sum(h) or 1
    return "  ".join("%s %d%%" % (PH[k], round(100 * h[k] / n)) for k in range(len(PH)) if h[k])


def report(d):
    rows = load(d)
    a = analyse(rows)
    print("== %s: %.0f s of samples" % (d, a["seconds"]))
    print("-- segments: sid.no bytes script-frames real-frames lag gap-before")
    for s in a["segs"]:
        print("  %6.1fs %3d.%d %5d %5d %7.1f %7.1f %s" % (
            s["t"], s["sid"], s["no"], s["bytes"], s["frames"], s["real"], s["lag"],
            "" if s["gap"] is None else s["gap"]))
    print("-- shots: sid segs script real lag | dirty at end, frames to catch up")
    for sh in a["shots"]:
        print("  %6.1fs %3d %2d %5d %7.1f %7.1f | %4d %5d%s" % (
            sh["t"], sh["sid"], sh["segs"], sh["frames"], sh["real"], sh["lag"],
            sh["nd_end"], sh["settle"], " (cut: next script)" if sh["settle_cut"] else ""))
    for k in ("script", "noscript"):
        s = a[k]
        if not s["frames"]:
            continue
        print("-- field, %s: %d frames, %.2f cells a frame, %d%% of frames ended with cells waiting,"
              " fire re-marks %d" % ("in scripts" if k == "script" else "out of scripts", s["frames"],
                                      s["cells"] / s["frames"], 100 * s["full"] / s["frames"], s["fire"]))
        print("   phases: " + pct(s["hist"]))
        print("   states %.2f a second, whole HUDs %.2f a second" % (
            50 * s["states"] / s["frames"], 50 * s["huds"] / s["frames"]))
    print("-- fire_step passes %d, resyncs %d" % (a["fscan"], a["resyncs"]))
    print("-- net: %d requests, mean reply %.2f jiffies, longest %d" % (
        a["net"]["req"], a["net"]["lat"], a["net"]["latmax"]))
    return a


def headline(a):
    shots = a["shots"]
    lags = [s["lag"] for s in shots] or [0]
    settles = [s["settle"] for s in shots] or [0]
    sc = a["script"]
    return {
        "shots": len(shots),
        "lag mean": statistics.mean(lags),
        "lag worst": max(lags),
        "shots > 4 s behind": sum(1 for x in lags if x > 200),
        "catch-up mean": statistics.mean(settles),
        "catch-up worst": max(settles),
        "cells/frame (scripts)": sc["cells"] / sc["frames"] if sc["frames"] else 0,
        "cells/frame (else)": a["noscript"]["cells"] / a["noscript"]["frames"] if a["noscript"]["frames"] else 0,
        "fire re-marks": a["live"]["fire"],
        "resyncs": a["resyncs"],
    }


def main():
    res = [(d, report(d)) for d in sys.argv[1:]]
    if len(res) > 1:
        heads = [(d, headline(a)) for d, a in res]
        keys = list(heads[0][1])
        print("\n%-24s" % "" + "".join("%16s" % os.path.basename(d.rstrip("/"))[:15] for d, _ in heads))
        for k in keys:
            print("%-24s" % k + "".join("%16.1f" % h[k] for _, h in heads))
    elif res:
        h = headline(res[0][1])
        print("-- headline: " + ", ".join("%s %.1f" % kv for kv in h.items()))


if __name__ == "__main__":
    main()
