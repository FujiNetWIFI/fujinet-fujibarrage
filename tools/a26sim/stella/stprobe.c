/* stprobe -- the 2600 client on the FujiNet Go 2600 desktop's Stella core
 * (the user's play path): boots CART, counts each frame's scanlines and
 * saves a PPM at the given times.
 * usage: stprobe OUTDIR CART SECS [SNAP_AT_SECS,...] [LIBFUJINET RUNTIME]
 * SNAPF=n,m,... (env) saves frames by number instead (polled live).
 * FIREAT=n,m,... (env) presses the fire button at those frames (6 frames).
 * With LIBFUJINET and RUNTIME the in-process FujiNet is on (the live rig);
 * without them the cart's mailbox runs inline with no link. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <stdint.h>
#include "a2600debug.h"
#include "a2600session.h"

static uint32_t fb[A2600SESSION_FB_WIDTH * A2600SESSION_FB_MAX_HEIGHT];
static int fire_at[16], nfire, fire_held = -1;
static void fire_poll(a2600session *s, int fc)
{
    for (int i = 0; i < nfire; i++)
        if (fc >= fire_at[i] && fire_at[i] >= 0) {
            a2600session_press(s, A2600_TARGET_PORT(0, A2600_ACT_JOY_FIRE), 1);
            fire_held = fc + 6;
            fire_at[i] = -1;
        }
    if (fire_held >= 0 && fc >= fire_held) {
        a2600session_press(s, A2600_TARGET_PORT(0, A2600_ACT_JOY_FIRE), 0);
        fire_held = -1;
    }
}

static void sleep_ms(int ms) { struct timespec ts = { ms / 1000, (long)(ms % 1000) * 1000000L }; nanosleep(&ts, NULL); }
static double now_s(void) { struct timespec ts; clock_gettime(CLOCK_MONOTONIC, &ts); return ts.tv_sec + ts.tv_nsec / 1e9; }

static void save(a2600session *s, const char *dir, int n)
{
    char path[1024];
    int h = a2600debug_frame_snapshot(a2600session_debugger(s), fb, 0);
    FILE *f;
    snprintf(path, sizeof path, "%s/s%03d.ppm", dir, n);
    f = fopen(path, "wb");
    if (!f) return;
    fprintf(f, "P6\n%d %d\n255\n", A2600SESSION_FB_WIDTH, h);
    for (int i = 0; i < A2600SESSION_FB_WIDTH * h; i++) {
        uint8_t px[3] = { (uint8_t)(fb[i] >> 16), (uint8_t)(fb[i] >> 8), (uint8_t)fb[i] };
        fwrite(px, 1, 3, f);
    }
    fclose(f);
}

int main(int argc, char **argv)
{
    a2600session_paths p;
    a2600session_start_opts o;
    a2600session *s;
    char cfg[1024], data[1024];
    int hist[400] = { 0 }, other = 0, lastfc = -1, snaps = 0, nsnap = 0;
    double at[32], t0;
    if (argc < 4) { fprintf(stderr, "usage: stprobe OUTDIR CART SECS [SNAP_AT,...] [LIBFUJINET RUNTIME]\n"); return 2; }
    int secs = atoi(argv[3]);
    if (argc > 4) {
        char *q = argv[4], *e;
        while (*q && nsnap < 32) { at[nsnap++] = strtod(q, &e); if (*e != ',') break; q = e + 1; }
    }
    snprintf(cfg, sizeof cfg, "%s/cfg", argv[1]);
    snprintf(data, sizeof data, "%s/data", argv[1]);
    memset(&p, 0, sizeof p);
    p.config_dir = cfg; p.data_dir = data;
    if (argc > 6) { p.fujinet_lib = argv[5]; p.fujinet_runtime_src = argv[6]; }
    s = a2600session_new(&p);
    a2600session_default_opts(s, &o);
    o.cart_path = argv[2]; o.tv_format = A2600_TV_NTSC;
    o.enable_audio = 0; o.enable_gamepad = 0; o.enable_fujinet = argc > 6; o.external_fujinet = 0;
    if (a2600session_start(s, &o) != 0) { printf("start: %s\n", a2600session_last_error(s)); return 1; }
    if (getenv("FIREAT")) {
        char *q = getenv("FIREAT"), *e;
        while (*q && nfire < 16) { fire_at[nfire++] = (int)strtol(q, &e, 10); if (*e != ',') break; q = e + 1; }
    }
    t0 = now_s();
    if (getenv("SNAPF") && *getenv("SNAPF")) {               /* frames by number, polled live */
        int want[32], nw = 0, k = 0, last = -1;
        char *q = getenv("SNAPF"), *e;
        while (*q && nw < 32) { want[nw++] = (int)strtol(q, &e, 10); if (*e != ',') break; q = e + 1; }
        while (k < nw && now_s() - t0 < secs) {
            a2600debug_tia tia;
            a2600debug_tia_get(a2600session_debugger(s), &tia);
            if (tia.frame_count != last) {
                last = tia.frame_count;
                fire_poll(s, last);
                if (last >= want[k]) { printf("frame %d (wanted %d)\n", last, want[k]); save(s, argv[1], k++); }
            }
            sleep_ms(1);
        }
        a2600session_stop(s);
        fflush(stdout);
        _Exit(0);
    }
    while (now_s() - t0 < secs) {
        a2600debug_tia tia;
        double t = now_s() - t0;
        a2600debug_tia_get(a2600session_debugger(s), &tia);
        if (tia.frame_count != lastfc) {
            fire_poll(s, tia.frame_count);
            if (lastfc >= 0) {
                if (tia.frame_count == lastfc + 1 && tia.scanlines_last >= 0 && tia.scanlines_last < 400) {
                    hist[tia.scanlines_last]++;
                    if (tia.scanlines_last != 262)
                        printf("ODD %d lines at frame %d (%.2f s)\n", tia.scanlines_last, tia.frame_count, t);
                }
                else
                    other++;
            }
            lastfc = tia.frame_count;
        }
        if (snaps < nsnap && t >= at[snaps]) save(s, argv[1], snaps++);
        sleep_ms(2);
    }
    for (int i = 0; i < 400; i++) if (hist[i]) printf("LINES %d: %d\n", i, hist[i]);
    printf("SKIPPED (frames not seen one by one): %d\n", other);
    a2600session_stop(s);
    fflush(stdout);
    _Exit(0);
}
