#!/usr/bin/env python3
"""mkdisk.py -- FujiBarrage's .65d disk for the Challenger 1P (FujiBlast's
tools/osi/mkdisk.py, with overlays).

    mkdisk.py BOOT.BIN B24.BIN B48.BIN OUT.65d [--load ADDR]

Track 0 is BOOT.BIN (boot.s, which the ROM loads at $0E00); the 24x24 program
follows from track 1 and the 48x12 one after it, each its resident part
(B24.BIN) then its overlays (B24.BIN.room, B24.BIN.field), in OS-65D sectors
of up to 8 pages a track. The loader's "FN65" block is filled in with where
each resident part goes and starts: boot.s picks the one the card's saved
layout names. Each resident part's "OVLT" table (src/osic1p/ovl.s) gets the
track the boot leaves the head on and where its overlays lie. The card
plays up to 80 tracks (a stock 5.25-inch OS-65D disk has 40).

A .65d holds the bytes the 610's ACIA reads of each track, 2304 to a track, from
the index on, with no gaps (see pico/osic1p/tools/mk65d.py in fujinet-firmware,
which this takes the format from).
"""
import argparse
import sys

TRACK = 2304
PAGE = 256
SECTOR_PAGES = 8
BOOT_AT = 0x0E00
MAX_TRACKS = 80


def bcd(value):
    return (value // 10) << 4 | value % 10


def sector_track(track, data):
    """An OS-65D track: header, then sector 1 holding data (whole pages)."""
    pages = len(data) // PAGE
    body = bytes([0x43, 0x57, bcd(track), 0x58, 0x76, 0x01, pages]) + data + b"\x47\x53"
    return body + bytes(TRACK - len(body))


def pad(program):
    pages = (len(program) + PAGE - 1) // PAGE
    return program + bytes(pages * PAGE - len(program)), pages


def tracks_of(data):
    """a file's pages, cut into tracks of SECTOR_PAGES"""
    data, pages = pad(data)
    chunk = SECTOR_PAGES * PAGE
    return [data[offset:offset + chunk] for offset in range(0, len(data), chunk)], pages


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("boot")
    parser.add_argument("prog24")
    parser.add_argument("prog48")
    parser.add_argument("out")
    parser.add_argument("--load", type=lambda text: int(text, 0), default=0x1000)
    args = parser.parse_args()

    loader = bytearray(open(args.boot, "rb").read())
    info = loader.find(b"FN65")
    if info < 0:
        sys.exit("mkdisk: the loader has no FN65 block")

    image_tracks = []
    pos = info + 4
    report = []
    for path in (args.prog24, args.prog48):
        program = bytearray(open(path, "rb").read())
        ovl_room = open(path + ".room", "rb").read()
        ovl_field = open(path + ".field", "rb").read()
        res, pages = tracks_of(bytes(program))
        if pages > 255 or args.load + pages * PAGE > 0x8000:
            sys.exit("mkdisk: %s doesn't fit at %04X" % (path, args.load))
        first = len(image_tracks) + 1
        room, room_pages = tracks_of(ovl_room)
        field, field_pages = tracks_of(ovl_field)
        room_at = first + len(res)
        field_at = room_at + len(room)
        # the program's overlay table (src/osic1p/ovl.s): the head's track
        # after the boot, then each overlay's first track and pages
        table = program.find(b"OVLT")
        if table < 0:
            sys.exit("mkdisk: %s has no OVLT table" % path)
        program[table + 4:table + 9] = bytes([first + len(res) - 1, room_at, room_pages,
                                              field_at, field_pages])
        res, pages = tracks_of(bytes(program))
        loader[pos:pos + 2] = args.load.to_bytes(2, "little")
        loader[pos + 2:pos + 4] = args.load.to_bytes(2, "little")
        loader[pos + 4] = pages
        loader[pos + 5] = first
        pos += 6
        image_tracks += res + room + field
        report.append("%s: tracks %d-%d (ROOM from %d, FIELD from %d)"
                      % (path, first, len(image_tracks), room_at, field_at))

    boot_pages = (len(loader) + PAGE - 1) // PAGE
    track0 = bytes([BOOT_AT >> 8, BOOT_AT & 0xFF, boot_pages]) + bytes(loader)
    image = track0 + bytes(TRACK - len(track0))
    for number, data in enumerate(image_tracks, start=1):
        image += sector_track(number, data)
    tracks = len(image) // TRACK
    if tracks > MAX_TRACKS:
        sys.exit("mkdisk: %d tracks, the card takes %d" % (tracks, MAX_TRACKS))
    open(args.out, "wb").write(image)
    print("mkdisk: %s: %d tracks" % (args.out, tracks))
    for line in report:
        print("  " + line)


if __name__ == "__main__":
    main()
