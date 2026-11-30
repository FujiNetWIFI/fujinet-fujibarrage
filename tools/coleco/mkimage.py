#!/usr/bin/env python3
"""mkimage.py PREFIX OUT -- the cartridge image from z80asm's -split-bin output.

PREFIX_<section>.bin: code_fixed (8000h-BFFFh), code_p0 (C000h-DFFFh, the window's own
page), rodata_user (E000h-F7FFh), code_p1 .. code_pN (an 8K page each). The image
(APPBANK, fujinet-firmware pico/coleco) is the 32K window, then page 1, page 2, ...: a
64K or 128K image would look like a MegaCart to firmware without APPBANK, so a blank page is
added to those.

Checks: the 55 AA header, no section past its end, the mailbox (F800h up) clear but for
the "FUJI" claim this stamps at image offset 7CFCh.
"""
import os
import sys

PAGE = 0x2000
CLAIM_OFF = 0x7CFC
CLAIM = b"FUJI"
SECT = [("code_fixed", 0x0000, 0x4000), ("code_p0", 0x4000, 0x2000), ("rodata_user", 0x6000, 0x1800)]


def main():
    prefix, out = sys.argv[1:3]
    window = bytearray(0x8000)
    for name, off, size in SECT:
        path = "%s_%s.bin" % (prefix, name)
        if not os.path.exists(path):
            continue
        data = open(path, "rb").read()
        if len(data) > size:
            sys.exit("mkimage: %s is %d bytes, over its %d" % (name, len(data), size))
        window[off:off + len(data)] = data
    if window[0:2] != b"\x55\xAA":
        sys.exit("mkimage: no 55 AA header")
    bad = [o for o in range(0x7800, 0x8000) if window[o]]
    if bad:
        sys.exit("mkimage: the mailbox pages hold data at %s" % ", ".join("%04XH" % (o + 0x8000) for o in bad[:8]))
    window[CLAIM_OFF:CLAIM_OFF + 4] = CLAIM
    image = bytes(window)
    n = 1
    while os.path.exists("%s_code_p%d.bin" % (prefix, n)):
        data = open("%s_code_p%d.bin" % (prefix, n), "rb").read()
        if len(data) > PAGE:
            sys.exit("mkimage: page %d is %d bytes, over 8K" % (n, len(data)))
        image += data + bytes(PAGE - len(data))
        n += 1
    if len(image) == 0x20000:
        sys.exit("mkimage: exactly 128K looks like a MegaCart to firmware without APPBANK: use 11 pages or fewer")
    if len(image) == 0x10000:
        image += bytes(PAGE)
    if len(image) > 0x20000:
        sys.exit("mkimage: %d bytes, over the cart's 128K" % len(image))
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    open(out, "wb").write(image)
    used = {name: (os.path.getsize("%s_%s.bin" % (prefix, name)) if os.path.exists("%s_%s.bin" % (prefix, name)) else 0)
            for name, _, _ in SECT}
    print("mkimage: %s, %d bytes (%d pages); fixed %d/16384, p0 %d/8192, rodata %d/6144" %
          (out, len(image), (len(image) - 0x8000) // PAGE + 1, used["code_fixed"], used["code_p0"], used["rodata_user"]))


if __name__ == "__main__":
    main()
