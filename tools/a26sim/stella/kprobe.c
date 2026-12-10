/* kprobe -- the 2600 client on the FujiNet Go 2600 desktop's Stella core (the
 * user's play path), driven by a script: stick and switch presses, frame
 * pairs (the 36-column kernel draws half of each glyph a frame: merge.py
 * puts the two together), every frame's line count, and an autoplay that
 * walks every screen (the keyboard is typed by the script before it).
 *
 * usage: kprobe OUTDIR CART LIBFUJINET RUNTIME token...
 *   U D L R F     a stick step / the button (held 100 ms, then 300 ms)
 *   X Z           SELECT / RESET (held 100 ms, then 300 ms)
 *   wN            wait N ms
 *   VNAME         a frame pair: NAME_a.ppm, NAME_b.ppm
 *   Q<secs>       frame lines only (no input)
 *   A<secs>       autoplay: frame lines (env LINES, default 262), each new
 *                 screen captured once it settled; joins the first room, the
 *                 host opens the settings (SETPLAY=1: scrolls them, then
 *                 back) and starts (HOSTPLAY=1); in the shop moves, buys,
 *                 sells, scrolls both ways, then DONE; on my turn fires.
 *   c             zero page
 *   M<secs>       frame lines with the MARGIN / PROF breakpoints, no input
 *                 (presses don't reach a console stopped this often)
 * Env MARGIN=BANK:ADDR,ADDR...: an exec breakpoint at each (in that bank, as
 * FN_B_BANK says); each hit notes the timer: the ticks left (INTIM), or how
 * far past it ran (the latch set). Say a frame's start (the overscan's end)
 * and the k36 set-up (the vblank's end).
 * Env PROF=BANK:ADDR,ADDR...: each a `jsr` in that bank: the cycles from it
 * to the instruction after it (the call's cost, waits included), and the
 * timer's ticks left as it was called.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <stdint.h>

#include "a2600debug.h"
#include "a2600session.h"

/* zero page (bdefs.inc; tools/a26/mkzp.py's zp.lua) */
#define Z_MENT   0x83
#define Z_MRET   0x84
#define Z_MSCR   0x88
#define Z_LREQ   0x8C
#define Z_LFLAGS 0x92
#define Z_PHASE  0x98
#define Z_TURN   0x99
#define Z_MYSEAT 0x9A
#define Z_HOST   0x9B
#define Z_RESULT 0xA0
#define Z_RFLAGS 0xA2
#define Z_MSEL   0xA3
#define Z_MSHOW  0xA4
#define Z_AIMH   0xA9
#define R(a) ram[(a) - 0x80]

enum { SN_NAME = 2, SN_ROOMS, SN_CONN, SN_WAIT, SN_LOST, SN_SHOP, SN_RESULT, SN_PLAY, SN_SET, SN_FIELD = 0x10 };
enum { PH_WAIT, PH_SHOP, PH_DEFENSE, PH_AIM, PH_SHOT, PH_ROUNDEND, PH_GAMEOVER };

static uint32_t fb[A2600SESSION_FB_WIDTH * A2600SESSION_FB_MAX_HEIGHT];
static const char *outdir;

static void sleep_ms(int ms)
{
    struct timespec ts = { ms / 1000, (long)(ms % 1000) * 1000000L };
    nanosleep(&ts, NULL);
}

static double now_s(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec + ts.tv_nsec / 1e9;
}

static void save_ppm(const char *name, int h)
{
    char path[1024];
    FILE *f;
    snprintf(path, sizeof path, "%s/%s.ppm", outdir, name);
    f = fopen(path, "wb");
    if (!f) return;
    fprintf(f, "P6\n%d %d\n255\n", A2600SESSION_FB_WIDTH, h);
    for (int k = 0; k < A2600SESSION_FB_WIDTH * h; k++) {
        uint8_t px[3] = { (uint8_t)(fb[k] >> 16), (uint8_t)(fb[k] >> 8), (uint8_t)fb[k] };
        fwrite(px, 1, 3, f);
    }
    fclose(f);
}

static void pair(a2600session *s, const char *name)
{
    a2600debug *d = a2600session_debugger(s);
    char nm[128];
    int h;
    a2600debug_stop(d);
    for (int k = 0; k < 200 && !a2600debug_is_stopped(d); k++) sleep_ms(2);
    a2600debug_frame(d, 1);
    h = a2600debug_frame_snapshot(d, fb, 1);
    snprintf(nm, sizeof nm, "%s_a", name);
    save_ppm(nm, h);
    a2600debug_frame(d, 1);
    h = a2600debug_frame_snapshot(d, fb, 1);
    snprintf(nm, sizeof nm, "%s_b", name);
    save_ppm(nm, h);
    a2600debug_resume(d);
}

/* the MARGIN breakpoints */
static int mbank = -1, mn, mid[8];
static uint16_t maddr[8];
static int mhist[8][257], mover[8][16];
static int pbank = -1, pn, pid[16];
static uint16_t paddr[8];
static uint64_t pstart[8];
static int pcnt[8], pmax[8], pmin[8], ptick[8];
static double psum[8];
static void margin_setup(a2600debug *d)
{
    char *e = getenv("MARGIN"), *q;
    if (e && *e) {
        mbank = (int)strtol(e, &q, 16);
        while ((*q == ':' || *q == ',') && mn < 8) {
            maddr[mn] = (uint16_t)strtol(q + 1, &q, 16);
            mid[mn] = a2600debug_bp_add(d, A2600DEBUG_BP_EXEC, maddr[mn], maddr[mn], A2600DEBUG_ANY_BANK, "");
            mn++;
        }
    }
    e = getenv("PROF");
    if (e && *e) {
        pbank = (int)strtol(e, &q, 16);
        while ((*q == ':' || *q == ',') && pn < 8) {
            paddr[pn] = (uint16_t)strtol(q + 1, &q, 16);
            pid[2 * pn] = a2600debug_bp_add(d, A2600DEBUG_BP_EXEC, paddr[pn], paddr[pn], A2600DEBUG_ANY_BANK, "");
            pid[2 * pn + 1] = a2600debug_bp_add(d, A2600DEBUG_BP_EXEC, paddr[pn] + 3, paddr[pn] + 3,
                                                A2600DEBUG_ANY_BANK, "");
            pmin[pn] = 1 << 30;
            ptick[pn] = 999;
            pn++;
        }
        if (!mn) mn = -1;       /* (the stops are served) */
    }
}
static int mscr;
static void margin_hit(a2600debug *d, int scr)
{
    a2600debug_cpu cpu;
    uint8_t bank, tim[2];
    a2600debug_cpu_get(d, &cpu);
    a2600debug_read(d, 0x1F0E, &bank, 1);
    a2600debug_read(d, 0x0285, tim + 1, 1);    /* (the latch first) */
    a2600debug_read(d, 0x0284, tim, 1);
    for (int k = 0; k < pn; k++)
        if (bank == pbank) {
            if (cpu.pc == paddr[k]) {
                pstart[k] = cpu.total_cycles;
                if (!(tim[1] & 0x80) && tim[0] < ptick[k]) ptick[k] = tim[0];
            } else if (cpu.pc == paddr[k] + 3 && pstart[k]) {
                int c = (int)(cpu.total_cycles - pstart[k]);
                pstart[k] = 0;
                pcnt[k]++;
                psum[k] += c;
                if (c > pmax[k]) pmax[k] = c;
                if (c < pmin[k]) pmin[k] = c;
            }
        }
    for (int k = 0; k < mn; k++)
        if (cpu.pc == maddr[k] && bank == mbank) {
            if (tim[1] & 0x80) {
                int over = (0xFF - tim[0]) / 76;        /* lines past (a cycle a count) */
                mover[k][over < 15 ? over : 15]++;
                printf("OVER %04X by ~%d cycles, scr %02X\n", maddr[k], 0xFF - tim[0], scr);
            } else
                mhist[k][tim[0]]++;
        }
    a2600debug_resume(d);
}
static void margin_report(a2600debug *d)
{
    for (int k = 0; k < pn; k++) {
        printf("PROF %04X: %d calls, cycles min %d avg %.0f max %d (%.1f ticks); called with %d ticks left at least\n",
               paddr[k], pcnt[k], pcnt[k] ? pmin[k] : 0, pcnt[k] ? psum[k] / pcnt[k] : 0, pmax[k],
               pmax[k] / 64.0, ptick[k]);
        a2600debug_bp_remove(d, pid[2 * k]);
        a2600debug_bp_remove(d, pid[2 * k + 1]);
    }
    pn = 0;
    if (mn < 0) mn = 0;
    for (int k = 0; k < mn; k++) {
        int lo = -1, n = 0;
        for (int t = 0; t < 256; t++) if (mhist[k][t]) { if (lo < 0) lo = t; n += mhist[k][t]; }
        printf("MARGIN %04X: %d hits, least %d ticks left;", maddr[k], n, lo);
        for (int t = 0; t < 12; t++) if (mhist[k][t]) printf(" %d:x%d", t, mhist[k][t]);
        for (int o = 0; o < 16; o++) if (mover[k][o]) printf(" OVER%d:x%d", o, mover[k][o]);
        printf("\n");
        a2600debug_bp_remove(d, mid[k]);
    }
    mn = 0;
}

/* sleep, the MARGIN breakpoints served meanwhile (a stop would freeze the
 * console through a press) */
static a2600debug *gd;
static void serve_ms(int ms)
{
    double t = now_s() + ms / 1000.0;
    while (now_s() < t) {
        if (mn && gd && a2600debug_is_stopped(gd))
            margin_hit(gd, mscr);
        sleep_ms(1);
    }
}

static void hold(a2600session *s, int target)
{
    a2600session_press(s, target, 1);
    serve_ms(100);
    a2600session_press(s, target, 0);
    serve_ms(300);
}
#define JOY(a) A2600_TARGET_PORT(0, A2600_ACT_JOY_##a)
#define SW(a)  A2600_TARGET_SWITCH(A2600_SW_##a)

static const char *scrname(int m)
{
    static const char *n[] = { "none", "title", "name", "rooms", "conn", "wait", "lost", "shop",
                               "result", "play", "set" };
    if (m == SN_FIELD) return "field";
    return m < 11 ? n[m] : "bad";
}

/* A queue of presses the autoplay works through, a step every DT s. */
static int q[64], qn, qi;
static double qt;
static void qpush(int target) { if (qn < 64) q[qn++] = target; }

static void lines(a2600session *s, double secs, int play)
{
    a2600debug *d = a2600session_debugger(s);
    a2600debug_tia tia;
    int expect = getenv("LINES") ? atoi(getenv("LINES")) : 262;
    int hostplay = getenv("HOSTPLAY") ? atoi(getenv("HOSTPLAY")) : 1;
    int setplay = getenv("SETPLAY") ? atoi(getenv("SETPLAY")) : 0;
    int hist[400] = {0}, histF[400] = {0}, histT[400] = {0}, seen = 0, missed = 0, last = -1, odd = 0;
    static int ncap, shops, sets;
    int scr = -1, capdue = 0, joined = 0, started = 0, fired_turn = -1, cap2 = 0;
    double t0 = now_s(), tcap = 0, tram = 0, tscr = 0;
    uint8_t ram[128];

    a2600debug_ram_get(d, ram);
    gd = d;
    if (!play) margin_setup(d);         /* (M: breakpoints, no input) */
    while (now_s() - t0 < secs) {
        double t = now_s();
        if (mn && a2600debug_is_stopped(d)) {
            margin_hit(d, scr);
            continue;
        }
        a2600debug_tia_get(d, &tia);
        if (tia.frame_count != last) {
            if (last >= 0) {
                int gap = tia.frame_count - last;
                if (gap > 1) missed += gap - 1;
                int n = tia.scanlines_last;
                seen++;
                if (n >= 0 && n < 400) {
                    hist[n]++;
                    if (scr == SN_FIELD) histF[n]++;
                    else if (scr >= 1 && scr <= SN_SET) histT[n]++;
                }
                if (n != expect) {
                    a2600debug_ram_get(d, ram);
                    if (odd < 80)
                        printf("ODD frame %d: %d lines at %.2f s, scr %s MENT %02X MRET %02X LREQ %02X\n",
                               tia.frame_count, n, t - t0, scrname(R(Z_MSCR)), R(Z_MENT), R(Z_MRET),
                               R(Z_LREQ));
                    odd++;
                }
            }
            last = tia.frame_count;
        }
        if (t - tram < 0.05) {
            sleep_ms(2);
            continue;
        }
        tram = t;
        a2600debug_ram_get(d, ram);
        int m = R(Z_MSCR);
        mscr = m;
        if (m != scr) {
            printf("SCREEN %s at %.2f s (frame %d) phase %d seat %02X host %02X\n", scrname(m), t - t0,
                   tia.frame_count, R(Z_PHASE), R(Z_MYSEAT), R(Z_HOST));
            scr = m;
            tscr = t;
            capdue = 1;
            cap2 = 0;
            tcap = t + (m == SN_FIELD ? 3.0 : 1.5);
            qn = qi = 0;
            qt = t + 2.0;
            if (play && m == SN_SHOP && shops++ < 2) {
                /* down 3, buy, sell; down 12 (the list scrolls), up 15 (back to DONE) */
                for (int k = 0; k < 3; k++) qpush(JOY(DOWN));
                qpush(JOY(FIRE));
                qpush(-1);
                qpush(JOY(LEFT));
                for (int k = 0; k < 12; k++) qpush(JOY(DOWN));
                qpush(-1);
                for (int k = 0; k < 15; k++) qpush(JOY(UP));
                qpush(-1);
                qpush(JOY(FIRE));
            }
            if (play && m == SN_SET && setplay && sets++ < 1) {
                for (int k = 0; k < 14; k++) qpush(JOY(DOWN));
                qpush(-1);
                qpush(JOY(RIGHT));
                for (int k = 0; k < 16; k++) qpush(JOY(UP));
                qpush(-1);
                qpush(SW(SELECT));
            }
        }
        if (capdue && t >= tcap) {
            char nm[64];
            snprintf(nm, sizeof nm, "%02d_%s", ncap++, scrname(m));
            if (!mn) pair(s, nm);
            a2600debug_ram_get(d, ram);
            printf("CAPTURE %s at %.2f s: MSEL %02X MSHOW %02X AIMH %02X phase %d\n", nm, now_s() - t0,
                   R(Z_MSEL), R(Z_MSHOW), R(Z_AIMH), R(Z_PHASE));
            capdue = 0;
            last = -1;          /* the stop skews the next frame's count */
        }
        if (!play)
            continue;
        if (qi < qn && t >= qt) {
            if (q[qi] < 0) {    /* a capture mid-way */
                char nm[64];
                snprintf(nm, sizeof nm, "%02d_%s_%d", ncap++, scrname(m), ++cap2);
                if (!mn) pair(s, nm);
                a2600debug_ram_get(d, ram);
                printf("CAPTURE %s: MSEL %02X MSHOW %02X AIMH %02X\n", nm, R(Z_MSEL), R(Z_MSHOW), R(Z_AIMH));
                last = -1;
                qt = now_s() + 0.3;
            } else {
                hold(s, q[qi]);
                qt = now_s() + 0.1;
            }
            qi++;
            continue;
        }
        if (m == SN_ROOMS && !joined && t - tscr > 3.0) {
            hold(s, JOY(FIRE));
            joined = 1;
            printf("JOIN at %.2f s\n", now_s() - t0);
        }
        if (m == SN_WAIT && R(Z_MYSEAT) == R(Z_HOST) && R(Z_MYSEAT) < 10 && t - tscr > 3.0) {
            if (setplay && sets == 0) {
                hold(s, SW(SELECT));
                printf("SETTINGS at %.2f s\n", now_s() - t0);
                tscr = t + 5;
            } else if (hostplay && !started) {
                hold(s, JOY(FIRE));
                started = 1;
                printf("START at %.2f s\n", now_s() - t0);
            }
        }
        if (m == SN_FIELD && R(Z_PHASE) == PH_AIM && R(Z_TURN) == R(Z_MYSEAT) &&
            fired_turn != tia.frame_count / 600 && t - tscr > 4.0) {
            hold(s, JOY(UP));   /* a little power, then fire */
            hold(s, JOY(FIRE));
            fired_turn = tia.frame_count / 600;
            printf("FIRE at %.2f s\n", now_s() - t0);
        }
    }
    if (mn || pn) margin_report(d);
    printf("FRAMES %d sampled, %d unsampled, %d odd:", seen, missed, odd);
    for (int k = 0; k < 400; k++) if (hist[k]) printf(" %d x%d", k, hist[k]);
    printf("\nFRAMES field:");
    for (int k = 0; k < 400; k++) if (histF[k]) printf(" %d x%d", k, histF[k]);
    printf("\nFRAMES text:");
    for (int k = 0; k < 400; k++) if (histT[k]) printf(" %d x%d", k, histT[k]);
    printf("\n");
}

int main(int argc, char **argv)
{
    char cfg[1024], data[1024];
    a2600session_paths p;
    a2600session_start_opts o;
    a2600session *s;
    int waited = 0;

    if (argc < 5) {
        fprintf(stderr, "usage: kprobe OUTDIR CART LIBFUJINET RUNTIME token...\n");
        return 2;
    }
    outdir = argv[1];
    snprintf(cfg, sizeof cfg, "%s/cfg", outdir);
    snprintf(data, sizeof data, "%s/data", outdir);
    memset(&p, 0, sizeof p);
    p.config_dir = cfg;
    p.data_dir = data;
    p.fujinet_lib = argv[3];
    p.fujinet_runtime_src = argv[4];
    s = a2600session_new(&p);
    a2600session_default_opts(s, &o);
    o.cart_path = argv[2];
    o.tv_format = getenv("PAL") ? A2600_TV_PAL : A2600_TV_NTSC;
    o.enable_audio = 0;
    o.enable_gamepad = 0;
    o.enable_fujinet = 1;
    o.external_fujinet = 0;
    if (a2600session_start(s, &o) != 0) {
        printf("start: %s\n", a2600session_last_error(s));
        return 1;
    }
    while (waited < 15000 && a2600session_cart_link_up(s) != 1) {
        sleep_ms(50);
        waited += 50;
    }
    printf("link up after %d ms\n", waited);

    for (int i = 5; i < argc; i++) {
        const char *t = argv[i];
        switch (t[0]) {
        case 'U': hold(s, JOY(UP)); break;
        case 'D': hold(s, JOY(DOWN)); break;
        case 'L': hold(s, JOY(LEFT)); break;
        case 'R': hold(s, JOY(RIGHT)); break;
        case 'F': hold(s, JOY(FIRE)); break;
        case 'X': hold(s, SW(SELECT)); break;
        case 'Z': hold(s, SW(RESET)); break;
        case 'w': sleep_ms(atoi(t + 1)); break;
        case 'V': pair(s, t + 1); break;
        case 'Q': {
            char *m = getenv("MARGIN"), *pr = getenv("PROF");
            unsetenv("MARGIN");
            unsetenv("PROF");
            lines(s, atof(t + 1), 0);
            if (m) setenv("MARGIN", m, 1);
            if (pr) setenv("PROF", pr, 1);
            break;
        }
        case 'A': lines(s, atof(t + 1), 1); break;
        case 'M': lines(s, atof(t + 1), 0); break;
        case 'c': {
            uint8_t ram[128];
            a2600debug_ram_get(a2600session_debugger(s), ram);
            for (int k = 0; k < 128; k++) printf("%02X%c", ram[k], (k & 15) == 15 ? '\n' : ' ');
            break;
        }
        }
        fflush(stdout);
    }
    a2600session_stop(s);
    fflush(stdout);
    _Exit(0);
}
