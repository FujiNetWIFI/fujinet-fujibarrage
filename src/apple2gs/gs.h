/* gs.h -- the IIgs's engine (engine.s, native mode, bank 1) as the C calls
 * it. The C runs in the 65816's emulation mode in bank 0, as every Apple
 * II's does; gs_call goes over to the engine. */
#ifndef GS_H
#define GS_H

#include <stdint.h>

/* the engine's calls (engine.s's table: twice the number) */
enum {
    GS_INIT = 0, GS_SHOW = 2, GS_TFULL = 4, GS_FLUSH = 6, GS_TBLANK = 8, GS_TPUT = 10, GS_TATTR = 12,
    GS_TINV = 14, GS_TLOOK = 16, GS_TSCROLL = 18, GS_TINK = 20, GS_TITLE = 22,
    /* the game's: */
    GS_FCLEAR = 22, GS_FHUD = 24, GS_FPAL = 26, GS_FIRE = 28, GS_HSPAN = 30, GS_ELLIPSE = 32,
    GS_COLS = 34, GS_DOTS = 36, GS_KEEP = 38, GS_LINE = 40
};
void __fastcall__ gs_call(uint8_t what);

/* what goes with a call (gs.inc) */
#define GP(at)  (*(uint16_t *)(at))
#define gp0     GP(0x50)
#define gp1     GP(0x52)
#define gp2     GP(0x54)
#define gp3     GP(0x56)
#define gp4     GP(0x58)

/* the rows' looks: four palettes each, the HUD's one */
enum { LOOK_TEXT, LOOK_TITLE, LOOK_HEAD, LOOK_HILITE, LOOK_HUD = 15 };
/* the text's colour numbers (tools/apple2gs/art.py) */
#define C_BLACK  0
#define C_SEAT   1                      /* + a seat; seat 0's is the white */
#define C_INK    11
#define C_LABEL  12
#define C_DIM    13
#define C_GROUND 14
#define C_HUD    11                     /* the HUD's ground */
#define C_HUDLAB 13

void gs_setup(void);                    /* gslow.s */
void gs_on(void);                       /* Super Hi-Res shows, black round it */
void gs_off(void);                      /* ...and the machine as it was, the text screen */
void __fastcall__ gs_shadow(uint8_t on);
uint8_t gs_booted(void);                /* what the machine started with: 1 GS/OS */

/* scr.c */
enum { SCR_OTHER, SCR_TEXT, SCR_FIELD };        /* whose pixels bank 1 has (and shows, but for a */
extern uint8_t scr_mode, scr_seq;               /*  field that is still coming) */
void scr_flush(void);                           /* the cells that changed, drawn */
void scr_hud(uint8_t row, uint8_t col, const char *s, uint8_t hi);
void scr_hud_clear(uint8_t row);
void scr_hud_name(uint8_t row, uint8_t col, uint8_t n, uint8_t seat);

void field_tick(uint8_t d);                     /* field.c: d jiffies of the fire and the flash */

#endif
