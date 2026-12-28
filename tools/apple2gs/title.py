"""title.py -- the Apple IIgs's title: the PC's VGA picture
(tools/msdos/mktitle_dos.py) in 16 palettes of 16. Each line has one, by
its height, neighbours taking turns where they meet; each palette is
fitted to the colours of its lines."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.join(HERE, "..", "msdos"), HERE]
import mktitle_dos as vga       # noqa: E402
import art                      # noqa: E402

vga.HINT = "ESC: QUIT"


def dist(a, b):
    a, b = art.rgb8(a), art.rgb8(b)
    return 3 * (a[0] - b[0]) ** 2 + 5 * (a[1] - b[1]) ** 2 + 2 * (a[2] - b[2]) ** 2


def fit(count, keep):
    """16 of the colours: what's kept, then each that saves the most error"""
    cols = list(count)
    pal = list(keep)
    best = {c: min(dist(c, p) for p in pal) for c in cols}
    while len(pal) < 16 and any(best.values()):
        gain = lambda n: sum(count[c] * max(0, best[c] - dist(c, n)) for c in cols if best[c])
        n = max(cols, key=gain)
        pal.append(n)
        for c in cols:
            best[c] = min(best[c], dist(c, n))
    return pal + [0] * (16 - len(pal))


def picture():
    cv, pal = vga.title_vga()
    pal = [art.rgb(*c) for c in pal]
    turn = [0.0, 0.5, 0.25, 0.75]
    scb = [min(15, int(y * 15 / 199 + turn[y & 3])) for y in range(200)]
    rows = [[pal[c] for c in cv.px[y]] for y in range(200)]
    pals = []
    for p in range(16):
        n = {}
        for y in range(200):
            if scb[y] == p:
                for c in rows[y]:
                    n[c] = n.get(c, 0) + 1
        pals.append(fit(n, [0, 0xFFF]))
    px = []
    for y in range(200):
        near = {c: min(range(16), key=lambda i: dist(c, pals[scb[y]][i])) for c in set(rows[y])}
        px.append([near[c] for c in rows[y]])
    return px, scb, pals
