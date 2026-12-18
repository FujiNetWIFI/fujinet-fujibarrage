/*
 * zx.h -- the ZX Spectrum's pieces: the FujiNet card's paging, the NIRVANA+
 * engine (gen/zxspectrum/nirvana.asm), the frame interrupt (isr.asm) and the
 * boot (zxboot.asm).
 *
 * The screen: NIRVANA+ shows rows 1-20 in multicolour (two colours for each
 * 8x2 block); rows 0 and 21-23 are plain (5800h). Its coordinates: a pixel
 * line is the screen's line + 8 (16 is row 1; 0-15 draw nowhere) and even, a
 * column a character's.
 */
#ifndef ZX_H
#define ZX_H

#include <stdint.h>

/* the card (fujinet-firmware pico/zxspectrum/firmware/include/zx_card.h) */
#define ZX_PORT_PAGE_A  0x283B          /* write: the page in window slot 1 (1000h) */
#define ZX_PORT_PAGE_B  0x293B          /* slot 2 (2000h): the mailbox, or the store */
#define ZX_PORT_CONTROL 0x2A3B          /* write bit 0: the window in; read bit 0: in */
#define ZX_FAR_PAGE0    0xD0            /* card RAM pages D0h-DFh: ours */
#define ZX_SLOT1        ((uint8_t *)0x1000)
#define ZX_SLOT2        ((uint8_t *)0x2000)
#define ZX_PAGE_MAILBOX 0x48

/* zx_model()'s answers (the card's FN_R_MODEL) */
#define ZX_MODEL_48K    1               /* 16K, 48K and 48K+ */
#define ZX_MODEL_128K   2               /* 128K and grey +2 */
#define ZX_MODEL_PLUS3  3               /* +2A, +2B, +3 */

/* ---- the engine (nirvana.asm) ---------------------------------------------- */
#define NV_ROWS         20                     /* rows 1-20 in multicolour */
#define NV_LIN(row)     (8 + (row) * 8)        /* a character row's first line */
#define NV_TILE         48                     /* a 16x16 tile: 32 bitmap, 16 attribute bytes */

#ifdef __SDCC
#define ZX_FASTCALL __z88dk_fastcall
#else
#define ZX_FASTCALL
#endif

extern uint16_t NIRVANAP_TILE_IMAGES;          /* (the operands of the engine's loads) */
#define nv_tiles(a) (NIRVANAP_TILE_IMAGES = (uint16_t)(a))

/* isr.asm: nv_start's timing. The +2A and +3 take the 128K's start some
 * T-states later (FujiBlast's finding at 22 rows: in MAME the engine's first
 * writes of each 2-line band land a line early with the 128K's; 13 to 39
 * T-states later all land right; tools/zx/enginetest, check.py). */
#define NV_T128 0
#define NV_T48  1
#define NV_TP3  (2 + 2)
void nv_start(uint8_t timing) ZX_FASTCALL;     /* the interrupt set up, the engine off */
void nv_on(void);                       /* the engine from the next frame */
void nv_off(void);                      /* the plain interrupt from the next frame */
void nv_tile(uint8_t tile, uint8_t row, uint8_t col);  /* a 16x16 tile at a character row, column */
void nv_paint(const uint8_t *attrs, uint8_t lin, uint8_t col);     /* a cell's 4 attributes */
extern volatile uint8_t zx_frames;      /* frames the interrupt ran (the rig's guard) */
extern volatile uint8_t zx_tick;        /* set by the interrupt, cleared by whoever waits */
extern uint8_t zx_engine;               /* the engine is on */
void zx_frame_hook(void);               /* the program's, from the interrupt */

/* zxboot.asm */
uint8_t zx_load_block(void *to, uint16_t len);         /* the tape's next block: 1 if loaded */
void zx_card_put(uint8_t page, const void *from);      /* 4K into a page of card RAM */
uint8_t zx_model(void);                 /* ZX_MODEL_* */
void zx_reset_config(void);             /* back to CONFIG (returns only if the card didn't answer) */
extern uint8_t zx_slot1;                /* the page in slot 1 */
extern uint8_t zx_slot2;                /* the page we last put in slot 2 */
/* Page (low byte) in slot 1, the window in (high byte 1) or out: what was,
 * the same way, for putting back. A resident routine that reads a FAR page's
 * data maps it, and puts back what was before it returns. */
uint16_t zx_map1(uint16_t want) ZX_FASTCALL;

#endif
