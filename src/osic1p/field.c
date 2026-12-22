/*
 * field.c -- the playfield on the Challenger 1P: the store (fld.s) drawn as
 * the character ROM's glyphs, the tanks, the balloon, the HUD's rows.
 *
 * A tank is one of the ROM's six tank characters, the one nearest its
 * barrel's angle ($F7 right, $F6 up-right, $F5 and $F2 up, $F3 up-left,
 * $F4 left), in the cell of its middle and bottom (24x24: of the two cells
 * it may span, the one its body fits; 48x12: the cell nearer its bottom).
 * On a 630 it takes its cell row's sky colour, so no box of a seat's
 * colour stands round it (Checkpoint 1's choice), and the turn's tank
 * blinks inverted (field_mark); with no colour it blinks as a block. Its
 * cell is marked in fld.s's ob, so the store's drawing leaves it alone.
 *
 * The colours of a round: its sky's and its dirt palette's, four bands
 * down the field (field_open: the cell rows' colours for fld.s).
 *
 * This file is in the FIELD overlay (src/osic1p/ovl.s) but for what the
 * resident code calls while the other may be in: the store's start and
 * its columns (net.c's TERRAIN).
 */
#include <stdint.h>
#include <string.h>
#include "field.h"
#include "game.h"
#include "scr.h"
#include "plat.h"
#include "proto.h"
#include "osi.h"
#include "fld.h"

#define OB_BYTES (FIELD_COLS / 8)       /* an ob row's bytes */
#define MARK_GLYPH 0xA1                 /* (no colour: the turn's tank, blinking) */

uint8_t field_up;
uint8_t shake_n;

/* fld.s */
extern uint8_t fld_ob[], fld_skyc[], fld_dirtc[], fld_firec[], fld_star[], fld_mono;
extern const uint8_t fld_vrlo[], fld_vrhi[], fld_band[];   /* a cell row's screen row, band */
extern const uint8_t fld_obrow[], fld_bitm[];   /* its first ob byte; 1 << n */
void fld_render(void);
void fld_dirty(void);
void fld_markall(void);

/* a seat's 630 colour (scr.c's PAL_SEAT rows) */
const uint8_t seat_hue[SEATS] = {
    C_RED, C_GREEN, C_YELLOW, C_BLUE, C_MAGENTA, C_CYAN, C_WHITE,
    C_RED | C_INVERT, C_GREEN | C_INVERT, C_YELLOW | C_INVERT
};

/* the skies (SKY_*), the dirt palettes: four bands down the field */
static const uint8_t skies[7][4] = {
    { C_BLUE, C_BLUE, C_BLUE, C_BLUE },             /* plain */
    { C_PLAIN, C_BLUE, C_BLUE, C_CYAN },            /* gradient */
    { C_PLAIN, C_PLAIN, C_PLAIN, C_BLUE },          /* stars */
    { C_PLAIN, C_WHITE, C_WHITE, C_WHITE },         /* storm */
    { C_BLUE, C_MAGENTA, C_RED, C_YELLOW },         /* sunset */
    { C_PLAIN, C_PLAIN, C_PLAIN, C_RED },           /* cavern */
    { C_PLAIN, C_PLAIN, C_PLAIN, C_PLAIN },         /* black */
};
static const uint8_t dirts[8][4] = {
    { C_GREEN, C_YELLOW, C_YELLOW, C_YELLOW },      /* earth */
    { C_GREEN, C_GREEN, C_GREEN, C_GREEN },         /* grass */
    { C_WHITE, C_WHITE, C_WHITE, C_WHITE },         /* rock */
    { C_RED, C_RED, C_RED, C_RED },                 /* mars */
    { C_YELLOW, C_YELLOW, C_YELLOW, C_YELLOW },     /* sand */
    { C_CYAN, C_CYAN, C_CYAN, C_CYAN },             /* ice */
    { C_MAGENTA, C_MAGENTA, C_MAGENTA, C_MAGENTA },  /* alien */
    { C_YELLOW, C_YELLOW, C_RED, C_RED },           /* lava */
};

/* the tanks as drawn: their cells, glyphs */
static uint8_t dr_on[SEATS], dr_cx[SEATS], dr_cy[SEATS], dr_g[SEATS];
static uint8_t mark_seat = NONE, mark_on;
/* the balloon: its row, first column, length (0: none) */
static uint8_t bl_cy, bl_cx, bl_n;
static uint8_t flash_n;

/* the HUD's rows: 24x24 rows 21-23; 48x12's rows 0 and 1 side by side on
 * row 10, 2 (and the items line's 3) on row 11, the right-hand ones from
 * column 25 (a gap; their column 23, past the screen's edge, is blank:
 * layout.h) */
#define VROW(row) (OSI_VRAM + VFIRST + (row) * VSTRIDE)
#if OSI_LAYOUT == 48
static uint8_t * const hud_row[4] = { VROW(10), VROW(10) + 25, VROW(11), VROW(11) + 25 };
#else
static uint8_t * const hud_row[4] = { VROW(21), VROW(22), VROW(23), VROW(24) };
#endif
#define hud_cell(row, col) (hud_row[row] + (col))

static uint8_t *cell_at(uint8_t col, uint8_t row)
{
    return (uint8_t *)(fld_vrlo[row] | fld_vrhi[row] << 8) + col;
}

#pragma code-name (push, "CODE")
void field_init(void)
{
    fld_init();
    fld_clear();
}

void field_loading(void)
{
}

void field_column(uint16_t col, const uint8_t *entry)
{
    fld_x = col;
    fld_ent = entry;
    fld_col();
}
#pragma code-name (pop)

/* what a drawn pass shows (plat.c, while this overlay is in) */
void field_sync(void)
{
    fld_render();
    if (flash_n && !--flash_n)
        OSI_VCTRL = VCTRL_LAYOUT | (osi_color ? VCTRL_CLR : 0);
}

/* cell (cx, cy): drawn here (1), or the store's again (0) */
static void ob_set(uint8_t col, uint8_t row, uint8_t drawn)
{
    uint8_t *obp = fld_ob + fld_obrow[row] + (col >> 3);
    uint8_t mask = fld_bitm[col & 7];
    if (drawn) {
        *obp |= mask;
        return;
    }
    *obp &= ~mask;
    fld_x = col;
    fld_y = row;
    fld_dirty();
}

static void put_cell(uint8_t col, uint8_t row, uint8_t glyph, uint8_t colour)
{
    uint8_t *cell = cell_at(col, row);
    *cell = glyph;
    if (osi_color)
        cell[OSI_CRAM - OSI_VRAM] = colour;
}

/* the tank character nearest the barrel */
static uint8_t tank_glyph(uint8_t angle)
{
    if (angle < 23)
        return 0xF7;
    if (angle < 68)
        return 0xF6;
    if (angle < 90)
        return 0xF5;
    if (angle < 113)
        return 0xF2;
    if (angle < 158)
        return 0xF3;
    return 0xF4;
}

static void tank_put(uint8_t seat)
{
    uint8_t marked = seat == mark_seat && mark_on;
    put_cell(dr_cx[seat], dr_cy[seat], marked && !osi_color ? MARK_GLYPH : dr_g[seat],
             fld_skyc[dr_cy[seat]] | (marked ? C_INVERT : 0));
}

static void tank_off(uint8_t seat)
{
    uint8_t other;
    if (!dr_on[seat])
        return;
    dr_on[seat] = 0;
    ob_set(dr_cx[seat], dr_cy[seat], 0);
    for (other = 0; other < SEATS; ++other)         /* (another tank in the cell: it stays) */
        if (dr_on[other] && dr_cx[other] == dr_cx[seat] && dr_cy[other] == dr_cy[seat]) {
            ob_set(dr_cx[other], dr_cy[other], 1);
            tank_put(other);
        }
}

void field_tank(uint8_t seat, uint8_t draw)
{
    int16_t xpos;
    uint8_t col, row, bottom, angle;
    if (!draw || !tk[seat].on) {
        tank_off(seat);
        return;
    }
    angle = tk[seat].angle;
    xpos = tk[seat].x;
    if (xpos < 0)
        xpos = 0;
    if (xpos >= FIELD_W)
        xpos = FIELD_W - 1;
#if CELL_W == 2
    /* its two columns xpos-1, xpos: across two cells, the one its body is in */
    col = (uint8_t)xpos >> 1;
    if (xpos && ((uint8_t)(xpos - 1) >> 1) != col && angle >= 90)
        --col;
#else
    col = (uint8_t)xpos;
#endif
    bottom = tk[seat].y ? tk[seat].y - 1 : 0;
    if (bottom >= FIELD_H)
        bottom = FIELD_H - 1;
    row = bottom / CELL_H;
#if CELL_H == 8
    if ((bottom & 7) <= 2 && row)        /* (its glyph'seat bottom 5+ rows below: the cell above) */
        --row;
#endif
    if (dr_on[seat] && (dr_cx[seat] != col || dr_cy[seat] != row))
        tank_off(seat);
    dr_on[seat] = 1;
    dr_cx[seat] = col;
    dr_cy[seat] = row;
    dr_g[seat] = tank_glyph(angle);
    ob_set(col, row, 1);
    tank_put(seat);
}

/* the turn's tank: marked (on: inverted, or the block) or plain */
void field_mark(uint8_t seat, uint8_t marked)
{
    uint8_t was = mark_seat;
    mark_seat = seat;
    mark_on = marked;
    if (was < SEATS && was != seat && dr_on[was])
        tank_put(was);
    if (seat < SEATS && dr_on[seat])
        tank_put(seat);
}

/* the tanks moved: their colours (their rows' skies) follow */
void field_colours(void)
{
    uint8_t seat;
    for (seat = 0; seat < SEATS; ++seat)
        if (dr_on[seat])
            tank_put(seat);
}

void field_open(uint8_t sky, uint8_t pal)
{
    uint8_t row, band, dh;
    scr_up = 0;
    if (sky > 6)
        sky = 0;
    pal &= 7;
    memset(OSI_VRAM, ' ', 0x400);
    memset(OSI_CRAM, C_PLAIN, 0x400);
    memset(fld_ob, 0, FIELD_ROWS * OB_BYTES);
    memset(dr_on, 0, sizeof(dr_on));
    mark_seat = NONE;
    bl_n = 0;
    fld_mono = !osi_color;
    for (row = 0; row < FIELD_ROWS; ++row) {
        band = fld_band[row];
        dh = dirts[pal][band];
        /* (a sky of the dirt's hue would be its rim's dim shade: black) */
        fld_skyc[row] = skies[sky][band] == dh ? C_PLAIN : skies[sky][band];
        fld_dirtc[row] = dh;
        fld_firec[row] = dh == C_RED ? C_YELLOW : C_RED;
        fld_star[row] = 0xFF;
        if (sky == SKY_STARS && row < FIELD_ROWS - 2 && (plat_rand() & 1))
            fld_star[row] = plat_rand() % FIELD_COLS;
    }
    fld_markall();
    field_up = 1;
    fld_render();
}

void field_plot(int16_t xpos, int16_t ypos, uint8_t value)
{
    fld_x = xpos;
    fld_y = ypos;
    fld_v = value;
    fld_plot();
}

uint8_t field_get(int16_t xpos, int16_t ypos)
{
    fld_x = xpos;
    fld_y = ypos;
    return fld_get();
}

void field_swap(int16_t xpos, int16_t ypos, uint8_t from, uint8_t into)
{
    fld_x = xpos;
    fld_y = ypos;
    fld_old = from;
    fld_v = into;
    fld_swap();
}

void field_span(int16_t ypos, int16_t xfrom, int16_t xlast, uint8_t value)
{
    fld_y = ypos;
    fld_x = xfrom;
    fld_x1 = xlast;
    fld_v = value;
    fld_hspan();
}

void field_ellipse(int16_t xpos, int16_t ypos, uint8_t xrad, uint8_t yrad, uint8_t value, uint8_t mode)
{
    fld_ex = xpos;
    fld_ey = ypos;
    fld_erx = xrad;
    fld_ery = yrad;
    fld_v = value;
    fld_emode = mode;
    fld_ellipse();
}

/* the talk: n letters of s over seat's tank (n 0: away) */
void field_balloon(uint8_t seat, const char *text, uint8_t len)
{
    uint8_t idx, col, row;
    for (idx = 0; idx < bl_n; ++idx)
        ob_set(bl_cx + idx, bl_cy, 0);
    bl_n = 0;
    if (!len || seat >= SEATS || !dr_on[seat])
        return;
    if (len > FIELD_COLS)
        len = FIELD_COLS;
    row = dr_cy[seat] ? dr_cy[seat] - 1 : dr_cy[seat] + 1;
    col = dr_cx[seat] > len / 2 ? dr_cx[seat] - len / 2 : 0;
    if (col + len > FIELD_COLS)
        col = FIELD_COLS - len;
    bl_cy = row;
    bl_cx = col;
    bl_n = len;
    for (idx = 0; idx < len; ++idx) {
        ob_set(col + idx, row, 1);
        put_cell(col + idx, row, (uint8_t)text[idx] & 0x7F, C_PLAIN);
    }
}

void __fastcall__ field_sparks(uint16_t seat_kind)
{
    (void)seat_kind;
}

/* a HUD row's text from col, its cells in colour (plain, or the banners'
 * inverse: field_status_hi) */
static uint8_t hud_colour;
static void hud_put(uint8_t row, uint8_t col, const char *text)
{
    uint8_t *cell = hud_cell(row, col);
    uint8_t chr;
    while ((chr = (uint8_t)*text++) != 0 && col++ < SCR_COLS) {
        if (osi_color)
            cell[OSI_CRAM - OSI_VRAM] = hud_colour;
        *cell++ = chr & 0x7F;
    }
}

void field_status(uint8_t row, uint8_t col, const char *text)
{
    hud_colour = C_PLAIN;
    hud_put(row, col, text);
}

void field_status_hi(uint8_t row, uint8_t col, const char *text)
{
    hud_colour = C_PLAIN | C_INVERT;
    hud_put(row, col, text);
}

void field_status_clear(void)
{
    uint8_t row;
    for (row = 0; row < 4; ++row) {
        memset(hud_cell(row, 0), ' ', SCR_COLS);
        memset(hud_cell(row, 0) + (OSI_CRAM - OSI_VRAM), C_PLAIN, SCR_COLS);
    }
}

/* a blast's flash: the 630's colour off a few frames (white on black) */
void field_flash(uint8_t frames)
{
    if (!osi_color || !frames)
        return;
    OSI_VCTRL = VCTRL_LAYOUT;
    flash_n = frames;
}

void field_fire(uint8_t burning)
{
    (void)burning;
}
