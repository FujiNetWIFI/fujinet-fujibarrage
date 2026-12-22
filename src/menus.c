/*
 * menus.c -- the title, the name and the room list (text screens), and the
 * little things every screen uses: a frame's tick, messages.
 */
#include <string.h>
#include "game.h"
#include "layout.h"
#include "scr.h"
#include "input.h"
#include "plat.h"
#include "sound.h"

static uint8_t prev_dir;

#if !defined(__H89__) && !defined(__SPECTRUM__) && !defined(__OSIC1P__)
/* (the H89's is in src/h89/plat.c: resident, the overlays call it; the
 * Spectrum's in src/zxspectrum/plat.c: resident, not a FAR call each pass;
 * the C1P's in src/osic1p/plat.c: resident beside its overlays) */
void tick(void)
{
    frame_wait();
    input_poll();
    input_take();
}
#endif

uint8_t pressed(uint8_t bit)
{
    uint8_t p = (inp_dir & bit) && !(prev_dir & bit);
    return p;
}

#ifdef WITH_MENU
static void tick_dir(void)
{
    prev_dir = inp_dir;
}
#endif

static void centre(uint8_t row, const char *s)
{
    uint8_t n = strlen(s);
    scr_text(row, n < SCR_COLS ? (SCR_COLS - n) / 2 : 0, s);
}

void message(const char *a, const char *b, uint8_t frames)
{
    scr_begin();
    scr_row(MSG_ROW, PAL_HEAD);
    scr_row(MSG_ROW + 1, PAL_HEAD);
    scr_row(MSG_ROW + 2, PAL_HEAD);
    centre(MSG_ROW, a);
    centre(MSG_ROW + 2, b);
    scr_show();
    if (!frames) {
        do {
            tick();
        } while (!ev_btn && ev_key == KEY_NONE);
        return;
    }
    while (frames--)
        tick();
}

#ifdef WITH_MENU
/* ---- the menu program's (MENU.COM): the title, the name, the room ---- */

void title(void)
{
#ifdef SCR_PICTURE
    scr_picture();
#else
    uint8_t r;
    scr_begin();
    for (r = 3; r < 8; ++r)
        scr_row(r, PAL_TITLE);
    centre(4, "F U J I B A R R A G E");
    centre(6, TXT_TAGLINE);
    centre(12, "AIM, FIRE, TALK TRASH.");
    centre(14, TXT_GALORE);
    scr_row(20, PAL_HILITE);
    centre(20, TXT_PRESS);
#ifdef QUIT_HINT
    centre(22, QUIT_HINT);
#endif
    scr_show();
#endif
    snd_tune(t_title1, t_title2);       /* (it plays on through the menus) */
    do {
        tick();
#ifdef QUIT_HINT                         /* (a platform that can quit: its title says so) */
        if (ev_key == KEY_ESC)
            plat_quit();
#endif
    } while (!ev_btn && ev_key == KEY_NONE);
    snd_cue(UI_GO, 0);
}

#ifdef NAME_WHEEL
/* no keyboard: a letter wheel. The stick's up and down turn it, right or
   the button takes the letter, left takes one back; the keypad's digits
   type themselves; START (RETURN) is done. */
static const char wheel[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
#endif

void name_entry(void)
{
    uint8_t n = 0;
#ifdef NAME_WHEEL
    uint8_t w = 0;
    char c[2];
    c[1] = 0;
#endif
    scr_begin();
    scr_row(NAME_ASK_ROW, PAL_HEAD);
    centre(NAME_ASK_ROW, "WHAT'S YOUR NAME?");
    scr_row(NAME_ROW, PAL_HILITE);
#ifdef NAME_WHEEL
#ifndef TXT_WHEEL1
#define TXT_WHEEL1 "UP/DOWN: LETTER  FIRE: TAKE IT"
#define TXT_WHEEL2 "LEFT: BACK  START: DONE"
#endif
    centre(16, TXT_WHEEL1);
    centre(18, TXT_WHEEL2);
#endif
    scr_show();
    for (;;) {
        scr_clear_row(NAME_ROW);
        scr_text(NAME_ROW, (SCR_COLS - NAME_LEN) / 2, my_name);
#ifdef NAME_WHEEL
        if (n < NAME_LEN) {
            c[0] = wheel[w];
            scr_text(NAME_ROW, (SCR_COLS - NAME_LEN) / 2 + n, c);
        }
#endif
        scr_inverse(NAME_ROW, (SCR_COLS - NAME_LEN) / 2 + n, 1);
        tick();
        if (ev_key == KEY_RETURN && n)
            break;
#ifdef NAME_WHEEL
        if (pressed(IN_UP))
            w = w ? w - 1 : sizeof(wheel) - 2;
        else if (pressed(IN_DOWN))
            w = w < sizeof(wheel) - 2 ? w + 1 : 0;
        else if ((pressed(IN_RIGHT) || ev_btn) && n < NAME_LEN)
            ev_key = wheel[w];
        else if (pressed(IN_LEFT))
            ev_key = KEY_BACK;
        tick_dir();
#endif
        if (ev_key == KEY_BACK && n)
            my_name[--n] = 0;
        else if (n < NAME_LEN && ((ev_key >= 'A' && ev_key <= 'Z') || (ev_key >= '0' && ev_key <= '9'))) {
            my_name[n++] = ev_key;
            my_name[n] = 0;
            snd_cue(UI_TICK, 0);
        }
    }
}
uint8_t room_list(void)
{
    uint8_t n, i, sel = 0;
    char b[8];
    message("LOOKING FOR ROOMS", srv_host, 1);
    n = net_rooms();
    if (!n) {
        message("NO ROOMS FROM", srv_host, 0);
        return 0;
    }
    scr_begin();
    scr_row(1, PAL_HEAD);
    centre(1, "PICK A ROOM");
    scr_label(3, ROOMS_HEAD_C, ROOMS_HEAD);
    for (i = 0; i < n; ++i) {
        scr_text(5 + i * 2, ROOMS_NAME_C, (char *)rooms[i] + 8);
        numstr(b, rooms[i][20]);
        scr_text(5 + i * 2, ROOMS_PPL_C, b);
        scr_text(5 + i * 2, ROOMS_OF_C, "/10");
        scr_text(5 + i * 2, ROOMS_STAT_C, rooms[i][22] ? TXT_ROOMS_ROUND : TXT_ROOMS_WAIT);
        if (rooms[i][22]) {
            numstr(b, rooms[i][23]);
            scr_text(5 + i * 2, ROOMS_RD_C, b);
        }
    }
#ifdef QUIT_ROOMS
    centre(21, TXT_JOIN_HINT);
    centre(23, QUIT_HINT);
#else
    centre(22, TXT_JOIN_HINT);
#endif
    scr_show();
    for (;;) {
        for (i = 0; i < n; ++i)
            scr_row(5 + i * 2, i == sel ? PAL_HILITE : PAL_TEXT);
        tick();
        if (pressed(IN_UP) && sel) {
            --sel;
            snd_cue(UI_TICK, 0);
        }
        if (pressed(IN_DOWN) && sel + 1 < n) {
            ++sel;
            snd_cue(UI_TICK, 0);
        }
        tick_dir();
#ifdef ONE_PROGRAM
        if (ev_key == KEY_ESC)
            return 0;                   /* back to the title, where ESC quits */
#endif
#ifdef QUIT_ROOMS
        if (ev_key == KEY_ESC) {
            net_close();
            plat_quit();
        }
#endif
        if (ev_btn) {
            memset(srv_table, 0, sizeof(srv_table));
            memcpy(srv_table, rooms[sel], ROOM_LEN);
            snd_cue(UI_GO, 0);
            return 1;
        }
    }
}
#endif
