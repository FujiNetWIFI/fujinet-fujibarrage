#!/usr/bin/env python3
"""mkscene.py -- the spike's canned scene: a refview field and its tanks as
the 768 bytes of the cartridge's planes, plus the shooter's cells.

    mkscene.py REFVIEW_DIR FIELD_LISTING OUT.inc [SHOOTER]

REFVIEW_DIR holds shot1.px (40x80, a byte a pixel) and shot1.tanks (on, x,
y, angle/2 per seat). FIELD_LISTING is the field bank's listing (the seam
variants' addresses). The layout rules here are the ones BUILDJOBS will
implement: tools/a26/pfmodel.py is the shared model.
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mkfield as K  # noqa: E402
import pfmodel as M  # noqa: E402

CAL_COL = [0x0E, 0x0E, 0x1E, 0x3E, 0x5E, 0x7E, 0x9E, 0xBE, 0xDE, 0xFE]
SEAT_COL = [0x1C, 0x46, 0x86, 0xC8, 0x3A, 0x0E, 0x56, 0x98, 0x2C, 0xDA]


def symbols(lst):
    syms = {}
    pat = re.compile(r"\b([A-Z_][A-Z0-9_]*)\s*:\s*([0-9A-F]{4})\s+C\b")
    for line in open(lst):
        for m in pat.finditer(line):
            syms.setdefault(m.group(1), int(m.group(2), 16))
    return syms


def fletcher(b):
    s1 = s2 = 0
    for c in b:
        s1 = (s1 + c) % 255
        s2 = (s2 + s1) % 255
    return s1, s2


def cobs(b):
    """proto.COBSEncode"""
    out, code, ci = bytearray([0]), 1, 0
    for c in b:
        if c:
            out.append(c)
            code += 1
        if c == 0 or code == 0xFF:
            out[ci] = code
            code, ci = 1, len(out)
            out.append(0)
    out[ci] = code
    return bytes(out)


def settle_ops(seg):
    """shot bytes -> [(x0, n, entries)] for its OP_SETTLEs, in order"""
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "arc"))
    import fieldcheck as F
    F.FW, F.FH = M.FW, M.FH
    out, i = [], 0
    while i < len(seg):
        o = seg[i]
        i += 1
        if o == 0:
            continue
        if o in F.FIXLEN:
            i += F.FIXLEN[o]
        elif o == 0x11:
            i += 7 + seg[i + 6]
        elif o == 0x24:
            i += 4 + 3 * seg[i + 3]
        elif o == 0x30:
            i += 2 + seg[i + 1]
        elif o == 0x25:
            x0, n = seg[i] | seg[i + 1] << 8, seg[i + 2]
            j = i + 4
            for k in range(n):
                _, ln = F.entry(seg, j)
                j += ln
            out.append((x0, n, bytes(seg[i + 4:j])))
            i = j
        else:
            raise SystemExit("mkscene: op %02X?" % o)
    return out


def main():
    rv, lst, out = sys.argv[1:4]
    shooter = int(sys.argv[4]) if len(sys.argv) > 4 else 1
    syms = symbols(lst)
    K.VARS = K.pick_variants()
    var_addr = [syms["VAR%d" % k] for k in range(len(K.VARS))]
    cal = os.getenv("CAL")
    if cal:
        # calibration: an empty field, the shooter at clock 0 row 76, player
        # 1's jobs at the given clocks, one every 10 rows, in both lists
        px = bytes(M.FW * M.FH)
        p0c = int(os.getenv("CALP0", "0"))
        tanks = [{"seat": 1, "on": 1, "x": (p0c + 2) // 4, "y": 79, "angle": 90}]
        clocks = [int(c) for c in cal.split(",")]
        jobs = []
        for j, c in enumerate(clocks):
            jobs.append({"seat": 2 + j, "on": 1, "x": 0, "y": 3 + 10 * j, "angle": 0,
                         "top": 10 * j, "clk": c})
        planes = M.field_planes(px)
        M.put_jobs(planes, [jobs, jobs], CAL_COL, var_addr)
    else:
        px = open(os.path.join(rv, "shot1.px"), "rb").read()
        tk = open(os.path.join(rv, "shot1.tanks"), "rb").read()
        tanks = []
        for s in range(10):
            on, x, y, a2 = tk[4 * s:4 * s + 4]
            tanks.append({"seat": s, "on": on, "x": x, "y": y, "angle": a2 * 2})
        planes = M.field_planes(px)
        others = [t for t in tanks if t["on"] and t["seat"] != shooter]
        lists = M.build_jobs(others)
        if os.getenv("MARKS", "1") == "1":
            M.put_marks(planes, others)
        M.put_jobs(planes, lists, SEAT_COL, var_addr)

    # the terrain test (TERRTEST=1): the field starts as garbage; the boot
    # rebuilds it from the refview TERRAIN entries, then applies shot 1's
    # settles (tools/a26sim/pfcheck.lua compares the result with shot1.px)
    reqs, tdata = [], bytearray()
    if os.getenv("TERRTEST"):
        import random
        rnd = random.Random(7)
        for p in range(6):
            for y in range(M.FH):
                keep = 0x0F if p in (0, 3) else 0
                planes[p * 128 + y] = (planes[p * 128 + y] & keep) | (rnd.randrange(256) & ~keep & 0xFF)
        fb = open(os.path.join(rv, "field.bin"), "rb").read()
        # G frames: base tv, new tv, flags, x16, then entries (one frame here)
        x0 = fb[3] | fb[4] << 8
        reqs.append((len(tdata), x0, M.FW - x0))
        tdata += fb[5:]
        seg = open(os.path.join(rv, "shot1.bin"), "rb").read()
        for x0, n, ent in settle_ops(seg):
            reqs.append((len(tdata), x0, n))
            tdata += ent
        assert len(tdata) <= 256
    # the decoder test: shot 1's bytes as the server's S frames
    sframes = bytearray()
    nsfr = 0
    if os.getenv("TERRTEST"):
        seg = open(os.path.join(rv, "shot1.bin"), "rb").read()
        for off in range(0, len(seg), 120):
            d = seg[off:off + 120]
            raw = bytes([ord("S"), 1, 0, 0, off & 255, off >> 8]) + d
            sframes += cobs(raw + bytes(fletcher(raw))) + b"\0"
            nsfr += 1
    sh = tanks[0] if cal else tanks[shooter]
    p0x, p0top, p0sh, p0ref = M.p0_cells(sh)
    L = ["; GENERATED by tools/a26/mkscene.py -- do not edit.",
         "SCP0X   EQU     %d" % p0x, "SCP0TOP EQU     %d" % p0top,
         "SCP0SH  EQU     %d" % p0sh, "SCP0REF EQU     %d" % p0ref,
         "NTREQ   EQU     %d" % len(reqs)]
    L.append("TREQO:  db      " + (",".join("%d" % r[0] for r in reqs) or "0"))
    L.append("TREQX:  db      " + (",".join("%d" % r[1] for r in reqs) or "0"))
    L.append("TREQE:  db      " + (",".join("%d" % (r[1] + r[2]) for r in reqs) or "0"))
    L.append("NTDATA  EQU     %d" % len(tdata))
    L.append("TDATA:")
    for i in range(0, len(tdata), 16):
        L.append("        db      " + ",".join("$%02X" % b for b in tdata[i:i + 16]))
    if not tdata:
        L.append("        db      0")
    L.append("NSFR    EQU     %d" % nsfr)
    L.append("NSLEN   EQU     %d" % (len(open(os.path.join(rv, "shot1.bin"), "rb").read()) if nsfr else 0))
    L.append("SFRAMES:")
    for i in range(0, len(sframes), 16):
        L.append("        db      " + ",".join("$%02X" % b for b in sframes[i:i + 16]))
    if not sframes:
        L.append("        db      0")
    L.append("SCENEP:")
    for i in range(0, 768, 16):
        L.append("        db      " + ",".join("$%02X" % b for b in planes[i:i + 16]))
    open(out, "w").write("\n".join(L) + "\n")
    print("mkscene: shooter seat %d at clock %d row %d" % (shooter, p0x, p0top))


if __name__ == "__main__":
    main()
