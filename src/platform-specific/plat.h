/* plat.h -- start-up, the 60 Hz jiffy clock, randomness and quitting. */
#ifndef PLAT_H
#define PLAT_H

#include <stdint.h>

void plat_init(void);
void plat_quit(void);
void plat_reboot(void);         /* boot the disk again */
uint8_t plat_back(void);        /* (BACK_ROOMS) the menu: 1 if a room was just left */

/* Jiffies since boot (60 a second; a 50 Hz machine counts every fifth twice). */
extern uint16_t frame_count;

/* Wait for the next frame. */
void frame_wait(void);

uint8_t plat_rand(void);
uint8_t plat_hz(void);          /* 50 or 60: the display's frames a second */
#if defined(__ATARI5200__) || defined(__ATARI7800__) || defined(__SMS__) || defined(__NES__)
#define NAME_WHEEL              /* no keyboard: the name from a letter wheel (menus.c) */
#endif
#ifdef __APPLE2__
/* Nothing interrupts an Apple II: the clock counts when it is asked
 * (src/apple2/lowlevel.s), so the script's clock is a call that asks. */
void frame_tick(void);
uint8_t vbi_now(void);
#define vbi_count (vbi_now())
#elif defined(_COCO_BASIC_) || defined(__ADAM__) || defined(__MSDOS__) || defined(__H89__) || defined(__SMS__) || defined(__NES__) || defined(__SPECTRUM__) || defined(__OSIC1P__)
/* The CoCo counts frames in its interrupt. Asking is also where the CoCo
 * 1/2 (no timer) plays a slice of sound while a script waits, where the
 * Adam and the Spectrum draw the field's changed cells (src/tms9918/
 * render.asm, src/zxspectrum/render.asm), and where the PC's flash, shake
 * and fire step (src/msdos/plat.c). */
uint8_t vbi_now(void);
#define vbi_count (vbi_now())
#else
extern volatile uint8_t vbi_count;  /* +1 each display frame (the script's clock) */
#endif

/* A ZX Spectrum STATS=1 build (tools/zx/build.mk): what the main program is
 * doing, for the frame interrupt's histogram (src/zxspectrum/stats.asm, read
 * by tools/zxgo/zxprobe). Nothing in any other build. */
#ifdef ZX_STATS
extern uint8_t zs_ph;
#define ZS_PH(n) (zs_ph = (n))
#define ZS_SAVE  uint8_t zs_was = zs_ph;   /* (its own ";": a declaration) */
#define ZS_BACK  (zs_ph = zs_was)
#else
#define ZS_PH(n)
#define ZS_SAVE
#define ZS_BACK
#endif
#define ZS_OTHER   0
#define ZS_WAIT    1                /* waiting for a frame, nothing to draw */
#define ZS_RENDER  2                /* the field's cells */
#define ZS_PLAYER  3                /* the script's steps and rings */
#define ZS_NET     4                /* the card's mailbox */
#define ZS_FRAME   5                /* a frame's field work: the fire, the tanks, the sparks */
#define ZS_HUD     6
#define ZS_TERRAIN 7                /* a TERRAIN's columns into the store */
#define ZS_DECODE  8                /* the frames that came: COBS, sums, the state's patches */
#define ZS_STATE   9                /* a new state on the field: the tanks, the turn */
#define ZS_AIM     10               /* play_frame: the input, the aim, the turn's marks */
#define ZS_ROOM    11               /* the main loop's own */
#define ZS_N       12

#endif
