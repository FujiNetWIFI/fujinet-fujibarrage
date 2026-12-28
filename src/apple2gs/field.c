/*
 * field.c -- the field (field.h) on the IIgs: the screen itself, 320x176
 * over the HUD's three rows of text (scr.c's scr_hud). The PC's VGA
 * client's src/msdos/field.c, on this machine's engine (fld.s, engine.s).
 *
 * The tanks are in the bitmap, each the CoCo 3's 12 by 6 in its seat's own
 * colour with black treads and a white highlight, yours with a white
 * pennant: shape lists (gen/apple2gs/shapes.s) for fld_dots, taken off by
 * turning their tank pixels back into sky.
 *
 * A round's look is the lines' palettes: the sky shades to the horizon,
 * the dirt darkens down; the fire burns, and a flash is made, by changing
 * colours alone. A field that comes over a text screen is drawn out of
 * sight while the text still shows, then shown whole.
 */
#include <string.h>
#include "game.h"
#include "field.h"
#include "plat.h"
#include "gs.h"

/* fld.s */
extern int16_t fx, fy, fx1, ex, ey;
extern uint8_t fv, fold, erx, ery, emode;
extern const uint8_t *fent;
extern uint16_t fld_n;
#pragma zpsym ("fx")
#pragma zpsym ("fy")
#pragma zpsym ("fx1")
#pragma zpsym ("fv")
#pragma zpsym ("fold")
#pragma zpsym ("fent")
#pragma zpsym ("fld_n")
#pragma zpsym ("ex")
#pragma zpsym ("ey")
#pragma zpsym ("erx")
#pragma zpsym ("ery")
#pragma zpsym ("emode")
void fld_init(void);
void fld_plot(void);
uint8_t fld_get(void);
void fld_swap(void);
void fld_hspan(void);
void fld_cols(void);
void fld_ellipse(void);
void fld_dots(void);

/* gen/apple2gs/shapes.s */
extern const uint8_t tk_body[], tk_dark[], tk_lite[], tk_flag[], tk_barrel[];
#define BARREL_N 8
#define MIRROR   ((uint8_t)-1)          /* past 90 degrees: x becomes -1 - x */
#define LMAX     39                     /* a balloon's characters a line */
#define NFIRE    15                     /* the fire's phases */

uint8_t dsp_shake;                      /* (src/6502/ply.s sets it: this screen doesn't move) */

static int16_t drawn_x[SEATS];
static uint8_t drawn_y[SEATS], drawn_a[SEATS], drawn_on[SEATS], drawn_me[SEATS];
static uint8_t barrel[1 + BARREL_N * 2];
static uint8_t sky_, dirt_, flash_n, fire_on, fire_ph, fire_t;

void field_init(void)
{
    fld_init();
}

/* a whole field is coming (net.c says so at each of its frames): over a
 * text screen, the first frame starts it on sky, unseen; over the field (a
 * resync) it is simply drawn again */
void field_loading(void)
{
    static uint8_t seen;
    if (scr_mode == SCR_FIELD || seen == scr_seq)
        return;
    seen = scr_seq;
    scr_mode = SCR_OTHER;
    gs_shadow(0);
    gs_call(GS_FCLEAR);
}

static void colours(void)
{
    gp0 = sky_;
    gp1 = dirt_;
    gp2 = fire_ph;
    gp3 = flash_n;
    gs_call(GS_FPAL);
}

void field_open(uint8_t sky, uint8_t pal)
{
    sky_ = sky & 7;
    dirt_ = pal & 7;
    flash_n = fire_on = fire_ph = 0;
    memset(drawn_on, 0, sizeof(drawn_on));
    frame_wait();
    if (scr_mode != SCR_FIELD) {
        gs_shadow(0);
        gs_call(GS_FHUD);
        colours();
        gs_call(GS_SHOW);
        scr_mode = SCR_FIELD;
    } else
        colours();
    scr_hud_clear(0);
    scr_hud_clear(1);
    scr_hud_clear(2);
}

void field_columns(uint16_t x, const uint8_t *entry, uint16_t n)
{
    fx = x;
    fent = entry;
    fld_n = n;
    fld_cols();
}

void field_column(uint16_t x, const uint8_t *entry)
{
    field_columns(x, entry, 1);
}

void field_plot(int16_t x, int16_t y, uint8_t v)
{
    fx = x;
    fy = y;
    fv = v;
    fld_plot();
}

uint8_t field_get(int16_t x, int16_t y)
{
    fx = x;
    fy = y;
    return fld_get();
}

void field_swap(int16_t x, int16_t y, uint8_t from, uint8_t to)
{
    fx = x;
    fy = y;
    fold = from;
    fv = to;
    fld_swap();
}

void field_span(int16_t y, int16_t x0, int16_t x1, uint8_t v)
{
    fy = y;
    fx = x0;
    fx1 = x1;
    fv = v;
    fld_hspan();
}

void field_ellipse(int16_t x, int16_t y, uint8_t rx, uint8_t ry, uint8_t v, uint8_t mode)
{
    ex = x;
    ey = y;
    erx = rx ? rx : 1;
    ery = ry > 200 ? 200 : ry ? ry : 1;
    fv = v;
    emode = mode;
    fld_ellipse();
}

/* ---- the tanks ---------------------------------------------------------- */

/* a shape list at (x, y): drawn in colour c, or its tank pixels back to sky */
static void dots(const uint8_t *list, int16_t x, uint8_t y, uint8_t draw, uint8_t c)
{
    fx = x;
    fy = y;
    fent = list;
    fold = draw ? 0xFF : PX_TANK;
    fv = c;
    fld_dots();
}

/* the barrel at angle a (past 90 mirrored) */
static void barrel_at(uint8_t a)
{
    const uint8_t *b = tk_barrel + (uint16_t)(a <= 90 ? a / 5 : (180 - a) / 5) * (BARREL_N * 2);
    uint8_t i;
    barrel[0] = BARREL_N;
    for (i = 0; i < BARREL_N * 2; i += 2) {
        barrel[1 + i] = a <= 90 ? b[i] : (uint8_t)(MIRROR - b[i]);
        barrel[2 + i] = b[i + 1];
    }
}

/* a whole tank at (x, y), its barrel at a: drawn or taken off */
static void sprite(uint8_t s, int16_t x, uint8_t y, uint8_t a, uint8_t me, uint8_t draw)
{
    s += C_SEAT;
    barrel_at(a);
    dots(tk_body, x, y, draw, s);
    dots(tk_dark, x, y, draw, C_BLACK);
    dots(tk_lite, x, y, draw, C_SEAT);
    dots(barrel, x, y, draw, s);
    if (me)
        dots(tk_flag, x, y, draw, C_SEAT);
}

void field_tank(uint8_t s, uint8_t draw)
{
    uint8_t me = s == my_seat;
    if (draw && tk[s].on && drawn_on[s] && drawn_x[s] == tk[s].x && drawn_y[s] == tk[s].y
        && drawn_me[s] == me) {
        if (drawn_a[s] != tk[s].angle) {   /* an aim step: the barrel off, the tank again */
            barrel_at(drawn_a[s]);
            dots(barrel, drawn_x[s], drawn_y[s], 0, 0);
            drawn_a[s] = tk[s].angle;
        }
        sprite(s, tk[s].x, tk[s].y, tk[s].angle, me, 1);   /* (over what was: it mends) */
        return;
    }
    if (drawn_on[s]) {
        sprite(s, drawn_x[s], drawn_y[s], drawn_a[s], drawn_me[s], 0);
        drawn_on[s] = 0;
    }
    if (draw && tk[s].on) {
        drawn_me[s] = me;
        sprite(s, tk[s].x, tk[s].y, tk[s].angle, me, 1);
        drawn_x[s] = tk[s].x;
        drawn_y[s] = tk[s].y;
        drawn_a[s] = tk[s].angle;
        drawn_on[s] = 1;
    }
}

/* the tanks' colours are in the bitmap */
void field_colours(void)
{
}

/* ---- the HUD: the text's last three rows -------------------------------- */

void field_status(uint8_t row, uint8_t col, const char *s)
{
    scr_hud(row, col, s, 0);
}

void field_status_hi(uint8_t row, uint8_t col, const char *s)
{
    scr_hud(row, col, s, 1);
}

void field_name(uint8_t row, uint8_t col, uint8_t n, uint8_t seat)
{
    scr_hud_name(row, col, n, seat);
}

void field_status_clear(void)
{
    scr_hud_clear(0);
    scr_hud_clear(1);
    scr_hud_clear(2);
}

/* ---- a tank's talk: a balloon over it, what it covers put back after ------ */

static uint8_t kept, k_y, k_h, k_x, k_n;

static void keep_box(uint8_t back)
{
    gp0 = k_y;
    gp1 = k_x;
    gp2 = k_n;
    gp3 = k_h;
    gp4 = back;
    gs_call(GS_KEEP);
}

static void line_at(uint8_t y, const char *t, uint8_t n)
{
    gp0 = y;
    gp1 = (uint16_t)t;
    gp3 = n;
    gp4 = k_x + 1;
    gs_call(GS_LINE);
}

void field_balloon(uint8_t s, const char *t, uint8_t n)
{
    uint8_t len, i;
    int16_t x, w;
    if (kept) {
        keep_box(1);
        kept = 0;
    }
    if (!n || s >= SEATS)
        return;
    if (n > MAX_TALK)
        n = MAX_TALK;
    len = n > LMAX ? (uint8_t)((n + 1) >> 1) : n;
    k_h = n > LMAX ? 18 : 10;
    w = (int16_t)len * 8 + 4;
    x = tk[s].x - (w >> 1);
    if (x < 0)
        x = 0;
    if (x + w > FIELD_W)
        x = FIELD_W - w;
    x &= ~1;
    i = (uint8_t)(TANK_H + 6 + k_h);
    k_y = tk[s].y > i ? (uint8_t)(tk[s].y - i) : 0;
    k_x = (uint8_t)(x >> 1);
    k_n = (uint8_t)(w >> 1);
    keep_box(0);
    kept = 1;
    for (i = 0; i < k_h; ++i)
        field_span((int16_t)k_y + i, x, x + w - 1, PX_TANK);
    line_at((uint8_t)(k_y + 1), t, len);
    if (n > len)
        line_at((uint8_t)(k_y + 9), t + len, (uint8_t)(n - len));
}

/* ---- flash, fire: colours alone ------------------------------------------- */

void field_flash(uint8_t frames)
{
    flash_n = frames;
    colours();
}

void field_fire(uint8_t on)
{
    if (on == fire_on)
        return;
    fire_on = on;
    if (!on) {
        fire_ph = 0;
        gp2 = 0;
        gs_call(GS_FIRE);
    }
}

/* d jiffies have gone (plat.c): the flash's frames, the fire a step every 4 */
void field_tick(uint8_t d)
{
    if (flash_n) {
        flash_n = d < flash_n ? (uint8_t)(flash_n - d) : 0;
        if (!flash_n)
            colours();
    }
    if (fire_on) {
        fire_t = (uint8_t)(fire_t + (d > 4 ? 4 : d));
        if (fire_t >= 4) {
            fire_t -= 4;
            if (++fire_ph == NFIRE)
                fire_ph = 0;
            gp2 = fire_ph;
            gs_call(GS_FIRE);
        }
    }
}
