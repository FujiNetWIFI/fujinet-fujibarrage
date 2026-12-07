#!/usr/bin/env python3
"""mkfield.py -- the Atari 2600 client's generated field kernel and tables.

    mkfield.py OUTDIR

OUTDIR/kernel.inc   the field kernel (the field bank includes it)
OUTDIR/p0shape.inc  player 0's padded shapes (the shooter's tank)
OUTDIR/xtab.inc     a colour clock -> its seam's RESP1 variant and HMP1

THE FIELD is 80 rows of two lines: the asymmetric playfield, every PF
register's table in its own plane (MT0-MT5, byte = row). Y is the row the
whole way down.

  line A  stx GRP1 (player 1, from X; latches player 0's VDEL), the shells
          (`cpy SnY / php` with S = ENAM1: Z -> the missile's enable),
          the six PF stores (PF0L from A, preloaded), the stack pointer
          back to ENAM1, player 0's next row into GRP0 (padded shapes: no
          counter, so no branch)
  line B  the six PF stores, player 1's next row into X (the low nibble of
          plane 0 or 3: its own sprite plane, drawn double width), iny,
          the next row's PF0L into A, the event test

PLAYER 1 is repositioned by a SEAM: three rows inside the terrain (no blank
line). Its first line B is one of NVAR generated variants (jmp (VARPTR)):
RESP1 at a fixed cycle, then a LATE HMOVE (written on cycle 73: no comb,
motion (HMP1 ^ $80) >> 4 clocks LEFT, so every other object holds HM = $80).
The seam's other rows load the next job's row, HMP1 and variant.

Every store's completion cycle is checked against its window; the variants'
RESP1 is placed on an exact cycle by a small scheduler.
"""
import itertools
import os
import sys

# completion-cycle windows. A store completing on cycle c changes the
# playfield at colour clock 3c+2 (Stella's 2-clock delay; MAME and Stella both
# drew PF2R's first block old when it completed on 65, FujiBlast's mkarena
# edge: a dash at column 32 on every seam's line B where columns 12 and 32
# differ). So a store must land before its first block (clock 68 + 4 * its
# first column) and after the left half's last block of that register.
WIN = {"PF0L": (0, 21), "PF1L": (0, 27), "PF2L": (0, 37),
       "PF0R": (28, 48), "PF1R": (39, 53), "PF2R": (50, 64),
       "GRP1": (0, 22), "ENAM": (0, 22)}
WSYNC_LAST = 73          # the last cycle a `sta WSYNC` may start on
HMOVE_START = 71         # `sta HMOVE` starts here: written on cycle 73. Late,
                         # no comb: Stella delays an HMOVE 6 clocks, so one
                         # written on 74 extends the NEXT line's blank (a comb)
SEAMH = 3
FROWS = 80


# Where RESP1 completing on cycle E puts player 1 (colour clock, 0 = the
# picture's left edge), and where a store in the blank does: CALIBRATED in
# MAME (tools/a26sim/p1x.lua), see xtab().
P1_K = 68               # pixel = 3*E - P1_K (+ P1_ADJ)
P1_ADJ = 14
P1_HB = 12


def coarse(e):
    return P1_HB if e is None else 3 * e - P1_K + P1_ADJ


# ------------------------------------------------------------------ lines
def ins(asm, cyc, size, win=None, tag=None):
    return {"asm": asm, "cyc": cyc, "size": size, "win": win, "tag": tag}


def pf(tab, reg, win):
    return [ins("lda     MT%d,y" % tab, 4, 3), ins("sta     %s" % reg, 3, 2, win)]


def check(lst, start=0, varc=0, name="?"):
    """Walk a line; check windows on both timings (start and start+varc).
    Returns the end cycle (the worst) and lines of assembly."""
    out = []
    for extra in (0, varc):
        c = start + extra
        for it in lst:
            c += it["cyc"] + (it.get("var", 0) if extra else 0)
            if it["win"]:
                lo, hi = WIN[it["win"]]
                assert lo <= c <= hi, (name, it["asm"], it["win"], c, extra)
    c = start
    for it in lst:
        out.append("        %-26s; %d" % (it["asm"], c))
        c += it["cyc"]
    end = start + sum(i["cyc"] for i in lst) + varc
    return end, out


def line_a_body(tail=()):
    """Line A after its WSYNC (or from cycle 1 after a variant). A = this
    row's PF0L (preloaded), X = player 1's row, S = ENAM1."""
    L = [ins("stx     GRP1", 3, 2, "GRP1"),
         ins("cpy     S1Y", 3, 2), ins("php", 3, 1, "ENAM"),
         ins("cpy     S0Y", 3, 2), ins("php", 3, 1, "ENAM"),
         ins("sta     PF0", 3, 2, "PF0L")]
    L += pf(1, "PF1", "PF1L") + pf(2, "PF2", "PF2L")
    L += [ins("ldx     #ENAM1", 2, 2), ins("txs", 2, 1)]
    L += pf(3, "PF0", "PF0R") + pf(4, "PF1", "PF1R") + pf(5, "PF2", "PF2R")
    p0 = ins("lda     (P0PTR),y", 5, 2)
    p0["var"] = 1                                   # a page crossing
    L += [p0, ins("sta     GRP0", 3, 2)]
    return L + list(tail)


FETCH = [ins("lda     (NPTR),y", 5, 2), ins("and     #$0F", 2, 2), ins("tax", 2, 1)]


def line_b_normal():
    L = pf(0, "PF0", "PF0L") + pf(1, "PF1", "PF1L") + pf(2, "PF2", "PF2L")
    L += pf(3, "PF0", "PF0R")
    L += FETCH
    L += pf(4, "PF1", "PF1R") + pf(5, "PF2", "PF2R")
    L += [ins("iny", 2, 1), ins("lda     MT0,y", 4, 3),
          ins("cpy     NEXTEV", 3, 2), ins("bne     ROW", 3, 2)]
    return L


def line_b_seam2():
    """X = JOBI (the next job): its row and HMP1; X = 0 for player 1."""
    L = pf(0, "PF0", "PF0L") + pf(1, "PF1", "PF1L") + pf(2, "PF2", "PF2L")
    L += pf(3, "PF0", "PF0R")
    L += [ins("lda     SROW,x", 4, 3), ins("sta     NEXTEV", 3, 2)]
    L += pf(4, "PF1", "PF1R")
    L += [ins("lda     SHM,x", 4, 3), ins("sta     HMP1", 3, 2)]
    L += pf(5, "PF2", "PF2R")
    L += [ins("ldx     #0", 2, 2), ins("iny", 2, 1), ins("lda     MT0,y", 4, 3)]
    return L


def line_b_seam3():
    """X = JOBI: its variant; then player 1's first row; falls into ROW."""
    L = pf(0, "PF0", "PF0L") + pf(1, "PF1", "PF1L") + pf(2, "PF2", "PF2L")
    L += pf(3, "PF0", "PF0R")
    L += [ins("lda     SVL,x", 4, 3), ins("sta     VARPTR", 3, 2)]
    L += pf(4, "PF1", "PF1R")
    L += [ins("lda     SVH,x", 4, 3), ins("sta     VARPTR+1", 3, 2)]
    L += pf(5, "PF2", "PF2R")
    L += FETCH + [ins("iny", 2, 1), ins("lda     MT0,y", 4, 3)]
    return L


def schedules():
    """Every seam row 1 line B we can build, keyed by the cycle its RESP1
    completes on (None: in the blank): from cycle 0 to the late HMOVE on
    cycle 71, every store in its window."""
    groups = {
        "PF0L": pf(0, "PF0", "PF0L"), "PF1L": pf(1, "PF1", "PF1L"), "PF2L": pf(2, "PF2", "PF2L"),
        "PF0R": pf(3, "PF0", "PF0R"), "PF1R": pf(4, "PF1", "PF1R"), "PF2R": pf(5, "PF2", "PF2R"),
        "COL": [ins("ldx     JOBI", 3, 2), ins("lda     SCOL,x", 4, 3), ins("sta     COLUP1", 3, 2)],
        "INC": [ins("inc     JOBI", 5, 2)],
        "X0": [ins("ldx     #0", 2, 2)],
        "RESP": [ins("sta     RESP1", 3, 2, tag="RESP")],
        "PAD": [ins("bit     MTMP", 3, 2)],
        "INY": [ins("iny", 2, 1)],
        "PRE": [ins("lda     MT0,y", 4, 3)],
    }
    must = [("COL", "INC"), ("COL", "X0"), ("INY", "PRE")]
    must += [(p, "INY") for p in ("PF0L", "PF1L", "PF2L", "PF0R", "PF1R", "PF2R")]
    must += [("PF0L", "PF1L"), ("PF1L", "PF2L"), ("PF0R", "PF1R"), ("PF1R", "PF2R"), ("PF2L", "PF0R")]
    fillers = ["COL", "INC", "X0"]
    core = ["PF0L", "PF1L", "PF2L", "PF0R", "PF1R", "PF2R", "INY", "PRE"]
    found = {}
    for fpos in itertools.combinations_with_replacement(range(-1, len(core)), 3):
        order = list(core)
        for k, f in sorted(zip(fpos, fillers), key=lambda t: -t[0]):
            order.insert(k + 1, f)
        for rp in range(len(order) + 1):
            o2 = order[:rp] + ["RESP"] + order[rp:]
            for pp in range(len(o2) + 1):
                o3 = o2[:pp] + ["PAD"] + o2[pp:]
                if any(o3.index(a) > o3.index(b) for a, b in must):
                    continue
                lst = [i for g in o3 for i in groups[g]]
                c, ok, re = 0, True, None
                for it in lst:
                    c += it["cyc"]
                    if it["win"]:
                        lo, hi = WIN[it["win"]]
                        if not lo <= c <= hi:
                            ok = False
                            break
                    if it["tag"] == "RESP":
                        re = c
                if not ok or c != HMOVE_START:
                    continue
                key = None if re <= 22 else re
                found.setdefault(key, lst)
    return found


def covers(e):
    c = coarse(e)
    return {(c - n) % 160 for n in range(16)}


def pick_variants():
    """The fewest variants whose RESP1 cycles (and late HMOVEs of 0-15
    clocks left) reach every colour clock: each reaches 16 clocks ending at
    its coarse position, so an interval cover on a circle of 160, tried
    from every start."""
    found = schedules()
    co = {}
    for k in found:                       # one variant per coarse clock
        co.setdefault(coarse(k) % 160, k)
    best = None
    for c0 in co:
        chosen, end, ok = [c0], c0, True
        while (end - c0) % 160 < 160 - 16:       # c0 covers c0-15..c0
            p = (end + 1) % 160                  # the first clock not yet reached
            cand = [c for c in co if 0 <= (c - p) % 160 <= 15]
            if not cand:
                ok = False
                break
            nxt = max(cand, key=lambda c: (c - p) % 160)
            if (nxt - c0) % 160 <= (end - c0) % 160:
                ok = False
                break
            chosen.append(nxt)
            end = nxt
        if ok and (best is None or len(chosen) < len(best)):
            best = chosen
    if best is None:
        raise SystemExit("mkfield: the variants cannot reach every clock")
    ks = sorted((co[c] for c in best), key=lambda k: -1 if k is None else k)
    return [(k, found[k]) for k in ks]


def kernel_asm():
    L = ["; GENERATED by tools/a26/mkfield.py -- do not edit.",
         "; Comments: the cycle each instruction starts on (after the line's WSYNC)."]

    # ---- SEAMA: seam row 1's line A, then the variant
    a_end, a = check(line_a_body(), 0, 0, "SEAMA")
    _, a = check(line_a_body([ins("jmp     (VARPTR)", 5, 3)]), 0, 1, "SEAMA")
    assert a_end + 1 + 5 <= WSYNC_LAST, a_end
    L += ["SEAMA:", "        sta     WSYNC"] + a

    # ---- the variants: line B, RESP1, the late HMOVE, then seam row 2
    for k, (e, lst) in enumerate(VARS):
        _, b = check(lst, 0, 0, "VAR%d" % k)
        L += ["VAR%d:" % k, "        sta     WSYNC"] + b
        L += ["        %-26s; %d (written on %d: late)" % ("sta     HMOVE", HMOVE_START, HMOVE_START + 2),
              "        %-26s; %d" % ("jmp     SEAM2", HMOVE_START + 3)]

    # ---- SEAM2: line A from cycle 2 (the variant's jmp ends 3 cycles past
    # its HMOVE), no WSYNC; then line B
    s2 = HMOVE_START + 3 + 3 - 76
    end, a = check(line_a_body([ins("ldx     JOBI", 3, 2)]), s2, 1, "SEAM2A")
    assert end <= WSYNC_LAST, ("SEAM2A", end)
    end, b = check(line_b_seam2(), 0, 0, "SEAM2B")
    assert end <= WSYNC_LAST
    L += ["SEAM2:"] + a + ["        sta     WSYNC"] + b
    # ---- SEAM3, falling into ROW
    end, a = check(line_a_body([ins("ldx     JOBI", 3, 2)]), 0, 1, "SEAM3A")
    assert end <= WSYNC_LAST, ("SEAM3A", end)
    end, b = check(line_b_seam3(), 0, 0, "SEAM3B")
    assert end <= WSYNC_LAST, ("SEAM3B", end)
    L += ["SEAM3:", "        sta     WSYNC"] + a + ["        sta     WSYNC"] + b

    # ---- the row loop
    end, a = check(line_a_body(), 0, 1, "ROWA")
    assert end <= WSYNC_LAST
    lb = line_b_normal()
    endb, b = check(lb, 0, 0, "ROWB")
    assert endb <= WSYNC_LAST                      # bne taken: ROW's WSYNC
    # fall-through: (bne not taken is 2) cpy #FROWS / beq FEND / jmp SEAMA
    assert endb - 1 + 2 + 2 + 3 <= WSYNC_LAST
    L += ["ROW:", "        sta     WSYNC"] + a + ["        sta     WSYNC"] + b
    # (a page crossing costs bne one cycle: line B ends 1 later, still in time)
    assert endb + 1 <= WSYNC_LAST
    L += ["        cpy     #FROWS", "        beq     FEND", "        jmp     SEAMA"]
    return "\n".join(L) + "\n"


def xtab():
    """For a colour clock t (player 1's left edge): the variant k with
    coarse(k) - t in 0..15, and HMP1 = (n << 4) ^ $80 for n clocks left.
    A clock no variant reaches gets the nearest one that is (CLKMAX)."""
    def reach(t):
        for k, (e, _) in enumerate(VARS):
            n = (coarse(e) - t) % 160
            if n <= 15:
                return k, ((n << 4) ^ 0x80) & 0xFF
        return None
    vk, hm = [], []
    for t in range(160):
        r = reach(t)
        if r is None:
            best = min((abs(u - t), u) for u in range(160) if reach(u))[1]
            r = reach(best)
            print("mkfield: clock %d drawn at %d" % (t, best))
        vk.append(r[0])
        hm.append(r[1])
    return vk, hm


# ------------------------------------------------------------------ shapes
# Player 0 (the shooter): 8 pixels wide, 3 rows (6 lines), single width.
# Rows: the barrel, the turret, the tracks; by angle bucket, mirrored by REFP0.
P0SHAPES = [
    [0b00000111, 0b00111110, 0b01111110],   # 0: barrel right, low
    [0b00000110, 0b00111100, 0b01111110],   # 1: barrel up-right
    [0b00011000, 0b00111100, 0b01111110],   # 2: barrel up
    # 3: a fireball (FSETUP's SHOTS: double or quad width, 12 rows)
    [0x18, 0x3C, 0x7E, 0x7E, 0xFF, 0xFF, 0xFF, 0xFF, 0x7E, 0x7E, 0x3C, 0x18],
]
P0H = len(P0SHAPES[0])
PAD = FROWS + 2


def p0_asm():
    """Each shape padded with zeros so a pointer (shape - top + 1) reads 0
    on every row the tank is not on: one zero run between two shapes is the
    first's tail and the second's head."""
    L = ["; GENERATED by tools/a26/mkfield.py -- do not edit.",
         "P0H     EQU     %d" % P0H, "P0PAD   EQU     %d" % PAD, "P0SHP:"]
    zeros = ["        db      " + ",".join(["0"] * 16)] * (PAD // 16)
    zeros += ["        db      " + ",".join(["0"] * (PAD % 16))] if PAD % 16 else []
    L += zeros
    for k, s in enumerate(P0SHAPES):
        L.append("P0S%d:" % k)
        L.append("        db      " + ",".join("$%02X" % b for b in s))
        L += zeros
    L.append("P0SL:   db      " + ",".join("P0S%d&$FF" % k for k in range(len(P0SHAPES))))
    L.append("P0SHI:  db      " + ",".join("P0S%d>>8" % k for k in range(len(P0SHAPES))))
    return "\n".join(L) + "\n"


# Player 1's nibble shapes (4 pixels, drawn double width): by facing.
P1SHAPES = [
    [0b0011, 0b0110, 0b1111],    # right
    [0b0100, 0b0110, 0b1111],    # up
    [0b1100, 0b0110, 0b1111],    # left
]
P1H = 3


VARS = []


def main():
    global VARS
    VARS = pick_variants()
    print("mkfield: %d variants, RESP1 on %s" % (len(VARS), [e for e, _ in VARS]))
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    open(os.path.join(out, "kernel.inc"), "w").write(kernel_asm())
    open(os.path.join(out, "p0shape.inc"), "w").write(p0_asm())
    vk, hm = xtab()
    # a tank stands on a column: its clock is 4x - 2 kept in 0-151 (the
    # terrain bank's CLOCK), so the tables go by column
    clk = [min(max(4 * x - 2, 0), 151) for x in range(40)]
    L = ["; GENERATED by tools/a26/mkfield.py -- do not edit.",
         "; a tank's column -> player 1's seam variant (VARL/VARH index) and HMP1"]
    for name, data in (("XVK", [vk[c] for c in clk]), ("XHM", [hm[c] for c in clk])):
        L.append("%s:" % name)
        for i in range(0, 40, 20):
            L.append("        db      " + ",".join("$%02X" % v for v in data[i:i + 20]))
    L.append("; the variants' addresses (fieldsyms.inc: from the field bank's listing)")
    L.append("VARL:   db      " + ",".join("VAR%d&$FF" % k for k in range(len(VARS))))
    L.append("VARH:   db      " + ",".join("VAR%d>>8" % k for k in range(len(VARS))))
    open(os.path.join(out, "xtab.inc"), "w").write("\n".join(L) + "\n")
    open(os.path.join(out, "varnames.txt"), "w").write(",".join("VAR%d" % k for k in range(len(VARS))))


if __name__ == "__main__":
    main()
