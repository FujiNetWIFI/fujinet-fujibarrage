/*
 * main.c -- M0's engine test for the ZX Spectrum: NIRVANA+ (gen/zxspectrum/
 * nirvana.asm) through src/zxspectrum's isr.asm and zxboot.asm, on the
 * FujiNet card. Row 0 plain text (the model, the frames counted, the free
 * T-states), rows 1-18 test tiles (every 2-line band its own ink), rows 19-20
 * plain floor tiles (the engine's 20 rows), a call into a FAR page of card
 * RAM, and the engine switched off and on again (nv_off/nv_on).
 *
 * The rig reads et_* (the map's addresses) with zxtext.lua's peek.
 */
#include <stdint.h>
#include <string.h>
#include "zx.h"
#include <arch/z80.h>

uint8_t far_magic(void);                /* fartest.c, through its stub */
uint16_t et_count(void);                /* count.asm: passes of 35 T until the next frame */

uint8_t et_model, et_far, et_frames0;
uint16_t et_free, et_free_min = 0xFFFF, et_free_off;
uint16_t et_loops;                      /* frames the main loop saw */
uint16_t et_hist[50];                   /* each quiet frame's passes */

static uint8_t font[768];               /* the ROM's, copied before the window covers it */
static uint8_t tiles[9 * NV_TILE];

void zx_frame_hook(void)
{
}

/* row 0: plain characters, ink white on blue */
static void text0(uint8_t col, const char *s)
{
    uint8_t *p, i;
    for (; *s && col < 32; ++s, ++col) {
        p = (uint8_t *)0x4000 + col;
        for (i = 0; i < 8; ++i, p += 256)
            *p = font[((uint8_t)*s - 32) * 8 + i];
        *(uint8_t *)(0x5800 + col) = 0x0F;
    }
}

static void hex0(uint8_t col, uint16_t v)
{
    char b[5];
    uint8_t i, d;
    for (i = 0; i < 4; ++i) {
        d = (v >> (12 - i * 4)) & 15;
        b[i] = d < 10 ? '0' + d : 'A' + d - 10;
    }
    b[4] = 0;
    text0(col, b);
}

static void make_tiles(void)
{
    uint8_t t, l, *p;
    for (t = 0; t < 8; ++t) {
        p = tiles + t * NV_TILE;
        for (l = 0; l < 16; ++l) {
            p[l * 2] = (l & 1) ? 0xF0 : 0xFF;
            p[l * 2 + 1] = (l & 2) ? 0x0F : 0x3C;
        }
        for (l = 0; l < 8; ++l) {
            p[32 + l] = 0x40 | ((t + l) & 7) | ((l & 1) << 3);       /* ink cycles, paper black/blue */
            p[40 + l] = 0x40 | ((t + l + 4) & 7) | (0 << 3);
        }
    }
    p = tiles + 8 * NV_TILE;                    /* the floor: plain */
    memset(p, 0, 32);
    memset(p + 32, 0x20, 16);                   /* green paper */
}

void main(void)
{
    uint8_t n, r, c;

    memcpy(font, (const void *)0x3D00, sizeof(font));
    /* the FAR page: the tape's next block, through the screen, into card RAM */
    memset((void *)0x5800, 0, 768);
    if (zx_load_block((void *)0x4000, 4096))
        zx_card_put(ZX_FAR_PAGE0, (void *)0x4000);
    memset((void *)0x4000, 0, 6144);

    et_model = zx_model();
#ifdef ET_SLOT
    {                                           /* the slot's path (src/zxspectrum/slot.asm): its timing under test */
        extern uint8_t sl_kind, sl_bc;
        extern uint16_t sl_hp;
        extern uint8_t sl_reg[11];
        sl_kind = ET_SLOT;
        sl_hp = 3;
        sl_bc = 2;                              /* (the test's red border) */
        sl_reg[7] = 0x3F;
    }
#endif
    make_tiles();
    nv_tiles(tiles);
#ifdef ET_P3
    nv_start(et_model == ZX_MODEL_48K ? NV_T48 : et_model == ZX_MODEL_PLUS3 ? 2 + ET_P3 : NV_T128);
#else
    nv_start(et_model == ZX_MODEL_48K ? NV_T48 : et_model == ZX_MODEL_PLUS3 ? NV_TP3 : NV_T128);
#endif
    nv_on();

    text0(0, "M0 MODEL ");
    hex0(9, et_model);
    for (r = 1; r < 21; r += 2)
        for (c = 0; c < 32; c += 2)
            nv_tile(r > 18 ? 8 : (uint8_t)((r + c) & 7), r, c);

    et_far = far_magic();
    text0(14, et_far == 0xA5 ? "FAR OK" : "FAR ??");

    /* the free time: 50 frames with nothing else to do (from a frame's start) */
    zx_tick = 0;
    while (!zx_tick)
        ;
    for (n = 0; n < 50; ++n) {
        zx_tick = 0;
        et_free = et_count();
        et_hist[n] = et_free;
        if (et_free < et_free_min)
            et_free_min = et_free;
    }
    /* still for 6 s: tools/zx/enginetest/check.py's pictures */
    text0(21, "STILL");
    z80_outp(0xFE, 2);                  /* a red border: check.py's pictures */
    for (n = 0; n < 150; ++n) {
        zx_tick = 0;
        while (!zx_tick)
            ;
        zx_tick = 0;
        while (!zx_tick)
            ;
    }
    z80_outp(0xFE, 0);
    text0(21, "T    ");
    hex0(22, et_free_min);
    /* the engine off for a second (the free time again), then on for good */
    nv_off();
    for (n = 0; n < 50; ++n) {
        zx_tick = 0;
        et_free = et_count();
        if (et_free > et_free_off)
            et_free_off = et_free;
    }
    nv_on();
    text0(26, "O");
    hex0(27, et_free_off);
    et_frames0 = zx_frames;
    for (;;) {
        while (!zx_tick)
            ;
        zx_tick = 0;
        ++et_loops;
    }
}
