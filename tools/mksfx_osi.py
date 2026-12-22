#!/usr/bin/env python3
"""mksfx_osi.py -- the Challenger 1P's sound data, for the 630 board's one
tone (src/osic1p/snd.s): the effects (the Intellivision's src/intv/sfx.asm,
heard and approved, through tools/mksfx_coco.py's reading of it) and the
tunes (music/*.txt through tools/mus.py and the Intellivision's voicing,
tools/mkmus_intv.py: the first channel, the melody).

    mksfx_osi.py OUT.s NAME=music/x.txt ...

A step is two bytes: its jiffies (1-127; bit 7 noise: the divisor stirred
each jiffy), then the 630's divisor (its square wave is 49152 Hz over it;
0 a rest). A 0 ends an effect or a tune; $FF, then an address, jumps (a
tune's loop). The 630 has no volume: an effect's envelope (its volume from
15 falling) is the step heard until it would be quiet (QUIET), the rest of
it a rest; a step at volume 0 is a rest.

Where they go: the UI's cues (sx_ui: the menus' and the turn's) stay in
memory (RODATA); the field's (sx_cues, sx_booms) are the FIELD overlay's,
the tunes the ROOM overlay's (src/osic1p/ovl.s): each plays only where its
code is.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import mksfx_coco as coco  # noqa: E402

CLOCK = 49152.0
QUIET = 5                       # an envelope's volume below which it is a rest
NOISE = 0x80


def divisor(freq, noise=False):
    """the 630's divisor for hz (raised an octave at a time if it is too low)"""
    if freq <= 0:
        return 0
    while CLOCK / freq > 255:
        freq *= 2
    return max(2, min(255, round(CLOCK / freq)))


def units(machine, freq, noise=False):
    return divisor(freq, noise)


coco.units = units              # (mksfx_coco's effect() calls it)


def steps_of(coco_bytes):
    """mksfx_coco's effect bytes (jiffies, volume | flags, pitch high, low[,
    the envelope's fall a jiffy (8.8)]) as the 630's steps"""
    out, pos = [], 0
    raw = coco_bytes
    while raw[pos]:
        jif, flags, div = raw[pos], raw[pos + 1], raw[pos + 2] << 8 | raw[pos + 3]
        pos += 4
        noise = NOISE if flags & 0x10 else 0
        if flags & 0x20:
            fall = raw[pos] << 8 | raw[pos + 1]
            pos += 2
            heard = jif if not fall else min(jif, max(1, (15 - QUIET) * 256 // fall))
            out += split(heard, noise, div)
            if jif > heard:
                out += split(jif - heard, 0, 0)
        else:
            out += split(jif, noise, div if flags & 15 else 0)
    return out + [0]


def split(jif, noise, div):
    out = []
    while jif > 0:
        part = min(jif, 127)
        out += [part | noise, div]
        jif -= part
    return out


def byte_lines(label, data):
    lines = [label + ":"]
    for pos in range(0, len(data), 16):
        lines.append("        .byte " + ", ".join("$%02X" % val for val in data[pos:pos + 16]))
    return lines


def effects(lines):
    tabs = coco.tables(os.path.join(HERE, "..", "src", "intv", "sfx.asm"))
    ui_words = [word.strip() for word in tabs["sx_ui"]]
    field = set()
    for tab in ("sx_cues", "sx_booms"):
        field |= {word.strip() for word in tabs[tab]} - {"0"}
    used_ui = set(ui_words) - {"0"}
    total = 0
    lines += ['', '.segment "RODATA"', '; the UI\'s cues: in memory always']
    for name in sorted(used_ui):
        data = steps_of(coco.effect("osi", tabs[name]))
        total += len(data)
        lines += byte_lines("fx_" + name, data)
    lines += ["_sx_ui:", "        .word " + ", ".join("fx_" + word if word != "0" else "0" for word in ui_words)]
    lines += ['', '.segment "OVFRODATA"', "; the field's: the FIELD overlay's"]
    for name in sorted(field - used_ui):
        data = steps_of(coco.effect("osi", tabs[name]))
        total += len(data)
        lines += byte_lines("fx_" + name, data)
    # a cue's body (the first of each pair; with one voice the low end goes)
    for tab in ("sx_cues", "sx_booms"):
        words = [word.strip() for word in tabs[tab]][0::2]
        lines += ["_%s:" % tab, "        .word " + ", ".join("fx_" + word if word != "0" else "0" for word in words)]
    return total


def tunes(lines, specs):
    import mus
    import mkmus_intv as mmi
    lines += ['', '.segment "OVRRODATA"', "; the tunes: the ROOM overlay's"]
    total = 0
    for name, src in specs:
        song = mus.parse(src)
        starts, data = [], []
        for pat in song.order:
            starts.append(len(data))
            run = None
            for event in mus.frames(song, pat, 1):
                freq, vol, noise_n = mmi.voice(event, 0)
                if noise_n:
                    step = (NOISE, divisor(coco.noise_hz(noise_n), True))
                elif freq is None or not vol:
                    step = (0, 0)
                else:
                    step = (0, divisor(freq))
                if run and run[0] == step and run[1] < 127:
                    run[1] += 1
                else:
                    if run:
                        data += [run[1] | run[0][0], run[0][1]]
                    run = [step, 1]
            if run:
                data += [run[1] | run[0][0], run[0][1]]
        label = "_t_%s1" % name
        lines += byte_lines(label, data)
        if song.loop is None:
            lines.append("        .byte 0")
            total += len(data) + 1
        else:
            lines.append("        .byte $FF")
            lines.append("        .word %s + %d" % (label, starts[song.loop]))
            total += len(data) + 3
        lines.append("_t_%s2 = %s" % (name, label))      # (one voice: the second is the first)
    return total


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    out = sys.argv[1]
    specs = [arg.split("=", 1) for arg in sys.argv[2:]]
    lines = ["; GENERATED by tools/mksfx_osi.py from src/intv/sfx.asm and music/: edit those, not this.",
             "        .export _sx_ui, _sx_cues, _sx_booms"]
    lines.append("        .export " + ", ".join("_t_%s1, _t_%s2" % (name, name) for name, _src in specs))
    total = effects(lines)
    tune_bytes = tunes(lines, specs)
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    open(out, "w").write("\n".join(lines) + "\n")
    print("%s: effects %d bytes, tunes %d bytes" % (out, total, tune_bytes))


if __name__ == "__main__":
    main()
