/*
 * plat.c -- the ZX Spectrum with the FujiNet card: start-up, the clocks and
 * quitting (the SMS's src/sms/plat.c, FujiBlast's src/zxspectrum/plat.c).
 *
 * Start-up: the tape's FAR pages (tools/zx/mktap.py) into the card's RAM
 * (zxboot.asm), while the Spectrum's ROM is still in; then the card's window
 * in for good (the FAR code, the mailbox and the field's store all show
 * through it; nothing calls the ROM again); then the frame interrupt
 * (isr.asm), with the NIRVANA+ timing of the model the card found.
 *
 * The clocks are the frame interrupt's (zx_frame_hook): vbi_ticks the
 * display's frames (the scripts' clock: 50 a second, the HELLO's Hz), and
 * frame_count in 60ths of a second (every fifth frame counts twice), as on a
 * PAL Master System; then the sound's frame (ay.asm: the core steps a jiffy
 * for each 60th that passed).
 *
 * The game's loop is one pass a jiffy (src/main.c). When it is behind,
 * frame_wait returns at once and the pass is logic only, a few at most.
 * While it waits, the field's changed cells are drawn (zx_idle:
 * render.asm); each frame's field work (the fire's colours, the turn's
 * blink, the flash) is zx_frame's. A script's frames also draw RENDER_MIN
 * cells each, however late it runs (the SMS's rule: a growing fireball
 * otherwise waits for idle time that never comes); RENDER_LATE while the
 * player is far behind (play.c's ply_late): the store's work first, the
 * screen caught up once the shot is played.
 */
#include <string.h>
#include <arch/z80.h>
#include "game.h"
#include "input.h"
#include "plat.h"
#include "sound.h"
#include "scr.h"
#include "nstrans.h"
#include "zx.h"

#define CATCH_UP 30             /* jiffies behind: past this (a stall), let them go */
#ifndef RENDER_MIN
#define RENDER_MIN 4            /* the field's cells drawn each frame of a script, at least */
#endif
#ifndef RENDER_LATE
#define RENDER_LATE 1           /* ... and while the player is far behind */
#endif
#define MAX_SKIP 4              /* passes in a row with no drawing, at most */

extern const uint8_t zx_far_pages;     /* the tape's (gen/zxspectrum/farstub.asm) */
uint8_t fld_flush1(void);       /* a dirty cell drawn: 0 none (render.asm) */
extern uint8_t fld_live;        /* the field is shown (src/tms9918/fld.asm) */
extern uint8_t ply_late;        /* play.c: the player is far behind */
void zx_idle(void);             /* render.asm: a cell drawn, if one waits */
void zx_frame(void);            /* render.asm: a frame's field work, if any (field.asm's) */
void zx_sparks(void);           /* render.asm: the sparks on the screen */
void snd_frame(void);           /* ay.asm: the sound's frame */
uint8_t zx_snd_detect(void);    /* ay.asm: 1 if there's an AY */
void zx_fx_frame(void);         /* field.asm: the flash's and the shake's border */

uint16_t frame_count;
volatile uint8_t vbi_ticks;
uint8_t zx_kind;                /* ZX_MODEL_* */
uint8_t gfx_fast;
static volatile uint8_t clock_add;     /* jiffies the interrupt adds (clock_check) */
static uint8_t hz50 = 5;
static uint16_t seed = 0x1234;

/* the frame interrupt, after the engine's race (all registers free) */
void zx_frame_hook(void)
{
    ++vbi_ticks;
    zx_fx_frame();
    if (clock_add) {
        --clock_add;
        ++frame_count;
    }
    if (!--hz50) {
        hz50 = 5;
        ++frame_count;                  /* the fifth 50th: two 60ths */
    }
    ++frame_count;
    snd_frame();                        /* (its jiffies: as many as frame_count moved) */
}

/* The tape's FAR pages, each a block of 4K, through the screen (its
 * attributes black: nothing shows) into the card's RAM. Without them the
 * game can't run: a red border, and nothing more. */
static void boot_pages(void)
{
    uint8_t i;
    memset((void *)0x5800, 0, 768);
    for (i = 0; i < zx_far_pages; ++i) {
        if (!zx_load_block((void *)0x4000, 4096)) {
            z80_outp(0xFE, 2);
            for (;;)
                ;
        }
        zx_card_put(ZX_FAR_PAGE0 + i, (void *)0x4000);
    }
}

/* the stack (down from the engine) painted, for the rigs' low-water mark:
 * from the variables' end (__BSS_END_tail) up to a little under here */
extern uint8_t _BSS_END_tail[];
static void stack_paint(void)
{
    uint8_t here, *p = (uint8_t *)_BSS_END_tail;
    while (p < &here - 32)
        *p++ = 0xA5;
}

void plat_init(void)
{
#ifdef ZX_STATS
    zs_ph = 0;                          /* (the interrupt counts by it: src/zxspectrum/stats.asm) */
#endif
    boot_pages();
    stack_paint();
    zx_kind = zx_model();
    z80_outp(ZX_PORT_CONTROL, 1);       /* the window in, for good */
    inp_hook = inp_hook_dir = inp_hook_btn = inp_hook_key = 0;
    zx_snd_detect();
    nv_start(zx_kind == ZX_MODEL_48K ? NV_T48 : zx_kind == ZX_MODEL_PLUS3 ? NV_TP3 : NV_T128);
    snd_init();
    input_init();
    scr_init();
}

/* Back to the card's CONFIG, having said goodbye to the server. If the
 * card won't, there is nowhere to go. */
void plat_quit(void)
{
    uint8_t t;
    nst_close();
    snd_stop();
    t = zx_frames;                      /* (the core stops at a frame, the chip hears it at the next) */
    while ((uint8_t)(zx_frames - t) < 3)
        ;
    zx_reset_config();
    for (;;)
        frame_wait();
}

/* one program: "boot again" is the lobby's */
void plat_reboot(void)
{
    plat_quit();
}

/* The server's round timer says what real time did: each second it ticks,
 * the jiffies counted since are set against 60, and what is missing goes
 * back on the clock, one a pass (the Adam's). */
static uint8_t tm_last = 0xFF;
static uint16_t tm_at;
static int8_t drift;

static void clock_check(void)
{
    uint8_t t = st[OFF_TIMER];
    int16_t d;
    if (t != tm_last) {
        if ((uint8_t)(tm_last - t) == 1) {
            d = drift + 60 - (int16_t)(frame_count - tm_at);
            drift = d > 90 ? 90 : d < -90 ? -90 : (int8_t)d;
        }
        tm_last = t;
        tm_at = frame_count;
    }
    if (drift > 0 && !clock_add) {
        ++clock_add;            /* (the interrupt adds it: no DI, which could cost the engine a frame) */
        --drift;
    }
}

static uint8_t tf_seen;         /* the frame zx_frame last had */

void frame_wait(void)
{
    static uint16_t seen;
    static uint8_t skipped;     /* passes since the last drawn */
    uint16_t d;
    clock_check();
    d = *(volatile uint16_t *)&frame_count - seen;
    if (d > CATCH_UP) {         /* a stall (an appkey, a lost link): let it go */
        seen = frame_count - 1;
        d = 1;
    }
    seed += frame_count;
    if (d >= 2 && skipped < MAX_SKIP) {
        ++skipped;
        ++seen;                 /* behind: a pass with no drawing */
        return;
    }
    skipped = 0;
    ZS_PH(ZS_WAIT);
    while (*(volatile uint16_t *)&frame_count == seen)
        zx_idle();              /* the field's changed cells, meanwhile */
    gfx_fast = d == 0;          /* we waited: the frame is ours */
    ++seen;
    tf_seen = vbi_ticks;
    ZS_PH(ZS_FRAME);
    zx_frame();
    zx_sparks();
    ZS_PH(ZS_OTHER);
}

/* a frame's tick (menus.c's, resident here: every pass of every screen
 * calls it, and a FAR call costs a page out and back) */
void tick(void)
{
    frame_wait();
    input_poll();
    input_take();
}

/* the scripts' clock (play_segment waits on it): the field drawn meanwhile,
   and each frame's zx_frame */
uint8_t vbi_now(void)
{
    uint8_t i;
    if (vbi_ticks != tf_seen) {
        ZS_SAVE
        tf_seen = vbi_ticks;
        gfx_fast = 0;
        ZS_PH(ZS_FRAME);
        zx_frame();
        zx_sparks();
        if (fld_live)           /* some cells however late (a blast's) */
            for (i = ply_late ? RENDER_LATE : RENDER_MIN; i && fld_flush1(); --i)
                ;
        ZS_BACK;
    } else
        zx_idle();
    return vbi_ticks;
}

uint8_t plat_rand(void)
{
    /* xorshift, stirred by the frame count */
    seed ^= seed << 7;
    seed ^= seed >> 9;
    seed ^= seed << 8;
    return (uint8_t)seed;
}

uint8_t plat_hz(void)
{
    return 50;
}
