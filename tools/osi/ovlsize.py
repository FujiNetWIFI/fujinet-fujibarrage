#!/usr/bin/env python3
"""ovlsize.py -- where the overlays' window goes (tools/osi/build.sh).

    ovlsize.py MAP                  prints the window's start: the larger
                                    overlay's pages under the C stack
    ovlsize.py MAP --check START    fails if the resident part (its last
                                    BSS) runs into the window, and prints
                                    the room left

MAP is ld65's map of src/osic1p/barrage.cfg.
"""
import sys

STACK_TOP = 0x7F00              # __HIMEM__ - __STACKSIZE__
OVERLAYS = {"ROOM": ("OVRCODE", "OVRRODATA"), "FIELD": ("OVFCODE", "OVFRODATA")}
RESIDENT_LAST = ("BSSEND", "PMGFREE", "HIGH", "BSS2", "MIDBSS", "BSS")


def segments(path):
    segs, inside = {}, False
    for line in open(path):
        if line.startswith("Segment list"):
            inside = True
            continue
        if inside:
            words = line.split()
            if not words:
                if segs:
                    break
                continue
            if len(words) == 5 and all(char in "0123456789ABCDEF" for char in words[1]):
                segs[words[0]] = (int(words[1], 16), int(words[2], 16), int(words[3], 16))
    return segs


def main():
    if len(sys.argv) not in (2, 4):
        sys.exit(__doc__)
    segs = segments(sys.argv[1])
    sizes = {name: sum(segs.get(seg, (0, 0, 0))[2] for seg in parts) for name, parts in OVERLAYS.items()}
    pages = (max(sizes.values()) + 255) // 256
    start = STACK_TOP - pages * 256
    if len(sys.argv) == 2:
        print("0x%04X" % start)
        return
    want = int(sys.argv[3], 16)
    end = max(segs[seg][1] + 1 for seg in RESIDENT_LAST if seg in segs)
    print("  resident ends $%04X, window $%04X-$%04X (ROOM %d, FIELD %d bytes): %d bytes free"
          % (end, want, STACK_TOP - 1, sizes["ROOM"], sizes["FIELD"], want - end))
    if end > want:
        sys.exit("ovlsize.py: the resident part runs %d bytes into the window" % (end - want))


if __name__ == "__main__":
    main()
