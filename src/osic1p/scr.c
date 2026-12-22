/*
 * scr.c -- the text screens on the Challenger 1P: 24 rows of 24 columns,
 * written where they show (no copy of the screen: RAM is short).
 *
 * The 24x24 screen is the TV's window of the 600's 32x32; the 48x12 one
 * (64x16) shows the same 24x24 folded: text rows 0-11 on its left half,
 * 12-23 on its right (Fujitzee's C1P trick), so the shared screens have
 * one 24-column layout (layout.h).
 *
 * A row's palette is the 630's colour of its cells: text white on black,
 * headings and seats in a colour (the 630 draws a coloured cell's
 * background as a dim version of it), the chosen row inverted (colour 0
 * with its invert bit: black on white). With no 630 (or its colour off) a
 * chosen row of a list is marked with '>' in its first column, which every
 * list leaves blank (a list's row has text in its second; a centred line,
 * the title's PRESS SPACE, isn't marked).
 */
#include <stdint.h>
#include <string.h>
#include "scr.h"
#include "layout.h"
#include "osi.h"

#define MARK '>'

uint8_t scr_up;
static uint8_t row_pal[SCR_ROWS];

static const uint8_t pal_colour[] = {
    C_PLAIN,                    /* PAL_TEXT */
    C_YELLOW,                   /* PAL_TITLE */
    C_CYAN,                     /* PAL_HEAD */
    C_PLAIN | C_INVERT,         /* PAL_HILITE */
    C_PLAIN,                    /* PAL_DIM */
};
/* PAL_SEAT + s (field.c's seat hues) */
extern const uint8_t seat_hue[];

/* the screen cell of text row, col */
uint8_t *scr_cell(uint8_t row, uint8_t col)
{
#if OSI_LAYOUT == 48
    if (row >= 12) {
        row -= 12;
        col += 24;
    }
#endif
    return OSI_VRAM + VFIRST + (uint16_t)row * VSTRIDE + col;
}

static uint8_t colour_of(uint8_t pal)
{
    if (!osi_color)
        return C_PLAIN;
    return pal >= PAL_SEAT ? seat_hue[pal - PAL_SEAT] : pal_colour[pal];
}

#pragma code-name (push, "CODE")         /* (resident: plat_init's) */
void scr_init(void)
{
    memset(OSI_VRAM, ' ', 0x400);
    memset(OSI_CRAM, C_PLAIN, 0x400);
    memset(row_pal, PAL_TEXT, sizeof(row_pal));
}
#pragma code-name (pop)

static void mark(uint8_t row)
{
    uint8_t *cell;
    if (osi_color || row_pal[row] != PAL_HILITE)
        return;
    cell = scr_cell(row, 0);
    if (*cell == ' ' && cell[1] != ' ')
        *cell = MARK;
}

void scr_begin(void)
{
    field_up = 0;
    scr_up = 1;
    memset(OSI_VRAM, ' ', 0x400);
    memset(OSI_CRAM, C_PLAIN, 0x400);
    memset(row_pal, PAL_TEXT, sizeof(row_pal));
}

void scr_row(uint8_t row, uint8_t pal)
{
    uint8_t *cell;
    uint8_t was = row_pal[row];
    row_pal[row] = pal;
    if (osi_color) {
        memset(scr_cell(row, 0) + (OSI_CRAM - OSI_VRAM), colour_of(pal), SCR_COLS);
        return;
    }
    if (was == PAL_HILITE && pal != PAL_HILITE) {
        cell = scr_cell(row, 0);
        if (*cell == MARK)
            *cell = ' ';
    }
    mark(row);
}

void scr_text(uint8_t row, uint8_t col, const char *text)
{
    uint8_t *cell = scr_cell(row, col);
    uint8_t chr;
    while ((chr = (uint8_t)*text++) != 0 && col < SCR_COLS) {
        *cell++ = chr & 0x7F;
        ++col;
    }
    mark(row);
}

void scr_inverse(uint8_t row, uint8_t col, uint8_t count)
{
    uint8_t *cell = scr_cell(row, col);
    while (count-- && col++ < SCR_COLS) {
        if (osi_color)
            cell[OSI_CRAM - OSI_VRAM] = C_PLAIN | C_INVERT;
        else if (*cell == ' ')
            *cell = 0xA1;               /* (the ROM's full block) */
        ++cell;
    }
}

void scr_clear_row(uint8_t row)
{
    memset(scr_cell(row, 0), ' ', SCR_COLS);
    mark(row);
}

/* rows row..row+n-1 move a row (up: toward row), the one left blank */
void scr_scroll(uint8_t row, uint8_t count, uint8_t upward)
{
    uint8_t idx, from, into;
    for (idx = 1; idx < count; ++idx) {
        into = upward ? row + idx - 1 : row + count - idx;
        from = upward ? into + 1 : into - 1;
        memcpy(scr_cell(into, 0), scr_cell(from, 0), SCR_COLS);
    }
    scr_clear_row(upward ? row + count - 1 : row);
}

void scr_show(void)
{
}

/* ---- the title (menus.c's, SCR_PICTURE): FUJIBARRAGE in the 3x5 font's
 * letters (font35's), two tanks on the hills and a shell's arc between
 * them, in the ROM's blocks: the 24x24's a cell for 2x2 of the letters'
 * pixels (the quadrants), the 48x12's for 1x2 (half blocks); the hills a
 * column's height (the field's look: the quadrants, the eighth fills) */

/* F U J I B A R R A G E: each letter's 5 rows, bit 2 the left column */
static const uint8_t logo[11][5] = {
    { 7, 4, 6, 4, 4 },
    { 5, 5, 5, 5, 7 },
    { 1, 1, 1, 5, 2 },
    { 7, 2, 2, 2, 7 },
    { 6, 5, 6, 5, 6 },
    { 2, 5, 7, 5, 5 },
    { 6, 5, 6, 5, 5 },
    { 6, 5, 6, 5, 5 },
    { 2, 5, 7, 5, 5 },
    { 3, 4, 5, 5, 3 },
    { 7, 4, 6, 4, 7 }
};
static const uint8_t lbit[3] = { 4, 2, 1 };
#if OSI_LAYOUT == 48
#define LOGO_ROW 0
#define LOGO_COL 2
#define LOGO_STEP 4
#define TAG_ROW 3
#define SKY_ROW 4
#define HILL_ROW 7                  /* 3 cell rows: 24 pixels */
#define HILL_PX 24
#define PRESS_ROW 10
#define QUIT_ROW 11
#define TANK_A 6
#define TANK_B 41
static const uint8_t hills[48] = {
    11, 12, 13, 14, 15, 16, 17, 18, 18, 18, 17, 17, 16, 15, 14, 13, 12, 12, 12, 12, 12, 12, 12, 12,
    12, 12, 12, 12, 12, 12, 12, 13, 14, 15, 16, 17, 17, 18, 18, 17, 17, 16, 15, 14, 13, 12, 11, 11 };
static const uint8_t fills[9] = { 0x20, 0x80, 0x90, 0x96, 0x9A, 0x9E, 0x9F, 0xA0, 0xA1 };
static const uint8_t arc[TANK_B - TANK_A - 1] = { 6, 6, 5, 5, 5, 5, 5, 5, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 5, 5, 5, 5, 5, 5, 6, 6 };
#else
#define LOGO_ROW 1
#define LOGO_COL 1
#define LOGO_STEP 2
#define TAG_ROW 5
#define SKY_ROW 6
#define HILL_ROW 12                 /* 8 cell rows: 16 pixels */
#define HILL_PX 16
#define PRESS_ROW 21
#define QUIT_ROW 23
#define TANK_A 4
#define TANK_B 19
static const uint8_t hills[48] = {
    8, 8, 9, 10, 10, 11, 11, 12, 12, 12, 12, 11, 10, 10, 9, 9, 8, 8, 8, 8, 8, 8, 8, 8,
    8, 8, 8, 8, 8, 8, 8, 9, 9, 10, 11, 11, 12, 12, 12, 12, 11, 11, 10, 9, 9, 8, 7, 7 };
/* (fld.s's celltab.inc: a 2x2 cell's glyph) */
static const uint8_t quad[16] = {
    0x20, 0xA8, 0xA6, 0x9B, 0xA7, 0x9C, 0xAA, 0xAF, 0xA5, 0xA9, 0x9D, 0xB1, 0x9A, 0xB2, 0xB0, 0xA1 };
static const uint8_t arc[TANK_B - TANK_A - 1] = { 11, 10, 9, 8, 8, 7, 7, 7, 7, 8, 8, 9, 10, 11 };
#endif
#define HILL_ROWS (HILL_PX / CELL_H)

static void pput(uint8_t row, uint8_t col, uint8_t glyph, uint8_t colour)
{
    uint8_t *cell = OSI_VRAM + VFIRST + (uint16_t)row * VSTRIDE + col;
    *cell = glyph;
    if (osi_color)
        cell[OSI_CRAM - OSI_VRAM] = colour;
}

static void ptext(uint8_t row, const char *text)
{
    uint8_t col = (uint8_t)((OSI_COLS - strlen(text)) / 2);
    while (*text)
        pput(row, col++, (uint8_t)*text++, C_PLAIN);
}

/* letter g's pixel (x 0-2, y 0-4; outside: off) */
static uint8_t lpx(const uint8_t *glyph, uint8_t xpos, uint8_t ypos)
{
    return xpos < 3 && ypos < 5 && (glyph[ypos] & lbit[xpos]) != 0;
}

/* the hills' dirt pixels in cell row k (0 the top) of column x */
static uint8_t hpx(uint8_t col, uint8_t ypos)
{
    return ypos >= HILL_PX - hills[col];
}

void scr_picture(void)
{
    uint8_t idx, row, col, krow, bits, top;
    const uint8_t *glyph;
    scr_begin();
    for (row = SKY_ROW; row < HILL_ROW + HILL_ROWS; ++row)
        for (col = 0; col < OSI_COLS; ++col)
            pput(row, col, ' ', C_BLUE);
    for (idx = 0; idx < 11; ++idx) {
        glyph = logo[idx];
        for (row = 0; row < 3; ++row)
#if OSI_LAYOUT == 48
            for (col = 0; col < 3; ++col) {
                bits = lpx(glyph, col, 2 * row) | lpx(glyph, col, 2 * row + 1) << 1;
                pput(LOGO_ROW + row, LOGO_COL + idx * LOGO_STEP + col,
                     bits == 3 ? 0xA1 : bits == 2 ? 0x9A : bits ? 0x9B : ' ', C_YELLOW);
            }
#else
            for (col = 0; col < 2; ++col) {
                bits = lpx(glyph, 2 * col, 2 * row) | lpx(glyph, 2 * col + 1, 2 * row) << 1 |
                    lpx(glyph, 2 * col, 2 * row + 1) << 2 | lpx(glyph, 2 * col + 1, 2 * row + 1) << 3;
                pput(LOGO_ROW + row, LOGO_COL + idx * LOGO_STEP + col, quad[bits], C_YELLOW);
            }
#endif
    }
    ptext(TAG_ROW, TXT_TAGLINE);
    for (krow = 0; krow < HILL_ROWS; ++krow)
        for (col = 0; col < OSI_COLS; ++col) {
#if OSI_LAYOUT == 48
            top = 8 * krow;                /* the cell's dirt: its eighths from the bottom */
            for (bits = 0, row = 0; row < 8; ++row)
                bits += hpx(col, top + row);
            if (bits)
                pput(HILL_ROW + krow, col, fills[bits], C_YELLOW);
#else
            top = 2 * krow;
            bits = hpx(2 * col, top) | hpx(2 * col + 1, top) << 1 | hpx(2 * col, top + 1) << 2 |
                hpx(2 * col + 1, top + 1) << 3;
            if (bits)
                pput(HILL_ROW + krow, col, quad[bits], C_YELLOW);
#endif
        }
    /* the tanks, the cells over their hills; the arc between */
    for (idx = 0; idx < 2; ++idx) {
        col = idx ? TANK_B : TANK_A;
        krow = (uint8_t)(HILL_ROW + (HILL_PX - hills[col * CELL_W]) / CELL_H - 1);
        pput(krow, col, idx ? 0xF3 : 0xF6, C_BLUE);
    }
    for (col = TANK_A + 1; col < TANK_B; ++col)       /* (a parabola: arc's rows) */
#if OSI_LAYOUT == 48
        if (col & 1)                                /* (every other: the cells are narrow) */
#endif
            pput(arc[col - TANK_A - 1], col, '.', C_BLUE);
    ptext(PRESS_ROW, TXT_PRESS);
#ifdef QUIT_HINT
    ptext(QUIT_ROW, QUIT_HINT);
#endif
}
