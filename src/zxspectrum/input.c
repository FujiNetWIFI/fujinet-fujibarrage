/*
 * input.c -- the ZX Spectrum's keyboard and a Kempston joystick (the card's
 * port answers as one), input.h's way: directions and the button held, a key
 * and a press latched until taken.
 *
 *   arrows       CAPS SHIFT + 5-8, 5-8 alone, or Q A O P (up, down, left, right)
 *   the button   SPACE, or the joystick's fire
 *   RETURN       ENTER          ESC   BREAK (CAPS SHIFT + SPACE) or EDIT (CAPS SHIFT + 1)
 *   DELETE       CAPS SHIFT + 0 (KEY_BACK)
 *   letters and digits as themselves (W the next weapon or page: the TAB the
 *   Spectrum hasn't, as the CoCo's; I the items; S the settings)
 *
 * The eight half-rows of five keys are read straight from the ULA (5 Card
 * Stud's src/zxspectrum/input.c; FujiBlast's). A key counts once it has read the same
 * for a frame (CAPS SHIFT and 0 may reach the scan a moment apart, and the
 * 0 alone must not be typed), then not again until it has been let go.
 */
#ifdef __SPECTRUM__

#include <stdint.h>
#include <arch/z80.h>
#include "input.h"
#include "plat.h"

#define KEMPSTON_PORT 0x001F
#define SAMPLES 2000

uint8_t inp_dir, inp_btn, ev_btn, ev_key;
uint8_t inp_hook, inp_hook_dir, inp_hook_btn, inp_hook_key;

static uint8_t kempston, latch_btn, latch_key;
static uint8_t seen_b, seen_k;
/* keys.asm: the keyboard and the joystick, read every frame by the frame
 * interrupt: kb_dir, kb_btn as they are; kb_bseq the button's presses
 * counted, kb_kseq the keys' (kb_kval the last) */
extern uint8_t kb_dir, kb_btn, kb_kempston, kb_bseq, kb_kseq, kb_kval;

void input_init(void)
{
    uint16_t n;
    kempston = 1;
    for (n = 0; n < SAMPLES; ++n)
        if (z80_inp(KEMPSTON_PORT) & 0xE0) {
            kempston = 0;               /* a floating bus: no joystick */
            break;
        }
    inp_dir = inp_btn = ev_btn = ev_key = 0;
    kb_kempston = kempston;             /* (the frame interrupt reads it from now) */
    seen_b = kb_bseq;
    seen_k = kb_kseq;
}

void input_poll(void)
{
    if (inp_hook) {
        if (inp_hook_btn && !inp_btn)
            latch_btn = 1;
        inp_dir = inp_hook_dir;
        inp_btn = inp_hook_btn;
        if (inp_hook_key) {
            latch_key = inp_hook_key;
            inp_hook_key = 0;
        }
        return;
    }
    if (kb_bseq != seen_b) {
        seen_b = kb_bseq;
        latch_btn = 1;
    }
    if (kb_kseq != seen_k) {
        seen_k = kb_kseq;
        latch_key = kb_kval;
    }
    inp_dir = kb_dir;
    inp_btn = kb_btn;
}

void input_take(void)
{
    ev_btn = latch_btn;
    ev_key = latch_key;
    latch_btn = latch_key = 0;
}

#endif
