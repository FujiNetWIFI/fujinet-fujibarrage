#!/usr/bin/env python3
"""pfmodel.py -- the 2600 client's planes, as a model the tools share.

The field is 40x80: column x is one playfield bit, row y is byte y of the
register's plane (MT0-MT5 = PF0L PF1L PF2L PF0R PF1R PF2R). Planes 0 and 3
use only their high nibble for the playfield; their low nibble is player 1's
sprite plane (even frames: plane 0, odd: plane 3), 4 pixels drawn double width.

Player 1's jobs (the tanks other than the shooter) live in two lists, one a
frame parity; a job after the first needs a 3-row seam above it, clear of the
tank before it in its list.
"""
FW, FH = 40, 80
P1H = 3                 # a tank's rows
SEAMH = 3
JLIST = 8               # the odd frames' list starts at job 8
JB = 102                # the job tables' first plane byte
HUDROW = 14


def col_bit(x):
    """column x -> (plane, mask)"""
    half, c = divmod(x, 20)
    if c < 4:
        return 3 * half, 1 << (4 + c)
    if c < 12:
        return 3 * half + 1, 1 << (7 - (c - 4))
    return 3 * half + 2, 1 << (c - 12)


def field_planes(px):
    """px: FW*FH bytes, non-zero = dirt -> 768 plane bytes"""
    pl = bytearray(768)
    for x in range(FW):
        p, m = col_bit(x)
        for y in range(FH):
            if px[y * FW + x]:
                pl[p * 128 + y] |= m
    return pl


def planes_field(pl):
    """the inverse: 768 plane bytes -> FW*FH bytes (1 = dirt)"""
    px = bytearray(FW * FH)
    for x in range(FW):
        p, m = col_bit(x)
        for y in range(FH):
            px[y * FW + x] = 1 if pl[p * 128 + y] & m else 0
    return px


def p1_clock(x):
    """a tank at field column x: player 1's left colour clock (8 wide)"""
    return min(max(4 * x - 2, 0), 151)


def p0_cells(t):
    """the shooter: (clock, top row, shape bucket, REFP0)"""
    a = t["angle"]
    ref = 8 if a > 90 else 0
    a = 180 - a if a > 90 else a
    sh = 0 if a < 30 else (1 if a < 70 else 2)
    return p1_clock(t["x"]), max(t["y"] - P1H, 0), sh, ref


P1SHAPES = [[0b0011, 0b0110, 0b1111],     # facing right
            [0b0100, 0b0110, 0b1111],     # up
            [0b1100, 0b0110, 0b1111]]     # left


def p1_shape(angle):
    return 0 if angle < 60 else (2 if angle > 120 else 1)


def _fits(lst, t):
    """where t goes in the top-sorted list, or None"""
    i = 0
    while i < len(lst) and lst[i]["top"] < t["top"]:
        i += 1
    if i > 0 and t["top"] - SEAMH < lst[i - 1]["top"] + P1H:
        return None
    if i < len(lst) and lst[i]["top"] - SEAMH < t["top"] + P1H:
        return None
    if len(lst) >= JLIST - 1:
        return None
    return i


def build_jobs(tanks):
    """tanks (on, not the shooter) -> [list A, list B]: every tank in at
    least one; one that collides with nothing in the other list is in both
    (so only tanks that share rows alternate frames)."""
    for t in tanks:
        t["top"] = max(t["y"] - P1H, 0)
        t["clk"] = p1_clock(t["x"])
    lists = [[], []]
    dropped = []
    for t in sorted(tanks, key=lambda t: t["top"]):
        for lst in lists:
            i = _fits(lst, t)
            if i is not None:
                lst.insert(i, t)
                break
        else:
            dropped.append(t)
    for a, b in ((0, 1), (1, 0)):
        for t in list(lists[a]):
            if t in lists[b]:
                continue
            i = _fits(lists[b], t)
            if i is not None:
                lists[b].insert(i, t)
    if dropped:
        print("pfmodel: %d tank(s) fit no list: %s" % (len(dropped), [t["seat"] for t in dropped]))
    return lists


def put_marks(pl, tanks):
    """every tank but the shooter also as a mark in the playfield, the
    terrain's colour: column x, its lower two rows (under player 1's sprite,
    which covers it). A tank that shares its rows with two others gets no
    sprite on some frames: the mark keeps it on the field."""
    for t in tanks:
        p, m = col_bit(t["x"])
        top = max(t["y"] - P1H, 0)
        for y in (top + 1, top + 2):
            if 0 <= y < FH:
                pl[p * 128 + y] |= m


def put_jobs(pl, lists, colours, var_addr, vk=None, hm=None):
    """the lists' nibble rows and job tables into the planes. vk/hm: the
    variant index and HMP1 a colour clock needs (mkfield.xtab())."""
    if vk is None:
        import mkfield
        vk, hm = mkfield.xtab()
    for y in range(FH):                  # clear player 1's nibbles
        pl[0 * 128 + y] &= 0xF0
        pl[3 * 128 + y] &= 0xF0
    for li, lst in enumerate(lists):
        nib = 0 if li == 0 else 3
        base = li * JLIST
        for k in range(JLIST):           # every row "past the end"
            pl[1 * 128 + JB + base + k] = FH
        for j, t in enumerate(lst):
            for r in range(P1H):
                pl[nib * 128 + t["top"] + r] |= P1SHAPES[p1_shape(t["angle"])][r]
            pl[2 * 128 + JB + base + j] = colours[t["seat"]]
            if j == 0:
                pl[1 * 128 + 118 + li] = t["clk"]
                continue
            c = t["clk"] if len(vk) == 160 else t["x"]
            v = var_addr[vk[c]]
            pl[1 * 128 + JB + base + j] = t["top"] - SEAMH
            pl[3 * 128 + JB + base + j] = hm[c]
            pl[4 * 128 + JB + base + j] = v & 0xFF
            pl[5 * 128 + JB + base + j] = v >> 8
