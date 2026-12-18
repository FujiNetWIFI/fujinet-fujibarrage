#!/usr/bin/env python3
"""mktap.py -- FujiBlast's ZX Spectrum tape (src/zxspectrum/zxboot.asm):

  1. a BASIC loader, 10 CLEAR VAL "start-1": LOAD ""CODE: RANDOMIZE USR VAL "start"
  2. the program: PROG.bin from START, with the NIRVANA+ engine (PROG_NIRVANAP.bin,
     at its own address) in the same block, the gap between them zeros
  3. each FAR page (PROG_FARA.bin, PROG_FARB.bin, ...: code at 1000h), a 4K
     data block the program loads itself and copies into the card's RAM

    mktap.py BINDIR PROG OUT.tap [--start 0x6000] [--name BARRAGE] [--pages FARA,FARB]

It fails if the program runs into the engine or a FAR page is over 4K.
"""
import argparse
import os
import sys

FAR_SIZE = 0x1000


def block(flag, data):
    body = bytes([flag]) + data
    check = 0
    for byte in body:
        check ^= byte
    return len(body + bytes([check])).to_bytes(2, "little") + body + bytes([check])


def header(kind, name, length, param1, param2):
    return bytes([kind]) + name.ljust(10)[:10].encode() + length.to_bytes(2, "little") \
        + param1.to_bytes(2, "little") + param2.to_bytes(2, "little")


def number(value):
    """A literal as BASIC keeps it: its digits, then 0E and the 5-byte small integer."""
    return str(value).encode() + bytes([0x0E, 0, 0]) + value.to_bytes(2, "little") + b"\0"


def loader(start):
    clear, load, quote, code_kw, rand, usr = 0xFD, 0xEF, 0x22, 0xAF, 0xF9, 0xC0
    line = bytes([clear]) + number(start - 1) + b":" + bytes([load, quote, quote, code_kw]) \
        + b":" + bytes([rand, usr]) + number(start) + b"\r"
    return (10).to_bytes(2, "big") + len(line).to_bytes(2, "little") + line


def symbol(path, name):
    """a symbol's value from the map beside the binaries, or None"""
    for line in open(path):
        f = line.split()
        if f and f[0] == name and len(f) > 2 and f[2].startswith("$"):
            return int(f[2][1:], 16)
    return None


def engine_org(path):
    """The engine's address: from the map beside the binaries (org_nirvanap)."""
    for line in open(path):
        if line.startswith("org_nirvanap "):
            return int(line.split("$")[1].split()[0], 16)
    sys.exit("mktap.py: no org_nirvanap in %s" % path)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("bindir")
    ap.add_argument("prog")
    ap.add_argument("out")
    ap.add_argument("--start", type=lambda t: int(t, 0), default=0x6000)
    ap.add_argument("--name", default="BARRAGE")
    ap.add_argument("--pages", default="")
    a = ap.parse_args()
    base = os.path.join(a.bindir, a.prog)
    code = open(base + ".bin", "rb").read()
    engine = open(base + "_NIRVANAP.bin", "rb").read()
    org = engine_org(base + ".map")
    if a.start + len(code) > org:
        sys.exit("mktap.py: the program (%04X-%04X) runs into the engine at %04X"
                 % (a.start, a.start + len(code) - 1, org))
    gap = symbol(base + ".map", "__NVGAP_tail")
    if gap is not None and gap > 0xFB06:
        sys.exit("mktap.py: the buffers in the engine's gap run to %04X, past FB05" % (gap - 1))
    image = code + bytes(org - a.start - len(code)) + engine
    prog = loader(a.start)
    tap = block(0x00, header(0, a.name, len(prog), 10, len(prog)))
    tap += block(0xFF, prog)
    tap += block(0x00, header(3, a.name, len(image), a.start, 32768))
    tap += block(0xFF, image)
    for name in filter(None, a.pages.split(",")):
        path = "%s_%s.bin" % (base, name)
        page = open(path, "rb").read() if os.path.exists(path) else b""
        if len(page) > FAR_SIZE:
            sys.exit("mktap.py: %s is %d bytes, over 4K" % (path, len(page)))
        tap += block(0xFF, page + bytes(FAR_SIZE - len(page)))
    open(a.out, "wb").write(tap)
    print("mktap.py: %s: program %04X-%04X (%d bytes to the engine at %04X), %d FAR page(s)"
          % (a.out, a.start, a.start + len(code) - 1, org - a.start - len(code), org,
             len(list(filter(None, a.pages.split(","))))))


if __name__ == "__main__":
    main()
