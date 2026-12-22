/*
 * sound.c -- the sound (sound.h) on the Challenger 1P: the 630 board's one
 * tone, stepped by src/osic1p/snd.s a jiffy at a time. Without a 630 the
 * C1P makes no sound (FujiBlast's choice: the 600's DAC wants the CPU).
 *
 * The effects are the Intellivision's (tools/mksfx_osi.py), a cue's body
 * alone (one voice: a boom's low rumble goes); the tunes the first channel
 * of each. The field's effects are in the FIELD overlay and the tunes in
 * ROOM's, so an overlay's load (ovl.s) stops what sounds.
 */
#include <stdint.h>
#include "sound.h"
#include "proto.h"
#include "osi.h"

/* tools/mksfx_osi.py (gen/osic1p/sfx.s) */
extern const uint8_t *const sx_ui[], *const sx_cues[], *const sx_booms[];

/* snd.s */
extern const uint8_t *snd_fx, *snd_mu;
extern uint8_t snd_wh, snd_bl, snd_bln;
void __fastcall__ snd_start(const uint8_t *steps);
void __fastcall__ snd_tune_at(const uint8_t *steps);
void snd_quiet(void);

void snd_init(void)
{
    snd_stop();
}

void snd_cue(uint8_t cue, uint8_t size)
{
    if (!osi_board || cue == UI_TICK)    /* (the lists' tick: as the CoCo's, none) */
        return;
    if (cue >= UI_TICK) {
        cue -= UI_TICK;
        if (cue < 6)
            snd_start(sx_ui[cue]);
        return;
    }
    if (cue < 16 && ovl_now == 2)        /* (the field's are the FIELD overlay's) */
        snd_start(cue == SND_BOOM ? sx_booms[size & 3] : sx_cues[cue]);
}

void snd_full(uint8_t full)
{
    (void)full;
}

uint8_t snd_busy(void)
{
    return snd_fx != 0;
}

void snd_stop(void)
{
    snd_fx = snd_mu = 0;
    snd_wh = snd_bln = 0;
    if (osi_board)
        snd_quiet();
}

void snd_tune(const uint8_t *ch1, const uint8_t *ch2)
{
    (void)ch2;
    if (osi_board && ovl_now == 1)      /* (the tunes are the ROOM overlay's) */
        snd_tune_at(ch1);
}

/* the Atari's AUDF pitch p (the Apple's AY period 2 (p+1) at 1.02 MHz,
 * 31890 / (p+1) Hz) as the 630's divisor: (p+1) x 1.54 */
static uint8_t divisor(uint8_t pitch)
{
    pitch = (pitch & 127) + 1;
    return pitch + (pitch >> 1) + (pitch >> 5);
}

/* the falling shell's whistle */
void snd_whistle(uint8_t falling, uint8_t pitch)
{
    snd_wh = falling ? divisor(pitch) : 0;
}

/* a talker's letter (0: off) */
void snd_blip(uint8_t pitch)
{
    if (!pitch) {
        snd_bln = 0;
        return;
    }
    snd_bl = divisor(pitch);
    snd_bln = 3;
}
