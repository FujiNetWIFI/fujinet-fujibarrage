#!/usr/bin/env python3
"""pack.py -- a IIgs program (BARRGS, MENUGS) from the link's three files
(src/apple2gs/barrgs.cfg), each packed with ZX0 (z88dk's zx0, version 1's format):

    tools/apple2gs/pack.py OUT BIN MEN ENG

OUT is three words, where in it each piece begins, then the pieces: MEN
(for bank 1's $0800), ENG (bank 1's $A000), BIN (bank 0's $0803). The
loader (tools/a2loader/loader.s) unpacks them.
"""
import os
import subprocess
import sys

ROOM = 0xBE00 - 0x4000          # what the loader reads it into


def unzx0(data):
    """what the loader does, to check a piece"""
    out, pos, bits, left, last = bytearray(), 0, 0, 0, 1
    back = [None]

    def byte():
        nonlocal pos
        pos += 1
        return data[pos - 1]

    def bit():
        nonlocal bits, left
        if back[0] is not None:
            val, back[0] = back[0], None
            return val
        if not left:
            bits, left = byte(), 8
        left -= 1
        return bits >> left & 1

    def gamma():
        val = 1
        while not bit():
            val = val << 1 | bit()
        return val

    def copy(count):
        for _ in range(count):
            out.append(out[-last])
    literal = True
    while True:
        if literal:
            for _ in range(gamma()):
                out.append(byte())
            if not bit():
                copy(gamma())
                literal = not bit()
                if literal:
                    continue
        high = gamma()
        if high == 256:
            return bytes(out), pos
        low = byte()
        last = high * 128 - (low >> 1)
        back[0] = low & 1
        copy(gamma() + 1)
        literal = not bit()


def main():
    out, main_bin, men, eng = sys.argv[1:5]
    pieces = []
    for name in (men, eng, main_bin):
        packed = name + ".zx0"
        subprocess.run(["z88dk-zx0", "-f", name, packed], check=True, stdout=subprocess.DEVNULL)
        raw, data = open(name, "rb").read(), open(packed, "rb").read()
        os.remove(packed)
        if unzx0(data) != (raw, len(data)):
            raise SystemExit("pack: %s does not unpack" % name)
        print("  %s: %d bytes, %d packed" % (os.path.basename(name), len(raw), len(data)))
        pieces.append(data)
    at, head = 6, b""
    for data in pieces:
        head += at.to_bytes(2, "little")
        at += len(data)
    if at > ROOM:
        raise SystemExit("pack: %d bytes, the loader has room for %d" % (at, ROOM))
    with open(out, "wb") as dest:
        dest.write(head + b"".join(pieces))
    print("  %s: %d bytes" % (out, at))


if __name__ == "__main__":
    main()
