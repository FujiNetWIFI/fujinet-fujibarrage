#!/usr/bin/env python3
"""mksnd.py -- the Apple IIgs's sounds (src/apple2gs/snd.s) for its Ensoniq
chip: the waves, the effects (src/atari/sound.c's list, with more to them),
the tunes (music/*.txt, tools/mus.py).

    tools/apple2gs/mksnd.py OUT.s t_win=music/win.txt ...

A track is a list of steps of three bytes, as snd.s plays them: how many
sixtieths (1-124; KEEP added, the wave isn't begun again), an instrument, a
pitch (freq_lo's and freq_hi's). For a length, 0 ends the track; 125 returns
from a pattern; 126 plays the pattern at the next two bytes; 127 goes on at
them. An instrument is a wave, a volume, what it gains a sixtieth and what
the pitch does (in_*'s tables).

With 32 oscillators the chip makes 26320 samples a second: a wave of 256
bytes sounds at F / 131072 of that, and the noise is read at F / 512 of it.
"""
import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import mus  # noqa: E402

RATE = 894886.25 / 34
SINE, LEAD, BASS, BELL, CHIP, NOISE = range(6)
KEEP = 0x80
END, RET, CALL, JUMP = 0, 125, 126, 127


def wave(parts):
    """256 bytes of these harmonics ((which, how loud), ...); never 0,
    which stops the chip"""
    raw = [sum(amp * math.sin(2 * math.pi * num * idx / 256) for num, amp in parts) for idx in range(256)]
    top = max(map(abs, raw))
    return [max(1, min(255, 128 + round(127 * val / top))) for val in raw]


WAVES = {
    SINE: wave([(1, 1)]),
    LEAD: wave([(1, 1), (2, .45), (3, .3), (4, .12), (5, .1)]),
    BASS: wave([(1, 1), (2, .7), (3, .45), (4, .3), (5, .2), (6, .12)]),
    BELL: wave([(1, 1), (3, .35), (6, .3), (9, .12)]),
    CHIP: wave([(num, 1 / num) for num in range(1, 14, 2)]),    # a robot's square
}


def tone(hertz):
    return round(hertz * 131072 / RATE)


def hiss(hertz):
    """the noise, read at so many samples a second"""
    return round(hertz * 512 / RATE)


def pitch(name):
    return tone(mus.hz(mus.midi(name, name)))


freqs, insts = [], []


def index(table, val, most):
    if val not in table:
        table.append(val)
        if len(table) > most:
            raise SystemExit("mksnd: more than %d of them" % most)
    return table.index(val)


def step(kind, vol, dvol, freq, dfreq, frames, keep=False):
    if not 0 < frames < RET:
        raise SystemExit("mksnd: a step of %d" % frames)
    return [frames | (KEEP if keep else 0), index(insts, (kind, vol, dvol, dfreq), 256),
            index(freqs, max(1, min(65535, freq)), 256)]


def rest(frames):
    return step(SINE, 0, 0, tone(100), 0, frames)


# ---- the effects: two voices each. The Atari's frequencies: 63921 / (2 (N + 1))
def atari(num):
    return tone(63921 / (2 * (num + 1)))


NAUDF = 96                              # the dividers snd_whistle and snd_blip take


def run(kind, vol, fall, dividers, long):
    """the same wave stepping through the Atari's dividers"""
    return [step(kind, max(1, vol - fall * num), 0, atari(val), 0, long, num > 0) for num, val in enumerate(dividers)]


def crackle(vol, pitches):
    return [step(NOISE, vol - 9 * num, -7, hiss(val), 0, 3 + num % 3) for num, val in enumerate(pitches)]


# a blast: a crack, the roar falling away; the ground under it
def boom(vol, top, roar, low, long):
    third = long // 3
    return ([step(NOISE, vol, -4, hiss(top), -30, 6), step(NOISE, vol - 34, -2, hiss(roar), -8, third, True),
             step(NOISE, max(40, vol - 40 - 2 * third), -max(1, (vol - 40 - 2 * third) // (2 * third)), hiss(roar // 2),
                  -2, 2 * third, True)],
            [step(SINE, min(255, vol + 10), -2, tone(low * 2.4), -tone(low * .11), 12),
             step(SINE, max(60, vol - 24), -max(1, (vol - 24) // (long - 4)), tone(low), -tone(low / 260), long - 6, True)])


EFFECTS = [
    # SND_FIRE: the gun's crack, its thump
    ([step(NOISE, 235, -14, hiss(21000), -60, 5), step(NOISE, 150, -12, hiss(9000), -20, 11, True)],
     [step(BASS, 240, -12, tone(170), -tone(8), 9), step(SINE, 130, -14, tone(80), -tone(2), 8, True)]),
    boom(150, 16000, 8500, 90, 18),     # SND_BOOM: a small one (16-18: the bigger)
    boom(255, 14000, 6000, 46, 110),    # SND_NUKE
    # SND_NAPALM: a roar that crackles
    (crackle(150, (17000, 9000, 20000, 7000, 14000, 5600, 11000, 6400, 9000, 5000)),
     [step(NOISE, 90, 2, hiss(2600), 6, 14), step(NOISE, 118, -4, hiss(3000), -6, 26, True)]),
    # SND_LASER: a zap down
    ([step(CHIP, 150, -5, tone(3300), -tone(210), 11), step(CHIP, 95, -9, tone(1000), -tone(60), 9, True)],
     [step(LEAD, 110, -5, tone(3340), -tone(214), 11)]),
    # SND_PLASMA: a warble
    (run(CHIP, 140, 10, (30, 34) * 5, 2), run(SINE, 170, 12, (61, 69) * 5, 2)),
    # SND_DIG: a grind
    ([step(BASS, 190 - 8 * num, 0, atari(val * 2), 0, 3, num > 0) for num, val in enumerate((120, 140, 118, 142, 120, 150, 160))],
     [step(NOISE, 70, -2, hiss(3400), 0, 21)]),
    # SND_ROLL: a rumble along the ground
    ([step(BASS, 150 - 14 * num, 0, atari(val * 2), 0, 4, num > 0) for num, val in enumerate((200, 220, 200, 230, 210))],
     [step(NOISE, 60, -2, hiss(2200), 0, 20)]),
    # SND_DIRT: earth falling
    ([step(NOISE, 130, -3, hiss(6500), -14, 26)], [step(NOISE, 90, -3, hiss(2100), -4, 28)]),
    # SND_SHIELD: glass, up
    ([step(BELL, 170, -9, atari(24), 0, 3), step(BELL, 165, -9, atari(18), 0, 3), step(BELL, 180, -7, atari(12), 0, 24)],
     [rest(3), step(SINE, 90, -4, atari(6), 0, 20)]),
    # SND_DEFLECT: a ricochet
    ([step(BELL, 190, -8, atari(40), tone(60), 5), step(BELL, 170, -8, atari(20), -tone(45), 16, True)],
     [step(CHIP, 60, -5, atari(20), tone(30), 10)]),
    # SND_CHUTE: canvas filling, a slow swing
    ([step(NOISE, 90, -5, hiss(5000), -20, 14)],
     [step(SINE, 90, 0, atari(val), 0, 8, num > 0) for num, val in enumerate((100, 110, 120, 126))]),
    # SND_DEATH: down and out
    ([step(CHIP, 165 - 15 * num, -5, atari(val), -tone(4), long) for num, (val, long) in
      enumerate(((60, 4), (72, 4), (85, 4), (100, 5), (121, 6), (144, 6), (170, 8), (200, 10)))],
     [step(LEAD, 130 - 12 * num, -4, atari(val) // 2, -tone(2), long) for num, (val, long) in
      enumerate(((60, 4), (72, 4), (85, 4), (100, 5), (121, 6), (144, 6), (170, 8), (200, 10)))]),
    # SND_BOUNCE
    ([step(SINE, 200, -24, atari(50), -tone(24), 7)], [step(BASS, 90, -20, atari(100), 0, 4)]),
    # SND_THUNDER: a crack, then it rolls away
    ([step(NOISE, 255, -9, hiss(24000), -90, 8), step(NOISE, 190, -3, hiss(4200), -10, 30, True),
      step(NOISE, 110, -1, hiss(2600), 0, 70, True)],
     [step(SINE, 220, -4, tone(110), -tone(4), 14), step(SINE, 190, -2, tone(44), 0, 40, True),
      step(SINE, 150, -2, tone(38), 0, 56, True)]),
    ([step(CHIP, 80, -20, atari(60), 0, 2)], []),               # SND_TICK
    boom(205, 18000, 7600, 72, 36),     # SND_BOOM's sizes 1,
    boom(235, 17000, 7000, 60, 54),     # 2,
    boom(255, 15000, 6400, 52, 78),     # and 3
]
UI = [                                  # (sound.h's UI_*)
    [step(CHIP, 80, -20, atari(60), 0, 2)],
    [step(BELL, 130, -12, atari(47), 0, 8)],
    [step(BELL, 160, -8, atari(47), 0, 6), step(BELL, 165, -8, atari(35), 0, 6), step(BELL, 175, -8, atari(29), 0, 20)],
    [step(BASS, 170, -8, tone(159), 0, 12)],
    [step(LEAD, 150, -4, atari(60), 0, 5), step(LEAD, 160, -4, atari(47), 0, 5), step(LEAD, 170, -4, atari(40), 0, 5),
     step(LEAD, 205, -8, atari(30), 0, 22)],
]


# ---- the tunes: two voices, a pattern at a time: the drums and the bass;
# the fanfare
def notes(events):
    """runs of one note: (kind, notes a sixtieth)"""
    out = []
    for event in events:
        if event is None:
            if out and out[-1][0] is None:
                out[-1][1].append(None)
            else:
                out.append([None, [None]])
        elif event[2] == 0 or not out or out[-1][0] != event[0]:
            out.append([event[0], [event[1]]])
        else:
            out[-1][1].append(event[1])
    return out


def low(run_):
    kind, vals = run_
    long = len(vals)
    if kind == "bass":                  # (an octave up: a small speaker hasn't its lowest)
        return [step(BASS, 165, -4, tone(mus.hz(vals[0] + 12)), 0, long)]
    if kind == "K":
        return [step(SINE, 235, -26, tone(190), -tone(17), long)]
    if kind == "S":
        return [step(NOISE, 130, -18, hiss(14000), -25, long)]
    if kind == "H":
        return [step(NOISE, 44, -13, hiss(25000), 0, long)]
    return [rest(long)]


def chatter(run_, loud):
    kind, vals = run_
    long = len(vals)

    def vol(val):
        return max(1, round(val * loud))
    if kind is None:
        return [rest(long)]
    if kind == "blip":
        return [step(CHIP, vol(110), -vol(14), tone(mus.hz(vals[0])), 0, long)]
    if kind == "tone":
        return [step(LEAD, vol(165), -vol(2), tone(mus.hz(vals[0])), 0, long)]
    out = []
    if kind in ("sweep", "rise"):       # by the ear: so much of itself a sixtieth
        rate = 1 / 1.08 if kind == "sweep" else 1 / 0.96
        for at in range(0, long, 4):
            here = mus.hz(vals[0]) * rate ** at
            count = min(4, long - at)
            there = here * rate ** count
            here, there = max(110, min(3600, here)), max(110, min(3600, there))
            loudness = vol(max(20, 105 - 4 * at)) if kind == "sweep" else vol(90)
            out.append(step(CHIP, loudness, 0, tone(here), round((tone(there) - tone(here)) / count), count, at > 0))
        return out
    at = 0                              # an arpeggio, a warble: the pitch alone moves
    while at < long:
        end = at
        while end < long and vals[end] == vals[at]:
            end += 1
        out.append(step(CHIP, vol(max(50, 92 - at)), 0, tone(mus.hz(vals[at])), 0, end - at, at > 0))
        at = end
    return out


def tune(path, label, patterns):
    song = mus.parse(path)
    out = []
    for num, voice in ((1, low), (2, lambda each: chatter(each, 1))):
        lines = ["_%s%d:" % (label, num)]
        for idx, name in enumerate(song.order):
            events = mus.frames(song, name, num)
            steps = [val for each in notes(events) for val in voice(each)]
            if sum(each[0] & 127 for each in steps) != len(events):
                raise SystemExit("mksnd: %s's length" % name)
            key = tuple(val for each in steps for val in each)
            if idx == song.loop:
                lines.append("%s%d_at:" % (label, num))
            lines += ["        .byte   %d" % CALL, "        .addr   " + patterns.setdefault(key, "pat_%d" % len(patterns))]
        if song.loop is None:
            lines.append("        .byte   %d" % END)
        else:
            lines += ["        .byte   %d" % JUMP, "        .addr   %s%d_at" % (label, num)]
        out += lines
    return out


def main():
    out = sys.argv[1]
    lines = []

    def data(label, vals):
        lines.append(label + ":")
        for idx in range(0, len(vals), 16):
            lines.append("        .byte   " + ", ".join("$%02X" % (val & 255) for val in vals[idx:idx + 16]))

    patterns, tunes, names = {}, [], []
    for each in sys.argv[2:]:
        label, path = each.split("=")
        names += ["_%s1" % label, "_%s2" % label]
        tunes += tune(path, label, patterns)
    lines.append("snd_waves:")
    for num in range(NOISE):
        data("wave_%d" % num, WAVES[num])
    for num, (one, two) in enumerate(EFFECTS):
        data("trk_a%d" % num, [val for each in one for val in each] + [END])
        data("trk_b%d" % num, [val for each in two for val in each] + [END])
    for num, one in enumerate(UI):
        data("trk_u%d" % num, [val for each in one for val in each] + [END])
    for key, label in patterns.items():
        data(label, list(key) + [RET])
    lines += tunes

    def table(label, them):
        lines.append("%s_lo: .lobytes %s" % (label, ", ".join(them)))
        lines.append("%s_hi: .hibytes %s" % (label, ", ".join(them)))
    table("fx_a", ["trk_a%d" % num for num in range(len(EFFECTS))])
    table("fx_b", ["trk_b%d" % num for num in range(len(EFFECTS))])
    table("ui", ["trk_u%d" % num for num in range(len(UI))])
    data("in_wave", [each[0] for each in insts])
    data("in_vol", [each[1] for each in insts])
    data("in_dvol", [each[2] for each in insts])
    data("in_dlo", [each[3] for each in insts])
    data("in_dhi", [each[3] >> 8 for each in insts])
    data("freq_lo", freqs)
    data("freq_hi", [each >> 8 for each in freqs])
    data("audf_lo", [atari(num) for num in range(NAUDF)])
    data("audf_hi", [atari(num) >> 8 for num in range(NAUDF)])
    head = ["; GENERATED by tools/apple2gs/mksnd.py: do not edit.",
            "        .export snd_waves, fx_a_lo, fx_a_hi, fx_b_lo, fx_b_hi, ui_lo, ui_hi",
            "        .export in_wave, in_vol, in_dvol, in_dlo, in_dhi, freq_lo, freq_hi, audf_lo, audf_hi",
            "        .export NUI : absolute = %d, NAUDF : absolute = %d" % (len(UI), NAUDF),
            "        .export " + ", ".join(names), "        .rodata"]
    with open(out, "w") as dest:
        dest.write("\n".join(head + lines) + "\n")
    print("  sounds: %d patterns of %d bytes, %d instruments, %d pitches" % (
        len(patterns), sum(map(len, patterns)), len(insts), len(freqs)))


if __name__ == "__main__":
    main()
