/*
 * play.c -- the field: the tanks as the STATE has them, the status rows,
 * aiming on our turn, and each shot's SCRIPT played (docs/PROTOCOL.md).
 *
 * The script player is server/internal/view's, op for op: each frame
 * every track, blast and settle moves a step, then the ops due that frame
 * run. Frames are the clock: a frame that took too long to draw is caught
 * up (steps run, the drawing only of the last), so the shot keeps the
 * server's time on every machine.
 */
#include <string.h>
#include "game.h"
#include "layout.h"
#include "field.h"
#include "input.h"
#include "plat.h"
#include "sound.h"
#ifdef ZX_STATS
extern uint16_t zs_states, zs_huds;     /* (src/zxspectrum/stats.asm) */
#endif

#ifdef __ATARI__                        /* (the 5200's keypad stands in: its input.c) */
#define CONSOL (*(volatile uint8_t *)0xD01F)
#define CONSOL_KEYS() (~CONSOL & 7)     /* START, SELECT, OPTION held */
#else
#define CONSOL_KEYS() 0                 /* (none: the keys do it) */
#endif

tank_t tk[SEATS];
uint8_t my_seat = NONE;

/* ---- the STATE's tanks ------------------------------------------------------ */

static uint8_t nlen(const char *s, uint8_t max)
{
    uint8_t n = 0;
    while (n < max && s[n])
        ++n;
    return n;
}

#if defined(__ATARI5200__) || defined(__ATARI7800__) || defined(__NES__)  /* (the core's, not the field's bank: its */
#pragma code-name (push, "CODE")        /* callers, net.c's TERRAIN among them, pass pointers */
#endif                                  /* into their own banks or run with another in) */
#if !defined(__H89__) && !defined(__OSIC1P__)   /* (theirs is in plat.c: resident, net.c calls it) */
uint16_t entry_len(const uint8_t *e)
{
    return *e <= T_EMPTY ? 1 : 1 + 2 * (*e - T_SPANS);
}
#endif
#if defined(__ATARI5200__) || defined(__ATARI7800__) || defined(__NES__)
#pragma code-name (pop)
#endif

static uint8_t in_script;
#ifdef __CC65__
#pragma bss-name (push, "HIGH")
#endif
static uint8_t energy[SEATS];
#ifdef __CC65__
#pragma bss-name (pop)
#endif

/* the tanks as the STATE has them: those that changed redrawn */
static void tanks_from_state(uint8_t all)
{
    uint8_t s, moved = 0, on, y, a;
    int16_t x;
    for (s = 0; s < SEATS; ++s) {
        on = KIND(s) != KIND_EMPTY && ALIVE(s);
        x = (int16_t)PL16(s, P_X);
        y = PL(s, P_Y);
        a = PL(s, P_ANGLE);
        energy[s] = PL(s, P_ENERGY);
        if (all || on != tk[s].on || x != tk[s].x || y != tk[s].y || a != tk[s].angle) {
            if (on != tk[s].on || x != tk[s].x || y != tk[s].y) {
                moved = 1;
                if (tk[s].on)
                    field_tank(s, 0);       /* (a drive: from where it was) */
            }
            tk[s].on = on;
            tk[s].x = x;
            tk[s].y = y;
            tk[s].angle = a;
            field_tank(s, 1);
        }
    }
    if (moved || all)
        field_colours();
}

/* ---- the status rows ------------------------------------------------------ */

#ifdef __CC65__
#pragma bss-name (push, "PMGFREE")
#endif
static char line[LINE_BUF];
#ifdef __CC65__
#pragma bss-name (pop)
#endif

static void put(uint8_t col, const char *s)
{
    while (*s && col < SCR_COLS)
        line[col++] = *s++;
}

#ifdef SCR_INK
/* a label (its characters' bit 7: the label ink, scr.h) */
static void put_l(uint8_t col, const char *s)
{
    while (*s && col < SCR_COLS)
        line[col++] = *s++ | 0x80;
}
#define PUT_L put_l
#else
#define PUT_L put
#endif
#ifdef SCR_NAMES
/* the row being built has seat s's name at col c: name_out gives it to
 * field_name with the row, then forgets it */
static uint8_t nm_c, nm_n, nm_s;
static void name_here(uint8_t c, uint8_t s)
{
    nm_c = c;
    nm_n = nlen(NAME(s), NAME_LEN);
    nm_s = s;
}
static void name_out(uint8_t row)
{
    field_name(row, nm_c, nm_n, nm_s);
    nm_n = 0;
}
#define NAME_HERE(c, s) name_here(c, s)
#define NAME_OUT(row) name_out(row)
#else
#define NAME_HERE(c, s)
#define NAME_OUT(row)
#endif

static void putn(uint8_t col, uint16_t v)
{
    char b[6];
    numstr(b, v);
    put(col, b);
}

static uint8_t aim_a;
static uint16_t aim_p;
static uint8_t my_turn, weapon;

/* the items line (OPTION): what is open, the item, guidance and its target */
enum { M_OFF, M_ITEM, M_TARGET, M_DRIVE };
static uint8_t menu, item, guide = I_NONE, target = NO_SEAT;

static uint8_t defending(void)
{
    return st[OFF_PHASE] == PH_DEFENSE && my_seat < SEATS &&
           (PL(my_seat, P_FLAGS) & (PF_DEFENSE | PF_DONE)) == PF_DEFENSE;
}

/* ---- your turn, the defence window: what stands out ------------------------ */

#define BANNER_J 180                    /* YOUR TURN! flashes this long */
#define REMIND_J 600                    /* idle this long on your turn: the cue again */
#ifndef TXT_DEFENCES
#define TXT_DEFENCES "SET UP DEFENCES, RETURN: DONE"
#endif

/* one HUD field flashes (inverse and back, 16 jiffies each): the banner
 * (row 2, "YOUR TURN!") or the defence window's prompt (row 1) */
enum { FL_NONE, FL_BANNER, FL_DEFENCE };
static uint8_t fl_kind, fl_lit, def_open;
static uint16_t turn_at, idle_at;

#ifdef RING_LATE
/* more than RING_LATE frames behind: no rings, no sparks (src/z80/pt.asm
 * reads ply_late), the damage's HUD put off to the segment's end */
uint8_t ply_late;
#define late ply_late
static uint8_t hud_owed;
#endif
static void hud(void);
static void flash_frame(void)
{
    uint8_t lit, row, col;
    const char *t;
    if (fl_kind == FL_BANNER) {
        if (!my_turn || (uint16_t)(frame_count - turn_at) >= BANNER_J) {
            fl_kind = FL_NONE;
            hud();                      /* (its usual words) */
            return;
        }
#if ITEMS_ROW == 2
        if (menu)
            return;                     /* (row 2 is the items line) */
#endif
        row = 2;
        col = HUD_MSG_C;
        t = "YOUR TURN!";
    } else if (fl_kind == FL_DEFENCE) {
        if (!defending()) {
            fl_kind = FL_NONE;
            return;
        }
        row = 1;
        col = 0;
        t = "SET UP DEFENCES";
    } else
        return;
    lit = !(frame_count & 16);
    if (lit == fl_lit)
        return;
    fl_lit = lit;
    if (lit)
        field_status_hi(row, col, t);
    else
        field_status(row, col, t);
}

/* the turn's arrow: blinking over the tank whose turn it is (ours, when
 * everyone aims and we haven't fired); off the field before any script */
static uint8_t mk_seat = NONE, mk_on;
static int16_t mk_x, mk_y;
static uint16_t mk_at;

/* a down arrow, 5, 3 and 1 pixels wide: fire over sky (only sky changes) */
static void mk_draw(uint8_t on)
{
#ifdef FIELD_MARK                       /* (the C1P: its tank character inverted) */
    field_mark(mk_seat, on);
#else
    uint8_t from = on ? PX_SKY : PX_FX, to = on ? PX_FX : PX_SKY, r;
    int8_t c;
    for (r = 0; r < 3; ++r)
        for (c = r - 2; c <= 2 - r; ++c)
            field_swap(mk_x + c, mk_y + r, from, to);
#endif
    mk_on = on;
}

static void turn_mark(uint8_t s)
{
    if (s >= SEATS || !tk[s].on)
        s = NONE;
    if (mk_seat != NONE && (s != mk_seat || tk[s].x != mk_x || tk[s].y - MARK_UP != mk_y)) {
        if (mk_on)
            mk_draw(0);
        mk_seat = NONE;
    }
    if (s == NONE)
        return;
    if (mk_seat == NONE) {
        mk_seat = s;
        mk_x = tk[s].x;
        mk_y = tk[s].y - MARK_UP;
        mk_at = frame_count;
        mk_draw(1);
        return;
    }
    if ((uint16_t)(frame_count - mk_at) >= 15) {
        mk_at = frame_count;
        mk_draw(!mk_on);
    }
}

/* the items line (OPTION) into line: what is open, the item, guidance and
 * its target */
static void items_line(void)
{
    char nm[17];
    memset(line, ' ', SCR_COLS);
    switch (menu) {
    case M_ITEM:
        cat_name(cat_item(item) + 6, nm, ITM_NAME_N);
        put(0, nm);
        PUT_L(ITM_X_C, "X");
        putn(ITM_X_C + 1, INV(item));
        if (item == I_PARACHUTE || item == I_IMPACT_FUSE)
            put(ITM_ON_C, PL(my_seat, P_FLAGS) & (item == I_PARACHUTE ? PF_CHUTE : PF_FUSE) ? "ON" : "OFF");
        PUT_L(ITM_USE_C, TXT_ITM_USE);
        break;
    case M_TARGET:
        PUT_L(0, "TARGET");
        memcpy(line + TGT_NAME_C, NAME(target), nlen(NAME(target), NAME_LEN));
        NAME_HERE(TGT_NAME_C, target);
        PUT_L(ITM_ON_TGT_C, TXT_ITM_ON);
        break;
    default:
        PUT_L(0, TXT_ITM_DRIVE);
        putn(ITM_FUEL_C, INV(I_FUEL));
        PUT_L(ITM_DONE_C, TXT_ITM_DONE);
    }
}

static void hud(void)
{
    uint8_t s = st[OFF_TURN];
    int16_t w = (int16_t)LE16(st + OFF_WIND);
    char nm[17];
    ZS_SAVE
    ZS_PH(ZS_HUD);
#ifdef ZX_STATS
    ++zs_huds;
#endif
    fl_lit = 0;                         /* (all of it in plain text again) */
    if (s == NO_SEAT || s >= SEATS)
        s = my_seat < SEATS ? my_seat : 0;
    memset(line, ' ', SCR_COLS);
    line[SCR_COLS] = 0;
    memcpy(line, NAME(s), nlen(NAME(s), NAME_LEN));
    NAME_HERE(0, s);
    PUT_L(HUD_ANG_L, TXT_ANGLE);
    putn(HUD_ANG_C, my_turn && s == my_seat ? aim_a : PL(s, P_ANGLE));
    PUT_L(HUD_POW_L, TXT_POWER);
    putn(HUD_POW_C, my_turn && s == my_seat ? aim_p : PL16(s, P_POWER));
    PUT_L(HUD_E_L, "E");
    putn(HUD_E_C, energy[s]);
    NAME_OUT(0);
    field_status(0, 0, line);
    memset(line, ' ', SCR_COLS);
    if (defending()) {                  /* the defence window: what to do */
        put(0, TXT_DEFENCES);
        putn(HUD_TIMER_C, st[OFF_TIMER]);
    } else {
        cat_name(cat_item(my_turn && s == my_seat ? weapon : PL(s, P_WEAPON)) + 6, nm, HUD_WPN_N);
        put(0, nm);
        if (s == my_seat && weapon != I_MINI_MISSILE) {
            PUT_L(HUD_X_C, "X");
            putn(HUD_X_C + 1, INV(weapon));
        }
        PUT_L(HUD_WIND_C, "WIND");
        if (w < 0) {
            put(HUD_DIR_C, "<");
            w = -w;
        } else if (w > 0)
            put(HUD_DIR_C, ">");
        putn(HUD_WV_C, (uint16_t)w);
#if ITEMS_ROW == 2
        if (menu)
            putn(HUD_TIMER_C, st[OFF_TIMER]);    /* (row 2 is the items line) */
#endif
    }
    field_status(1, 0, line);
    memset(line, ' ', SCR_COLS);
    PUT_L(0, TXT_ROUND);
    putn(HUD_RD_C, st[OFF_ROUND]);
    PUT_L(HUD_OF_C, TXT_OF);
    putn(HUD_RDS_C, st[OFF_ROUNDS]);
#if ITEMS_ROW == 2
    if (menu)
        items_line();
    else
#endif
    {
        if (defending())
            PUT_L(HUD_MSG_C, TXT_ITEMS);
        else if (my_turn)
            put(HUD_MSG_C, fl_kind == FL_BANNER ? "YOUR TURN!" : TXT_AIM_FIRE);
        else if (st[OFF_PHASE] == PH_AIM && st[OFF_TURN] < SEATS) {
            memcpy(line + HUD_MSG_C, NAME(st[OFF_TURN]), nlen(NAME(st[OFF_TURN]), NAME_LEN));
            NAME_HERE(HUD_MSG_C, st[OFF_TURN]);
            put(HUD_MSG_C + nlen(NAME(st[OFF_TURN]), NAME_LEN), " AIMS");
        } else if (st[OFF_PHASE] == PH_AIM)
            put(HUD_MSG_C, "EVERYONE AIMS");
        if (!defending())
            putn(HUD_TIMER_C, st[OFF_TIMER]);    /* (defending: row 1 has it) */
    }
    NAME_OUT(2);
    field_status(2, 0, line);
#if ITEMS_ROW == 3
    if (menu) {                         /* its own row (talk's, in a script) */
        items_line();
        NAME_OUT(3);
        field_status(3, 0, line);
    } else if (!in_script) {
        memset(line, ' ', SCR_COLS);
        field_status(3, 0, line);
    }
#endif
    ZS_BACK;
}

/* an aim step changes two numbers of the first row: those alone (a whole
 * HUD is slow on a 1 MHz machine), each padded over the last */
static void hud_num(uint8_t col, uint16_t v, uint8_t w)
{
    char b[6];
    uint8_t n;
    numstr(b, v);
    for (n = (uint8_t)strlen(b); n < w; ++n)
        b[n] = ' ';
    b[n] = 0;
    field_status(0, col, b);
}

static void hud_aim(void)
{
    hud_num(HUD_ANG_C, aim_a, 3);
    hud_num(HUD_POW_C, aim_p, 4);
}

/* ---- entering the field, and the STATE changing ------------------------- */

static void turn_check(void);

void play_enter(void)
{
    in_script = 0;
    my_turn = 0;
    fl_kind = FL_NONE;
    def_open = 0;
    mk_seat = NONE;                     /* (the field is drawn afresh: no arrow) */
    memset(tk, 0, sizeof(tk));
    field_open(st[OFF_SKY], st[OFF_PALETTE]);
    tanks_from_state(1);
    turn_check();                       /* (a round may open on our turn) */
    hud();
}

static uint8_t is_my_turn(void)
{
    if (my_seat >= SEATS || st[OFF_PHASE] != PH_AIM || !ALIVE(my_seat))
        return 0;
    if (st[OFF_TURN] == my_seat)
        return 1;
    return st[OFF_TURN] == NO_SEAT && !(PL(my_seat, P_FLAGS) & PF_DONE);
}

/* our turn begins: the aim as the server has it, the cue, YOUR TURN! */
static void turn_check(void)
{
    uint8_t t = is_my_turn();
    if (t && !my_turn) {
        aim_a = PL(my_seat, P_ANGLE);
        aim_p = PL16(my_seat, P_POWER);
        weapon = PL(my_seat, P_WEAPON);
        snd_cue(UI_TURN, 0);
        turn_at = idle_at = frame_count;
        fl_kind = FL_BANNER;
    }
    my_turn = t;
}

void play_state(void)
{
    if (in_script)
        return;
#ifdef ZX_STATS
    ++zs_states;
#endif
    ZS_PH(ZS_STATE);
    tanks_from_state(net_terrain);
    net_terrain = 0;
    turn_check();
    hud();
}

/* ---- aiming --------------------------------------------------------------- */

static uint8_t held_n, sent_a, last_send;
static uint16_t sent_p;
static uint8_t consol_prev;

static void next_weapon(void)
{
    uint8_t w = weapon;
    do {
        if (++w >= N_WEAPONS)
            w = 0;
    } while (w != I_MINI_MISSILE && !INV(w) && w != weapon);
    weapon = w;
    snd_cue(UI_SELECT, 0);
    net_act(ACT_WEAPON, &weapon, 1);
}

/* the next item owned from i (the Defense Computer works by itself) */
static uint8_t next_item(uint8_t i, int8_t d)
{
    uint8_t n;
    for (n = 0; n < N_ITEMS - N_WEAPONS; ++n) {
        i += d;
        if (i < N_WEAPONS)
            i = N_ITEMS - 1;
        else if (i >= N_ITEMS)
            i = N_WEAPONS;
        if (INV(i) && i != I_DEFENSE_COMPUTER &&
            (!defending() || (i >= I_PARACHUTE && i <= I_SUPER_DEFLECTOR) || i == I_IMPACT_FUSE))
            return i;                   /* (the defence window: defences alone) */
    }
    return I_NONE;
}

static uint8_t next_target(uint8_t t, int8_t d)
{
    uint8_t n;
    for (n = 0; n < SEATS; ++n) {
        t += d;
        if (t >= SEATS)
            t = d < 0 ? SEATS - 1 : 0;
        if (t != my_seat && tk[t].on)
            return t;
    }
    return NO_SEAT;
}

/* an arrow over the target */
static void mark(uint8_t on)
{
    int8_t k;
    if (target >= SEATS)
        return;
    for (k = -1; k <= 1; ++k)
        field_swap(tk[target].x + k, I16(tk[target].y) - TANK_H - 4 + (k ? 0 : 1),
                   on ? PX_SKY : PX_FX, on ? PX_FX : PX_SKY);
}

static uint8_t dir_prev, drive_n;

/* ESC on the field: closes the items line if it is open (1), else 0 */
uint8_t play_esc(void)
{
    if (!menu)
        return 0;
    mark(0);
    menu = M_OFF;
    hud();
    return 1;
}

/* the items line has the stick and the button */
static void items_frame(uint8_t close)
{
    uint8_t d = inp_dir, e = d & ~dir_prev, a, was = menu, it = item, t = target;
    int8_t step = e & IN_LEFT ? -1 : e & IN_RIGHT ? 1 : 0;
    dir_prev = d;
    if (close) {
        mark(0);
        menu = M_OFF;
    } else if (menu == M_ITEM) {
        if (step) {
            item = next_item(item, step);
            snd_cue(UI_TICK, 0);
        }
        if (ev_btn) {
            snd_cue(UI_SELECT, 0);
            if (item <= I_AUTOPILOT && !defending()) {
                guide = item;
                target = next_target(target, 1);
                menu = M_TARGET;
                mark(1);
            } else if (item == I_FUEL && !defending())
                menu = M_DRIVE;
            else {
                net_act(ACT_USE, &item, 1);
                if (item != I_PARACHUTE && item != I_IMPACT_FUSE && !defending())
                    menu = M_OFF;       /* (defending: more to set up) */
            }
        }
    } else if (menu == M_TARGET) {
        if (step) {
            mark(0);
            target = next_target(target, step);
            mark(1);
            snd_cue(UI_TICK, 0);
        }
        if (ev_btn) {
            mark(0);
            menu = M_OFF;
            snd_cue(UI_SELECT, 0);
        }
    } else {
        if (d & (IN_LEFT | IN_RIGHT)) {
            if (!(drive_n++ & 7)) {
                a = (d & IN_RIGHT) != 0;
                net_act(ACT_DRIVE, &a, 1);
            }
        } else
            drive_n = 0;
        if (ev_btn)
            menu = M_OFF;
    }
    if (menu != was || item != it || target != t || ev_btn)
        hud();                          /* (only then: it takes frames) */
}

void play_frame(void)
{
    uint8_t d, step, args[6], c, def, opt;
    ZS_PH(ZS_AIM);
    if (net_terrain) {
        tanks_from_state(1);
        net_terrain = 0;
    }
    turn_mark(my_turn ? my_seat : st[OFF_PHASE] == PH_AIM ? st[OFF_TURN] : NONE);
    flash_frame();
    def = defending();
    if (!def)
        def_open = 0;
    else if (!def_open) {               /* the window opens: its items line, at once */
        def_open = 1;
        snd_cue(UI_TURN, 0);
        fl_kind = FL_DEFENCE;
        item = next_item(N_ITEMS - 1, 1);
        if (item != I_NONE) {
            menu = M_ITEM;
            dir_prev = inp_dir;
        }
        hud();
    }
    if (my_turn) {                      /* idle on our turn: the cue again */
        if (inp_dir || ev_btn || ev_key)
            idle_at = frame_count;
        else if ((uint16_t)(frame_count - idle_at) >= REMIND_J) {
            idle_at = frame_count;
            snd_cue(UI_TURN, 0);
        }
    }
    c = CONSOL_KEYS();
    opt = ((c & 4) && !(consol_prev & 4)) || ev_key == 'I';
    if (!my_turn && !def) {
        if (menu) {
            mark(0);
            menu = M_OFF;
        }
        consol_prev = c;
        return;
    }
    if (def && ev_key == KEY_RETURN) {  /* the defence window: done */
        mark(0);
        menu = M_OFF;
        consol_prev = c;
        net_act(ACT_DONE, 0, 0);
        snd_cue(UI_GO, 0);
        hud();
        return;
    }
    if (menu) {
        consol_prev = c;
        items_frame(opt);
        return;
    }
    if (opt) {                          /* the items line */
        consol_prev = c;
        item = next_item(N_ITEMS - 1, 1);
        if (item == I_NONE)
            snd_cue(UI_ERROR, 0);
        else {
            menu = M_ITEM;
            dir_prev = inp_dir;
            hud();
        }
        return;
    }
    if (def) {                          /* the defence window: items only */
        consol_prev = c;
        return;
    }
    d = inp_dir;
    if (d)
        ++held_n;
    else
        held_n = 0;
    step = held_n > 40 ? 4 : held_n > 15 ? 2 : 1;
    if (d && (held_n == 1 || held_n > 15 || (held_n & 3) == 0)) {
        if ((d & IN_LEFT) && aim_a < 180)
            aim_a = aim_a + step > 180 ? 180 : aim_a + step;
        if ((d & IN_RIGHT) && aim_a > 0)
            aim_a = aim_a < step ? 0 : aim_a - step;
        if ((d & IN_UP) && aim_p < U16(energy[my_seat]) * 10u)
            aim_p += step * 5;
        if ((d & IN_DOWN) && aim_p > 0)
            aim_p = aim_p < step * 5u ? 0 : aim_p - step * 5;
        if (aim_p > U16(energy[my_seat]) * 10u)
            aim_p = U16(energy[my_seat]) * 10u;
        tk[my_seat].angle = aim_a;
        field_tank(my_seat, 1);
        hud_aim();
    }
    if ((c & 2) && !(consol_prev & 2))
        next_weapon();                  /* SELECT */
    consol_prev = c;
    if (ev_key == 'W' || ev_key == 9)
        next_weapon();
    if ((uint8_t)(frame_count - last_send) >= 8 && (aim_a != sent_a || aim_p != sent_p)) {
        args[0] = aim_a;
        args[1] = (uint8_t)aim_p;
        args[2] = aim_p >> 8;
        net_act(ACT_AIM, args, 3);
        sent_a = aim_a;
        sent_p = aim_p;
        last_send = (uint8_t)frame_count;
    }
    if (ev_btn) {
        args[0] = aim_a;
        args[1] = (uint8_t)aim_p;
        args[2] = aim_p >> 8;
        args[3] = weapon;
        args[4] = guide;
        args[5] = target;
        net_act(ACT_FIRE, args, 6);
        guide = I_NONE;
        target = NO_SEAT;
        my_turn = 0;
        hud();
    }
}

/* ---- the script player ------------------------------------------------------ */

/* the player (ply.h) plays the timeline; the ops about tanks, talk, damage
 * and sound come here (c_op), their arguments read at ply_pc */
#include "ply.h"

static uint8_t talk_seat = NONE, talk_left, talk_n, talk_i;
static uint8_t recolour;        /* tanks moved: their colours at the next draw
                                 * (once a frame: five falls in one frame were
                                 * five DLI rebuilds, a second of frozen field) */

static uint8_t rd8(void)
{
    return script[ply_pc++];
}

static int16_t rd16(void)
{
    int16_t v = (int16_t)LE16A(script, ply_pc);
    ply_pc += 2;
    return v;
}

static void talk_end(void)
{
    field_balloon(talk_seat, 0, 0);
    talk_seat = NONE;
    snd_blip(0);
}

/* a frame of talk: a blip a letter, then the balloon goes */
void c_anim(void)
{
    if (talk_seat == NONE)
        return;
    if (talk_i < talk_n) {
        snd_blip(20 + (talk_seat << 2) + (talk_i & 3) * 3);
        ++talk_i;
    } else
        snd_blip(0);
    if (!--talk_left)
        talk_end();
}

/* tank s moved or turned: drawn again (rd: its x, y and angle from the op) */
static void tank_at(uint8_t s, uint8_t angle)
{
    field_tank(s, 0);
    tk[s].x = rd16();
    tk[s].y = rd8();
    if (angle)
        tk[s].angle = rd8();
    field_tank(s, 1);
    recolour = 1;
}

void __fastcall__ c_op(uint8_t o)
{
    uint8_t s = rd8(), n;
    if (s >= SEATS && o != OP_SOUND && o != OP_FLASH)
        s = NONE;
    switch (o) {
    case OP_TALK:
        n = rd8();
        if (s != NONE && tk[s].on) {
            field_balloon(s, (const char *)script + ply_pc, n);
            talk_seat = s;
            talk_n = n;
            talk_i = 0;
            talk_left = 120;
        }
        ply_pc += n;
        break;
    case OP_SOUND:
        snd_cue(s, rd8());
        break;
    case OP_SHIELD:
        n = rd8();
        ++ply_pc;
        if (s != NONE)
            field_sparks(SEATKIND(s, n + 8));
        break;
    case OP_DAMAGE:
        rd8();
        n = rd8();
        if (s != NONE)
            energy[s] = n;
#ifdef RING_LATE
        if (late) {
            hud_owed = 1;
            break;
        }
#endif
        hud();
        break;
    case OP_FALL:
        if (s != NONE)
            tank_at(s, 0);
        else
            ply_pc += 3;
        ply_pc += 2;
        break;
    case OP_DEATH:
        n = rd8();
        if (s != NONE) {
            field_tank(s, 0);
            tk[s].on = 0;
            recolour = 1;
            field_sparks(SEATKIND(s, n));
        }
        break;
    case OP_TANK:
        if (s != NONE)
            tank_at(s, 1);
        else
            ply_pc += 4;
        break;
    case OP_FLASH:
        field_flash(rd8());
        break;
    case OP_FIRE:
        n = rd8();
        if (s != NONE) {
            tk[s].angle = n;
            field_tank(s, 1);
            if (talk_seat == s)
                talk_end();
        }
        ply_pc += 3;
        break;
    }
}

#if defined(__H89__) || defined(RING_READY)
/* A blast's rings are redrawn whole each frame its radius changes; on the H89
 * (a Z80 that costs seconds for a big one, and the line can show ~16 bytes a
 * frame anyway) they are drawn when the client is not behind, and no more than
 * every third frame: each ring holds the one before, and the blast's end is
 * the script's, not the rings'. */
#ifdef __H89__
static uint8_t late;
#endif
static uint16_t ring_at;
#endif

/* draw what moved: the blasts at their size now; the whistle */
static void draw(void)
{
    uint8_t f;
#ifdef __H89__
    if (!late && (uint16_t)(frame_count - ring_at) >= 3) {
        ring_at = frame_count;
        ply_draw();
    }
#elif defined(RING_READY)
    /* (the SMS, the Adam: a blast grows once its last size is on the screen, or
     * every RING_MAX frames; drawn every frame, its cells were always behind) */
#ifdef RING_LATE
    /* (the Spectrum: none at all while far behind: the store's rings cost more
     * than its frames) */
    if (!late && (RING_READY() || (uint16_t)(frame_count - ring_at) >= RING_MAX)) {
#else
    if (RING_READY() || (uint16_t)(frame_count - ring_at) >= RING_MAX) {
#endif
        ring_at = frame_count;
        ply_draw();
    }
#else
    ply_draw();
#endif
    if (recolour) {
        recolour = 0;
        field_colours();
    }
    f = trk_fall();
    if (talk_seat == NONE)
        snd_whistle(f != 0, 16 + (f >> 2));
}

/* the script's end: anything still going finishes now */
static void script_end(void)
{
    uint8_t i;
    for (i = 0; i < 16; ++i)
        trk_stop(i);
    ops_beams_off();
    if (talk_seat != NONE)
        field_balloon(talk_seat, 0, 0);
    talk_seat = NONE;
    field_fire(0);
    snd_whistle(0, 0);
    snd_blip(0);
    in_script = 0;
    net_terrain = 1;                    /* settles cut through tanks: all again */
}

#ifdef H89_STATS
/* for a rig: the jiffies the segments took to play, and the script frames they
 * were (more jiffies than frames: the client is behind) */
#ifdef ZX_STATS                         /* (the Spectrum's: src/zxspectrum/stats.asm, below its program) */
extern uint16_t h89_seg_real, h89_seg_frames, h89_seg_n;
#else
uint16_t h89_seg_real, h89_seg_frames, h89_seg_n;
uint16_t h89_seg_log[32][3];            /* the last 32: jiffies, script frames, bytes */
#endif
static uint16_t seg_f0;
#endif

/* play the segment in script[] (seg_len bytes) to its end */
void play_segment(void)
{
    uint8_t last, behind;
#ifdef H89_STATS
    uint16_t t0 = frame_count;
    seg_f0 = h89_seg_frames;
#endif
    in_script = 1;
    my_turn = 0;
    turn_mark(NONE);                    /* (no arrow in the field a script plays on) */
    if (seg_no == 0)                    /* a new shot */
        ply_reset();
    ply_pc = 0;
    ply_done = 0;
    hud();
    last = vbi_count;
    while (!ply_done) {
        ZS_PH(ZS_WAIT);
        while ((behind = (uint8_t)(vbi_count - last)) == 0)
            ;
        ZS_PH(ZS_PLAYER);
#ifdef __H89__
        late = behind > 1;
#elif defined(RING_LATE)
        late = behind > RING_LATE;
#endif
        if (behind > PLY_CATCHUP)
            behind = PLY_CATCHUP;
        last += behind;
#ifdef H89_STATS
        h89_seg_frames += behind;
#endif
#ifdef PLY_STEPS
        ply_steps(behind);              /* (the Spectrum: the player is FAR, one call a pass) */
#else
        while (behind--) {
            ply_step();
            if (ply_done)
                break;
        }
#endif
        draw();
    }
    ZS_PH(ZS_OTHER);
#ifdef RING_LATE
    late = 0;
    if (hud_owed) {
        hud_owed = 0;
        hud();
    }
#endif
    ply_end();
#ifdef H89_STATS
    h89_seg_real += (uint16_t)(frame_count - t0);
#ifndef ZX_STATS                        /* (the Spectrum's probe reads the sums each frame) */
    {
        uint16_t *l = h89_seg_log[h89_seg_n & 31];
        l[0] = (uint16_t)(frame_count - t0);
        l[1] = h89_seg_frames - seg_f0;
        l[2] = seg_len;
    }
#endif
    ++h89_seg_n;
#endif
    if (seg_flags & S_LAST_SEG)
        script_end();
}

/* a TERRAIN came while a script was under way: the server stopped waiting
   for our D and left the shot behind. The script ends here (1 if so), and
   the caller takes the field as not ours: all of it comes again. */
uint8_t play_skip(void)
{
    if (!in_script)
        return 0;
    script_end();
    return 1;
}

void play_script(void)
{
    uint8_t i;
    if (seg_flags & S_HOLD) {
        net_hold();
        snd_full(1);
    }
    play_segment();
    if (seg_flags & S_HOLD) {
        for (i = 0; i < 40 && snd_busy(); ++i)  /* a blast's tail first */
            frame_wait();
        snd_full(0);
    }
    net_done();
}
