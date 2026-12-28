/*
 * scr.c -- the IIgs's text screens (scr.h): 40 columns by 24 rows of 8x8
 * cells in the Namco font, on the same screen as the field; rows 22-24 are
 * also the field's HUD (scr_hud). The engine keeps the cells: what is
 * written here says what each should be, and scr_flush (a pass of
 * frame_wait) has those that differ drawn, so writing a row again as it
 * was costs nothing on the screen.
 *
 * A row's colours are its look (its lines' palettes) and its cells' own
 * two colour numbers: a cursor's row changes its look alone.
 */
#include <string.h>
#include "scr.h"
#include "plat.h"
#include "gs.h"

#define ROWS    25
#define COLS    40
#define HUD_ROW 22
#define ATTR(ground, ink) ((uint16_t)((uint16_t)(ground) << 4 | (ink)))

uint8_t scr_mode, scr_seq;
static uint8_t hold;                    /* a screen is being made: not yet */
static uint8_t soiled;
static uint8_t pal_[ROWS];              /* scr_row's */
#ifndef MENU
static uint8_t nm_c[3], nm_n[3], nm_s[3];       /* a HUD row's name */
#endif

/* a row's cells: a character's colours, and in the high byte a label's */
static uint16_t attr_of(uint8_t p)
{
    if (p >= PAL_SEAT)
        return ATTR(C_SEAT + p - PAL_SEAT, C_BLACK) * 0x0101u;
    if (p == PAL_DIM)
        return ATTR(C_GROUND, C_DIM) * 0x0101u;
    return ATTR(C_GROUND, C_LABEL) << 8 | ATTR(C_GROUND, C_INK);
}

static void look(uint8_t row, uint8_t p)
{
    gp0 = row;
    gp2 = p <= PAL_HILITE ? p : LOOK_TEXT;      /* (LOOK_* go as PAL_* do) */
    gs_call(GS_TLOOK);
    soiled = 1;
}

static void blank(uint8_t row, uint8_t a)
{
    gp0 = row;
    gp2 = (uint16_t)a << 8 | ' ';
    gs_call(GS_TBLANK);
    soiled = 1;
}

static void put(uint8_t row, uint8_t col, const char *s, uint16_t a)
{
    if (col >= COLS)
        return;
    gp0 = row;
    gp1 = (uint16_t)s;
    gp2 = a;
    gp3 = COLS - col;
    gp4 = col;
    gs_call(GS_TPUT);
    soiled = 1;
}

void scr_init(void)
{
    gs_call(GS_INIT);
    gs_on();
    scr_begin();
}

void scr_begin(void)
{
    uint8_t r;
    ++scr_seq;
    hold = 1;
    if (scr_mode == SCR_FIELD)
        scr_mode = SCR_OTHER;
    for (r = 0; r < ROWS; ++r) {
        pal_[r] = PAL_TEXT;
        look(r, PAL_TEXT);
        blank(r, ATTR(C_GROUND, C_INK));
    }
}

void scr_row(uint8_t row, uint8_t p)
{
    uint16_t a = attr_of(p);
    if (pal_[row] == p)
        return;
    look(row, p);
    if (a != attr_of(pal_[row])) {
        gp0 = row;
        gp2 = a;
        gs_call(GS_TATTR);
    }
    pal_[row] = p;
}

void scr_text(uint8_t row, uint8_t col, const char *s)
{
    put(row, col, s, attr_of(pal_[row]));
}

/* a label: all of it in the row's label ink */
void scr_label(uint8_t row, uint8_t col, const char *s)
{
    put(row, col, s, (attr_of(pal_[row]) >> 8) * 0x0101u);
}

void scr_inverse(uint8_t row, uint8_t col, uint8_t n)
{
    if (col >= COLS || !n)
        return;
    if (n > COLS - col)
        n = COLS - col;
    gp0 = row;
    gp3 = n;
    gp4 = col;
    gs_call(GS_TINV);
    soiled = 1;
}

void scr_clear_row(uint8_t row)
{
    blank(row, (uint8_t)attr_of(pal_[row]));
}

void scr_scroll(uint8_t row, uint8_t n, uint8_t up)
{
    if (n < 2)
        return;
    gp0 = row;
    gp3 = n;
    gp4 = up;
    gs_call(GS_TSCROLL);
    if (up)
        memmove(pal_ + row, pal_ + row + 1, n - 1);
    else
        memmove(pal_ + row + 1, pal_ + row, n - 1);
    soiled = 1;
}

static void flush(uint8_t from)
{
    gp0 = from;
    gp1 = ROWS;
    gs_call(GS_FLUSH);
}

/* what differs drawn (the field's screen: the HUD's rows) */
void scr_flush(void)
{
    if (!soiled || hold || scr_mode == SCR_OTHER)
        return;
    soiled = 0;
    flush(scr_mode == SCR_TEXT ? 0 : HUD_ROW);
}

/* over another text screen only what differs changes; over anything else a
 * whole one is made out of sight, then shown */
void scr_show(void)
{
    frame_wait();
    hold = 0;
    if (scr_mode == SCR_TEXT) {
        scr_flush();
        return;
    }
    gs_shadow(0);
    gs_call(GS_TFULL);
    flush(0);
    gs_call(GS_SHOW);
    soiled = 0;
    scr_mode = SCR_TEXT;
}

#ifdef MENU
/* the title: a picture, its words in it */
void scr_picture(void)
{
    scr_begin();
    gs_shadow(0);
    gs_call(GS_TITLE);
    gs_call(GS_SHOW);
    scr_mode = SCR_OTHER;
}
#else
/* ---- the field's HUD: rows 22-24 ------------------------------------------- */
#define H_PLAIN ATTR(C_HUD, C_SEAT)
#define H_LABEL ATTR(C_HUD, C_HUDLAB)
#define H_HI    ATTR(C_SEAT, C_HUD)

static void name_ink(uint8_t row, uint8_t ink)
{
    if (!nm_n[row])
        return;
    gp0 = HUD_ROW + row;
    gp2 = ink;
    gp3 = nm_n[row];
    gp4 = nm_c[row];
    gs_call(GS_TINK);
    soiled = 1;
}

void scr_hud(uint8_t row, uint8_t col, const char *s, uint8_t hi)
{
    put(HUD_ROW + row, col, s, hi ? H_HI * 0x0101u : H_LABEL << 8 | H_PLAIN);
    if (!hi)
        name_ink(row, C_SEAT + nm_s[row]);
}

/* a HUD row's name: n cells from col in its seat's colour */
void scr_hud_name(uint8_t row, uint8_t col, uint8_t n, uint8_t seat)
{
    if (nm_c[row] == col && nm_n[row] == n && nm_s[row] == seat)
        return;
    name_ink(row, C_SEAT);
    nm_c[row] = col;
    nm_n[row] = col >= COLS ? 0 : n > COLS - col ? COLS - col : n;
    nm_s[row] = seat;
    name_ink(row, C_SEAT + seat);
}

void scr_hud_clear(uint8_t row)
{
    hold = 0;                           /* (the field's screen, not a text one) */
    nm_n[row] = 0;
    gp0 = HUD_ROW + row;
    gp2 = LOOK_HUD;
    gs_call(GS_TLOOK);
    pal_[HUD_ROW + row] = 0xFF;
    blank(HUD_ROW + row, H_PLAIN);
}
#endif
