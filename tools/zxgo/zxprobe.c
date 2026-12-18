/* zxprobe -- FujiBarrage's ZX Spectrum client on the FujiNet Go Spectrum
 * desktop's core (FUSE, the card's own firmware, the in-process FujiNet: the
 * user's play path, paced in real time), driven by a script of steps; a
 * sampler reads the program's state each frame through the map (a STATS=1
 * tape: tools/zx/build.mk) into samples.csv. The 2600's kprobe for the ZX.
 *
 * usage: zxprobe OUTDIR MAP TAP LIBFUJINET STEPS
 *   OUTDIR gets config/ and data/ (the session's, fresh), probe.txt (the
 *   log), samples.csv, and what the steps write.
 *
 * Steps, one a line (';' a comment):
 *   model NAME           16k 48k plus 128k plus2 plus2a plus3 (power cycles)
 *   boot                 CONFIG: the tape (imported to the SD) in slot 1, booted
 *   wait "TEXT" SECS     the screen (the ROM's and CONFIG's fonts, or the
 *                        game's Namco font) has TEXT, else FAIL
 *   key NAME[+NAME] [S]  hold Spectrum keys (SPACE, ENTER, CAPS, SYM, A...)
 *   sleep SECS
 *   play SECS            autoplay: the waiting room's host starts (SPACE), the
 *                        shop is left (ENTER), the defence window shut
 *                        (ENTER), our turn fired (SPACE, 1 s in)
 *   dumps SECS EVERY     play, and the 64K + the store (NNN.mem, NNN.store,
 *                        tools/zxrig/blockcheck.py's) every EVERY s while the
 *                        field shows
 *   dump NAME            NAME.mem + NAME.store now
 *   shot NAME            NAME.ppm
 *   text                 the screen as text, into probe.txt
 *   pass
 * At the end: frames the game's interrupt missed (FUSE's frames against its
 * zx_frames), the stack's low-water mark (stack_paint's A5h), the counters.
 */
#include <errno.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

#include "zxdebug.h"
#include "zxsession.h"

/* the host's lock (core/zx/host.c): the machine runs a frame holding it */
void zx_host_lock(void);
void zx_host_unlock(void);

static zxsession *sess;
static zxdebug *dbg;
static const char *outdir;
static FILE *logf_, *csv;
static double t0;

/* ---- the map ----------------------------------------------------------------- */

typedef struct { char name[48]; int addr; int group; char module[24]; } sym;
static sym syms[8192];
static int nsyms;
/* a code symbol's group: 0 the resident program (and the engine), 1-8 the FAR
 * pages D0h-D7h (tools/zx/build.mk FAR_PAGES); -1 not code */
static const char *const far_secs[8] = {"FARA", "FARB", "FARC", "FARP", "FARD", "FARF", "FART", "FARS"};
static int sec_group(const char *sec)
{
    for (int i = 0; i < 8; i++)
        if (!strcmp(sec, far_secs[i]))
            return 1 + i;
    if (!strncmp(sec, "code", 4) || !strcmp(sec, "NIRVANAP"))
        return 0;
    return -1;
}

static void load_map(const char *path)
{
    FILE *f = fopen(path, "r");
    char line[512];
    if (!f) {
        fprintf(stderr, "zxprobe: %s: %s\n", path, strerror(errno));
        exit(2);
    }
    while (fgets(line, sizeof line, f) && nsyms < 8192) {
        char name[64], kind[16] = "", scope[16] = "", mod[64] = "", sec[64] = "";
        unsigned addr;
        if (sscanf(line, "%63s = $%x ;", name, &addr) == 2 && strlen(name) < 48) {
            const char *semi = strchr(line, ';');
            /* "; addr, public, , module, SECTION, file:line" */
            if (semi)
                sscanf(semi + 1, " %15[^,], %15[^,], , %63[^,], %63[^,],", kind, scope, mod, sec);
            strcpy(syms[nsyms].name, name);
            syms[nsyms].addr = (int)addr;
            syms[nsyms].group = strcmp(kind, "addr") ? -1 : sec_group(sec);
            snprintf(syms[nsyms].module, sizeof syms[nsyms].module, "%s", mod);
            nsyms++;
        }
    }
    fclose(f);
}

static int S_opt(const char *name)
{
    for (int i = 0; i < nsyms; i++)
        if (!strcmp(syms[i].name, name))
            return syms[i].addr;
    return -1;
}

static int S(const char *name)
{
    int a = S_opt(name);
    if (a < 0) {
        fprintf(stderr, "zxprobe: no %s in the map\n", name);
        exit(2);
    }
    return a;
}

/* ---- little things ----------------------------------------------------------- */

static double now_s(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec + ts.tv_nsec / 1e9;
}

static void sleep_ms(int ms)
{
    struct timespec ts = {ms / 1000, (long)(ms % 1000) * 1000000L};
    nanosleep(&ts, NULL);
}

static void logp(const char *fmt, ...)
{
    va_list ap;
    fprintf(logf_, "%8.2f ", now_s() - t0);
    va_start(ap, fmt);
    vfprintf(logf_, fmt, ap);
    va_end(ap);
    fputc('\n', logf_);
    fflush(logf_);
}

static uint8_t peek(int addr)
{
    uint8_t v = 0;
    zxdebug_read(dbg, ZX_SPACE_CPU, (uint32_t)addr, &v, 1);
    return v;
}

static uint16_t peekw(int addr)
{
    uint8_t v[2] = {0, 0};
    zxdebug_read(dbg, ZX_SPACE_CPU, (uint32_t)addr, v, 2);
    return (uint16_t)(v[0] | v[1] << 8);
}

/* ---- the screen as text: the ROM's and CONFIG's fonts (the session's), or
 * the game's (gfx/coco/namco.bin: 96 glyphs from 20h), plain or inverse ---- */

static uint8_t namco[96][8];
static int have_namco;

static void load_namco(const char *path)
{
    FILE *f = fopen(path, "rb");
    if (f) {
        have_namco = fread(namco, 1, sizeof namco, f) == sizeof namco;
        fclose(f);
    }
}

static void game_text(char *out, int outsz)
{
    uint8_t bm[6144];
    int n = 0;
    zxdebug_read(dbg, ZX_SPACE_CPU, 0x4000, bm, sizeof bm);
    for (int r = 0; r < 24; r++) {
        char row[33];
        int last = -1;
        for (int c = 0; c < 32; c++) {
            uint8_t cell[8];
            char ch = '.';
            int blank = 1;
            for (int l = 0; l < 8; l++) {
                cell[l] = bm[((r & 0x18) << 8) | (l << 8) | ((r & 7) << 5) | c];
                if (cell[l])
                    blank = 0;
            }
            if (blank)
                ch = ' ';
            else
                for (int g = 0; g < 96 && have_namco; g++) {
                    int plain = 1, inv = 1;
                    for (int l = 0; l < 8; l++) {
                        plain &= cell[l] == namco[g][l];
                        inv &= cell[l] == (uint8_t)~namco[g][l];
                    }
                    if (plain || inv) {
                        ch = (char)(0x20 + g);
                        break;
                    }
                }
            row[c] = ch;
            if (ch != ' ')
                last = c;
        }
        row[last + 1] = 0;
        n += snprintf(out + n, outsz > n ? outsz - n : 0, "%s\n", row);
    }
}

static int screen_has(const char *text)
{
    static char buf[8192];
    zxsession_screen_text(sess, buf, sizeof buf, 0);
    if (strstr(buf, text))
        return 1;
    game_text(buf, sizeof buf);
    return strstr(buf, text) != NULL;
}

static void print_screen(void)
{
    char buf[8192];
    zxsession_screen_text(sess, buf, sizeof buf, 0);
    logp("---- screen (ROM, CONFIG) ----\n%s----", buf);
    game_text(buf, sizeof buf);
    logp("---- screen (the game's) ----\n%s----", buf);
}

/* ---- keys -------------------------------------------------------------------------- */

static int key_target(const char *name)
{
    if (!strcmp(name, "CAPS"))
        return ZX_TARGET_CAPS_SHIFT;
    if (!strcmp(name, "SYM"))
        return ZX_TARGET_SYMBOL_SHIFT;
    for (int r = 0; r < ZX_KEY_ROWS; r++)
        for (int c = 0; c < ZX_KEY_COLS; c++) {
            const char *k = zx_key_name(r, c);
            if (k && !strcmp(k, name))
                return ZX_TARGET_KEY(r, c);
        }
    return -1;
}

static void press(const char *names, double secs)
{
    char buf[64];
    int t[3], nt = 0;
    snprintf(buf, sizeof buf, "%s", names);
    for (char *k = buf; k && nt < 3;) {
        char *plus = strchr(k, '+');
        if (plus)
            *plus = 0;
        t[nt] = key_target(k);
        if (t[nt] < 0) {
            logp("no key %s", k);
            return;
        }
        nt++;
        k = plus ? plus + 1 : NULL;
    }
    for (int i = 0; i < nt; i++)
        zxsession_press(sess, t[i], 1);
    sleep_ms((int)(secs * 1000));
    for (int i = nt - 1; i >= 0; i--)
        zxsession_press(sess, t[i], 0);
    sleep_ms(100);
}

/* ---- dumps --------------------------------------------------------------------------- */

static void dump(const char *name)
{
    static uint8_t mem[65536], store[3 * 4096];
    char path[1024];
    FILE *f;
    zx_host_lock();                     /* (both from the same frame's end) */
    zxdebug_read(dbg, ZX_SPACE_CPU, 0, mem, sizeof mem);
    zxdebug_read(dbg, ZX_SPACE_CARD, 0xD8 * 4096, store, sizeof store);
    zx_host_unlock();
    snprintf(path, sizeof path, "%s/%s.mem", outdir, name);
    if ((f = fopen(path, "wb"))) {
        fwrite(mem, 1, sizeof mem, f);
        fclose(f);
    }
    snprintf(path, sizeof path, "%s/%s.store", outdir, name);
    if ((f = fopen(path, "wb"))) {
        fwrite(store, 1, sizeof store, f);
        fclose(f);
    }
}

static void shot(const char *name)
{
    static uint32_t px[ZXSESSION_FB_MAX_WIDTH * ZXSESSION_FB_MAX_HEIGHT];
    uint64_t serial = 0;
    int w, h;
    char path[1024];
    zxsession_copy_frame(sess, px, &serial);
    zxsession_frame_size(sess, &w, &h);
    snprintf(path, sizeof path, "%s/%s.ppm", outdir, name);
    FILE *f = fopen(path, "wb");
    if (!f)
        return;
    fprintf(f, "P6\n%d %d\n255\n", w, h);
    for (int i = 0; i < w * h; i++) {
        unsigned char rgb[3] = {(unsigned char)(px[i] >> 16), (unsigned char)(px[i] >> 8),
                                (unsigned char)px[i]};
        fwrite(rgb, 1, 3, f);
    }
    fclose(f);
}

/* ---- the sampler: each time the game's frame count moves, a line ---------------------- */

static int a_frames, a_fc, a_st, a_live, a_script, a_late, a_nd, a_myturn, a_seglen, a_segno,
    a_segsid, a_tv, a_engine;
static int a_zs_states, a_zs_huds, a_zs_hist, a_zs_cells, a_zs_fire, a_zs_fscan, a_zs_req, a_zs_lat, a_zs_latmax, a_zs_full,
    a_seg_real, a_seg_frames, a_seg_n;
static volatile int sampling, sampler_quit;
static int have_stats;
static long misses, frames_seen;

typedef struct {
    uint8_t frames, phase, turn, myseat, live, script, late, myturn, segno, segsid, tv, engine,
        latmax, rnd;
    uint16_t fc, nd, cells, fire, fscan, req, lat, full, sreal, sframes, sn, seglen, states, huds, hist[12];
} sample;

static void take(sample *s)
{
    uint8_t st[24], h[24];
    zx_host_lock();
    s->frames = peek(a_frames);
    s->fc = peekw(a_fc);
    zxdebug_read(dbg, ZX_SPACE_CPU, (uint32_t)a_st, st, sizeof st);
    s->phase = st[0];
    s->rnd = st[1];
    s->turn = st[4];
    s->myseat = st[18];
    s->live = peek(a_live);
    s->script = peek(a_script);
    s->late = peek(a_late);
    s->nd = peekw(a_nd);
    s->myturn = peek(a_myturn);
    s->seglen = peekw(a_seglen);
    s->segno = peek(a_segno);
    s->segsid = peek(a_segsid);
    s->tv = peek(a_tv);
    s->engine = peek(a_engine);
    zxdebug_read(dbg, ZX_SPACE_CPU, (uint32_t)a_zs_hist, h, sizeof h);
    for (int i = 0; i < 12; i++)
        s->hist[i] = (uint16_t)(h[2 * i] | h[2 * i + 1] << 8);
    s->states = peekw(a_zs_states);
    s->huds = peekw(a_zs_huds);
    s->cells = peekw(a_zs_cells);
    s->fire = peekw(a_zs_fire);
    s->fscan = peekw(a_zs_fscan);
    s->req = peekw(a_zs_req);
    s->lat = peekw(a_zs_lat);
    s->latmax = peek(a_zs_latmax);
    s->full = peekw(a_zs_full);
    s->sreal = peekw(a_seg_real);
    s->sframes = peekw(a_seg_frames);
    s->sn = peekw(a_seg_n);
    zx_host_unlock();
}

static void *sampler(void *arg)
{
    (void)arg;
    uint8_t last = 0;
    uint64_t last_fuse = 0;
    int primed = 0;
    while (!sampler_quit) {
        sleep_ms(2);
        if (!sampling)
            continue;
        uint64_t fuse = zxsession_frame_count(sess);
        uint8_t f = peek(a_frames);
        if (primed && f == last)
            continue;
        sample s;
        if (have_stats)
            take(&s);
        else {
            zx_host_lock();
            s.frames = peek(a_frames);
            zx_host_unlock();
        }
        fuse = zxsession_frame_count(sess);
        if (primed) {
            long df = (long)(fuse - last_fuse), dz = (uint8_t)(s.frames - last);
            if (df > dz)
                misses += df - dz;
            frames_seen += dz;
        }
        primed = 1;
        last = s.frames;
        last_fuse = fuse;
        if (!have_stats)
            continue;
        fprintf(csv,
                "%.3f,%llu,%u,%u,%u,%u,%u,%u,%u,%u,%u,%u,%u,%u,%u,%u,%u,%u,%u,%u,%u,%u,%u,%u,%u,%u,%u,%u",
                now_s() - t0, (unsigned long long)fuse, s.frames, s.fc, s.phase, s.rnd, s.turn,
                s.myseat, s.live, s.script, s.late, s.myturn, s.nd, s.cells, s.fire, s.fscan, s.req,
                s.lat, s.latmax, s.full, s.sreal, s.sframes, s.sn, s.seglen, s.segno, s.segsid, s.tv,
                s.engine);
        fprintf(csv, ",%u,%u", s.states, s.huds);
        for (int i = 0; i < 12; i++)
            fprintf(csv, ",%u", s.hist[i]);
        fputc('\n', csv);
    }
    return NULL;
}

/* ---- autoplay -------------------------------------------------------------------------- */

enum { PH_WAIT, PH_SHOP, PH_DEFENSE, PH_AIM, PH_SHOT, PH_ROUNDEND, PH_GAMEOVER };

static int dump_n;
static double next_dump, turn_at, acted, tick_at;

static void play_tick(double every)
{
    char buf[8192];
    double t = now_s();
    if (t - tick_at < 0.25)
        return;
    tick_at = t;
    {
        uint8_t phase = peek(a_st), myturn = peek(a_myturn);
        uint8_t script = peek(a_script);
        /* (the text screens run with the engine off; fld_live stays up over them) */
        uint8_t live = peek(a_live) && peek(a_engine);
        if (every > 0 && live && t >= next_dump) {
            char name[32];
            snprintf(name, sizeof name, "%03d", dump_n++);
            dump(name);
            next_dump = t + every;
        }
        if (t - acted < 1.5)
            return;
        if (!live) {
            game_text(buf, sizeof buf);
            if (strstr(buf, "WAITING ROOM")) {
                logp("waiting room: SPACE");
                press("SPACE", 0.15);
                acted = t;
            } else if (strstr(buf, "PRICE")) {
                logp("shop: ENTER");
                press("ENTER", 0.15);
                acted = t;
            }
            return;
        }
        if (phase == PH_DEFENSE) {
            logp("defence: ENTER");
            press("ENTER", 0.15);
            acted = t;
            return;
        }
        if (myturn && !script && phase == PH_AIM) {
            if (!turn_at)
                turn_at = t;
            else if (t - turn_at > 1.0) {
                logp("our turn: SPACE");
                press("SPACE", 0.15);
                acted = t;
                turn_at = 0;
            }
        } else
            turn_at = 0;
    }
}

static void play(double secs, double every)
{
    double end = now_s() + secs;
    next_dump = now_s() + every;
    while (now_s() < end) {
        sleep_ms(50);
        play_tick(every);
    }
}

/* ---- profile: the debugger's trace ring (every instruction, its T-states
 * since power-on), each instruction's T-states charged to the code symbol
 * at or below its PC, a FAR page's (1000h-1FFFh, the card's window in) by
 * the page slot 1 had (an OUT (C),A to 283Bh); the interrupt's (from the
 * JP at FDFDh to the RET that brings SP back) apart ---------------------------------- */

static int sym_at(int group, int pc)
{
    int best = -1;
    for (int i = 0; i < nsyms; i++)
        if (syms[i].group == group && syms[i].addr <= pc && (best < 0 || syms[i].addr > syms[best].addr))
            best = i;
    return best;
}

typedef struct { int sym; uint64_t t; uint64_t n; int isr; } pslot;
/* the main program's by where the game was (sampled each read): 0 a script
 * playing, 1 the field between scripts, 2 a text screen */
static const char *const pwhere[3] = {"script", "field", "text"};
static pslot pmain[3][1024], pisr[512];
static int npmain[3], npisr;
static uint64_t pt_main[3], pt_isr, pt_lost_reads;

/* a PC -> symbol index cache (group 0: 64K; FAR: 8 x 4K) */
static int16_t *pcsym;

static int sym_cached(int group, int pc)
{
    int k = group == 0 ? pc : 65536 + (group - 1) * 4096 + (pc - 0x1000);
    if (pcsym[k] == -2)
        pcsym[k] = (int16_t)sym_at(group, pc);
    return pcsym[k];
}

static void charge(pslot *tab, int *n, int max, int sym, uint64_t t)
{
    for (int i = 0; i < *n; i++)
        if (tab[i].sym == sym) {
            tab[i].t += t;
            tab[i].n++;
            return;
        }
    if (*n < max) {
        tab[*n].sym = sym;
        tab[*n].t = t;
        tab[*n].n = 1;
        (*n)++;
    }
}

static int by_t(const void *a, const void *b)
{
    const pslot *x = a, *y = b;
    return x->t < y->t ? 1 : x->t > y->t ? -1 : 0;
}

static void play_tick(double every);

static void profile(double secs)
{
    static zxdebug_trace ring[65536];
    zxdebug_trace prev = {0};
    int have_prev = 0, isr = 0, page = 0xD0;
    uint16_t isr_sp = 0;
    uint64_t last = 0;
    double end = now_s() + secs;
    if (!pcsym) {
        pcsym = malloc(sizeof *pcsym * (65536 + 8 * 4096));
        for (int i = 0; i < 65536 + 8 * 4096; i++)
            pcsym[i] = -2;
    }
    zxdebug_attach(dbg);
    zxdebug_trace_clear(dbg);
    zxdebug_trace_enable(dbg, 1);
    for (int i = 0; i < 400 && !zxdebug_is_stopped(dbg); i++)
        sleep_ms(5);                    /* (attach stops it; resume only runs a stopped machine) */
    zxdebug_resume(dbg);
    while (now_s() < end) {
        sleep_ms(5);
        int want = 8192, n;
        for (;;) {
            n = zxdebug_trace_read(dbg, ring, want);
            if (n < want || want == 65536 || (n && ring[n - 1].cycles <= last))
                break;
            want *= 2;
        }
        int where = !peek(a_engine) ? 2 : peek(a_script) ? 0 : 1;
        if (n && last && ring[n - 1].cycles > last) {
            pt_lost_reads++;            /* (the ring went round between reads: no charge across it) */
            have_prev = 0;
        }
        for (int i = n - 1; i >= 0; i--) {
            zxdebug_trace *e = &ring[i];
            if (e->cycles <= last)
                continue;
            if (have_prev) {
                uint64_t dt = e->cycles - prev.cycles;
                if (dt < 100000) {      /* (a stop in the debugger, or a lost stretch: not counted) */
                    int g = 0;
                    if (prev.pc >= 0x1000 && prev.pc < 0x2000 && prev.card_paged && page >= 0xD0 && page < 0xD8)
                        g = 1 + (page - 0xD0);
                    int sy = sym_cached(g, prev.pc);
                    if (isr) {
                        charge(pisr, &npisr, 512, sy, dt);
                        pt_isr += dt;
                    } else {
                        charge(pmain[where], &npmain[where], 1024, sy, dt);
                        pt_main[where] += dt;
                    }
                }
                /* what prev did to the state */
                if (prev.bytes[0] == 0xED && prev.bytes[1] == 0x79 && prev.bc == 0x283B)
                    page = prev.af >> 8;
                if (isr && prev.sp == isr_sp &&
                    (prev.bytes[0] == 0xC9 || (prev.bytes[0] == 0xED && (prev.bytes[1] == 0x4D || prev.bytes[1] == 0x45))))
                    isr = 0;
            }
            if (e->pc == 0xFDFD && !isr) {
                isr = 1;
                isr_sp = e->sp;
            }
            prev = *e;
            have_prev = 1;
            last = e->cycles;
        }
        play_tick(0);
    }
    zxdebug_trace_enable(dbg, 0);
    zxdebug_detach(dbg);
    qsort(pisr, npisr, sizeof *pisr, by_t);
    uint64_t all = pt_main[0] + pt_main[1] + pt_main[2];
    logp("PROFILE %.0f s: main %llu T (%.1f%%; script %.1f%%, field %.1f%%, text %.1f%% of it), "
         "interrupt %llu T, reads that lost entries %llu",
         secs, (unsigned long long)all, 100.0 * all / (all + pt_isr + 1), 100.0 * pt_main[0] / (all + 1),
         100.0 * pt_main[1] / (all + 1), 100.0 * pt_main[2] / (all + 1),
         (unsigned long long)pt_isr, (unsigned long long)pt_lost_reads);
    for (int w = 0; w < 3; w++) {
    pslot *pm = pmain[w];
    int npm = npmain[w];
    uint64_t ptm = pt_main[w];
    if (!ptm)
        continue;
    qsort(pm, npm, sizeof *pm, by_t);
    logp(" == %s: %llu T", pwhere[w], (unsigned long long)ptm);
    for (int i = 0; i < npm && i < 45; i++) {
        const sym *y = pm[i].sym >= 0 ? &syms[pm[i].sym] : NULL;
        logp("  %-6s %5.1f%% %12llu T %10llu  %-28s %s%s", pwhere[w], 100.0 * pm[i].t / (ptm + 1),
             (unsigned long long)pm[i].t, (unsigned long long)pm[i].n,
             y ? y->name : "?", y ? y->module : "", y && y->group ? far_secs[y->group - 1] : "");
    }
    /* by module */
    {
        char mods[128][24];
        uint64_t mt[128] = {0};
        int nm = 0;
        for (int i = 0; i < npm; i++) {
            const char *m = pm[i].sym >= 0 ? syms[pm[i].sym].module : "?";
            int k;
            for (k = 0; k < nm && strcmp(mods[k], m); k++)
                ;
            if (k == nm && nm < 128)
                snprintf(mods[nm++], 24, "%s", m);
            if (k < 128)
                mt[k] += pm[i].t;
        }
        for (int pass = 0; pass < nm; pass++) {
            int b = -1;
            for (int k = 0; k < nm; k++)
                if (mt[k] && (b < 0 || mt[k] > mt[b]))
                    b = k;
            if (b < 0)
                break;
            logp("  %-6s module %5.1f%% %s", pwhere[w], 100.0 * mt[b] / (ptm + 1), mods[b]);
            mt[b] = 0;
        }
    }
    }
    for (int i = 0; i < npisr && i < 15; i++) {
        const sym *y = pisr[i].sym >= 0 ? &syms[pisr[i].sym] : NULL;
        logp("  isr  %5.1f%% %12llu T  %-28s %s", 100.0 * pisr[i].t / (pt_isr + 1),
             (unsigned long long)pisr[i].t, y ? y->name : "?", y ? y->module : "");
    }
}

/* ---- refshot: a TEST=1 tape's scene 1 driven for tools/zxgo/refcheck.py (the
 * MAME rig's refcheck.lua): when the program marks test_hook[1] C3h, the
 * fixture (DIR/fix.bin) into fix_ram and the scene started (1, arg 2: stop
 * after the shot); each segment asked for (test_hook[0] 80h + k) into script[]
 * and seg_len from DIR/segK.bin; when the shot is over (test_hook[0] DDh) the
 * store's three card RAM pages (D8h-DAh) into DIR/zx.store, and the played
 * time (test_t1, 60ths) logged "RC t1 N". */

static long slurp(const char *path, uint8_t *buf, long max)
{
    FILE *f = fopen(path, "rb");
    long n;
    if (!f)
        return -1;
    n = (long)fread(buf, 1, (size_t)max, f);
    fclose(f);
    return n;
}

static void poke_block(int addr, const uint8_t *d, long n)
{
    for (long i = 0; i < n; i++)
        zxdebug_write(dbg, ZX_SPACE_CPU, (uint32_t)(addr + i), d[i]);
}

static int refshot(const char *dir)
{
    static uint8_t buf[8192], store[3 * 4096];
    char path[1024];
    int hook = S("_test_hook"), fix = S("_fix_ram"), script = S("_script"), seglen = S("_seg_len");
    int t1 = S("_test_t1");
    double end = now_s() + 120;
    long n;
    while (!(peek(hook + 1) == 0xC3 && peek(hook) == 0)) {
        if (now_s() > end)
            return 0;
        sleep_ms(2);
    }
    snprintf(path, sizeof path, "%s/fix.bin", dir);
    if ((n = slurp(path, buf, sizeof buf)) < 0)
        return 0;
    zx_host_lock();
    poke_block(fix, buf, n);
    zxdebug_write(dbg, ZX_SPACE_CPU, (uint32_t)(hook + 2), 1);
    zxdebug_write(dbg, ZX_SPACE_CPU, (uint32_t)(hook + 3), 2);
    zxdebug_write(dbg, ZX_SPACE_CPU, (uint32_t)hook, 0x5A);
    zx_host_unlock();
    logp("RC fixture in (%ld bytes)", n);
    end = now_s() + 600;
    double said = 0;
    for (;;) {
        uint8_t h = peek(hook);
        if (now_s() > end)
            return 0;
        if (now_s() - said > 2) {
            said = now_s();
            logp("RC hook %02X %02X %02X %02X", h, peek(hook + 1), peek(hook + 2), peek(hook + 3));
        }
        if (h >= 0x80 && h < 0xA0) {
            snprintf(path, sizeof path, "%s/seg%d.bin", dir, h - 0x80);
            if ((n = slurp(path, buf, sizeof buf)) < 0)
                return 0;
            zx_host_lock();
            poke_block(script, buf, n);
            zxdebug_write(dbg, ZX_SPACE_CPU, (uint32_t)seglen, (uint8_t)n);
            zxdebug_write(dbg, ZX_SPACE_CPU, (uint32_t)(seglen + 1), (uint8_t)(n >> 8));
            zxdebug_write(dbg, ZX_SPACE_CPU, (uint32_t)hook, 0);
            zx_host_unlock();
        } else if (h == 0xDD)
            break;
        sleep_ms(1);
    }
    sleep_ms(200);                      /* (ten frames: the field settled) */
    zxdebug_read(dbg, ZX_SPACE_CARD, 0xD8 * 4096, store, sizeof store);
    snprintf(path, sizeof path, "%s/zx.store", dir);
    FILE *f = fopen(path, "wb");
    if (!f)
        return 0;
    fwrite(store, 1, sizeof store, f);
    fclose(f);
    logp("RC t1 %u", peekw(t1));
    return 1;
}

/* ---- steps ------------------------------------------------------------------------------ */

static void arg_text(const char *p, char *out, int outsz)
{
    while (*p == ' ' || *p == '\t')
        p++;
    int q = *p == '"', n = 0;
    if (q)
        p++;
    while (*p && n < outsz - 1 && (q ? *p != '"' : (*p != ' ' && *p != '\t' && *p != '\n')))
        out[n++] = *p++;
    out[n] = 0;
}

static const char *after_text(const char *p)
{
    while (*p == ' ' || *p == '\t')
        p++;
    if (*p == '"') {
        p++;
        while (*p && *p != '"')
            p++;
        if (*p)
            p++;
    } else
        while (*p && *p != ' ' && *p != '\t')
            p++;
    return p;
}

static int wait_text(const char *text, double secs)
{
    double end = now_s() + secs;
    while (now_s() < end) {
        if (screen_has(text))
            return 1;
        sleep_ms(100);
    }
    return screen_has(text);
}

/* the tape's program block (the fourth: header, loader, header, image at
 * its start, 6000h or a STATS=1 tape's 5E00h): its first bytes, to know it
 * has loaded */
static uint8_t image0[32];             /* (the block's LAST 32 bytes: in once the whole is) */
static int image_at = 0x6000, image_end;

static int read_tap(const char *path)
{
    FILE *f = fopen(path, "rb");
    uint8_t len[2], hdr[18];
    int n = 0;
    if (!f)
        return 0;
    while (fread(len, 1, 2, f) == 2) {
        long l = len[0] | len[1] << 8;
        if (n == 2 && l == 19 && fread(hdr, 1, 18, f) == 18) {
            image_at = hdr[14] | hdr[15] << 8;      /* (flag, type, name, length, then the start) */
            fseek(f, 1, SEEK_CUR);
            n++;
            continue;
        }
        if (n == 3) {
            /* flag, the bytes, the checksum: the last 32 of the bytes, and where
             * they go (the BSS among them as zeros: test_hook reads 0 till the
             * program runs) */
            int flag = fgetc(f), ok;
            long len = l - 2;
            fseek(f, len - (long)sizeof image0, SEEK_CUR);
            ok = flag == 0xFF && len > (long)sizeof image0 &&
                 fread(image0, 1, sizeof image0, f) == sizeof image0;
            image_end = image_at + (int)len;
            fclose(f);
            return ok;
        }
        fseek(f, l, SEEK_CUR);
        n++;
    }
    fclose(f);
    return 0;
}

static void appkeys(void);

static int boot_fast;                   /* "boot fast": back once the program is in (a TEST
                                           tape's handshake comes within 20 frames) */

static int boot(void)
{
    /* build/zx-godesk's steps: CONFIG's host 1 (the SD), the tape, slot 1, boot */
    if (!wait_text("Host Slots", 40))
        return 0;
    sleep_ms(1000);
    press("ENTER", 0.15);
    if (!wait_text("barrage.tap", 30))
        return 0;
    sleep_ms(3000);
    /* the bar (a yellow paper) on row 3, the tape's, under the list's header:
     * a key while CONFIG still reads the folder is lost */
    for (int i = 0;; i++) {
        uint8_t r2 = peek(0x5800 + 2 * 32 + 1), r3 = peek(0x5800 + 3 * 32 + 1);
        logp("bar: row 2 %02X, row 3 %02X", r2, r3);
        if (((r3 >> 3) & 7) == 6 && ((r2 >> 3) & 7) != 6)
            break;
        if (i == 8)
            return 0;
        press("CAPS+6", 0.15);
        sleep_ms(1000);
    }
    press("ENTER", 0.15);
    if (!wait_text("Put it in which slot?", 20))
        return 0;
    sleep_ms(1000);
    press("ENTER", 0.15);
    if (!wait_text("Back to the hosts", 20))
        return 0;
    appkeys();                          /* (now: CONFIG reads the slot's file again by its place in the list) */
    sleep_ms(1000);
    press("CAPS+SPACE", 0.3);
    if (!wait_text("Boot slot 1", 20))
        return 0;
    sleep_ms(1000);
    press("CAPS+SPACE", 0.3);
    /* the program is in once the block's last bytes are (the tape loads in
     * order), and runs once its frame interrupt counts */
    for (int i = 0; i < 900; i++) {
        uint8_t have[32];
        sleep_ms(100);
        zxdebug_read(dbg, ZX_SPACE_CPU, (uint32_t)(image_end - (int)sizeof have), have, sizeof have);
        if (memcmp(have, image0, sizeof have))
            continue;
        if (boot_fast)
            return 1;
        uint8_t a = peek(a_frames);
        sleep_ms(100);
        if (peek(a_frames) != a) {
            sleep_ms(500);
            return 1;
        }
    }
    return 0;
}

static int machine_by_name(const char *name)
{
    static const char *const names[ZX_MACHINE_COUNT] = {"16k", "48k", "plus", "128k",
                                                        "plus2", "plus2a", "plus3"};
    for (int i = 0; i < ZX_MACHINE_COUNT; i++)
        if (!strcmp(name, names[i]))
            return i;
    return -1;
}

static int run(const char *steps)
{
    FILE *f = fopen(steps, "r");
    char line[512];
    int lineno = 0;
    if (!f) {
        logp("FAIL: %s: %s", steps, strerror(errno));
        return 1;
    }
    while (fgets(line, sizeof line, f)) {
        char *p = line, text[256];
        lineno++;
        while (*p == ' ' || *p == '\t')
            p++;
        if (!*p || *p == ';' || *p == '\n')
            continue;
        p[strcspn(p, "\n")] = 0;
        logp("> %s", p);
        if (!strncmp(p, "model", 5)) {
            arg_text(p + 5, text, sizeof text);
            int m = machine_by_name(text);
            if (m < 0) {
                logp("FAIL line %d: no machine %s", lineno, text);
                return 1;
            }
            sampling = 0;
            zxsession_set_int(sess, "machine", m);
            zxsession_restart(sess);
        } else if (!strncmp(p, "boot", 4)) {
            boot_fast = strstr(p, "fast") != NULL;
            if (!boot()) {
                logp("FAIL line %d: no boot", lineno);
                print_screen();
                return 1;
            }
            sampling = 1;
            logp("booted");
        } else if (!strncmp(p, "wait", 4)) {
            arg_text(p + 4, text, sizeof text);
            double secs = atof(after_text(p + 4));
            if (!wait_text(text, secs)) {
                logp("FAIL line %d: no \"%s\" after %.0f s", lineno, text, secs);
                print_screen();
                return 1;
            }
        } else if (!strncmp(p, "key", 3)) {
            arg_text(p + 3, text, sizeof text);
            double secs = atof(after_text(p + 3));
            press(text, secs > 0 ? secs : 0.15);
        } else if (!strncmp(p, "sleep", 5))
            sleep_ms((int)(atof(p + 5) * 1000));
        else if (!strncmp(p, "play", 4))
            play(atof(p + 4), 0);
        else if (!strncmp(p, "profile", 7))
            profile(atof(p + 7));
        else if (!strncmp(p, "refshot", 7)) {
            arg_text(p + 7, text, sizeof text);
            if (!refshot(text)) {
                logp("FAIL line %d: no shot", lineno);
                return 1;
            }
        }
        else if (!strncmp(p, "dumps", 5)) {
            double secs = 0, every = 0;
            sscanf(p + 5, "%lf %lf", &secs, &every);
            play(secs, every);
        } else if (!strncmp(p, "dump", 4)) {
            arg_text(p + 4, text, sizeof text);
            dump(text);
        } else if (!strncmp(p, "shot", 4)) {
            arg_text(p + 4, text, sizeof text);
            shot(text);
        } else if (!strncmp(p, "text", 4))
            print_screen();
        else if (!strncmp(p, "peek", 4)) {
            /* peek SYM N: N bytes at the map's SYM, "PEEK SYM: XX XX" */
            char name[64], hex[256];
            int cnt = 1, a, k = 0;
            if (sscanf(p + 4, "%63s %d", name, &cnt) < 1 || (a = S_opt(name)) < 0) {
                logp("FAIL line %d: no symbol", lineno);
                return 1;
            }
            for (int i = 0; i < cnt && i < 64; i++)
                k += snprintf(hex + k, sizeof hex - (size_t)k, "%02X ", peek(a + i));
            logp("PEEK %s: %s", name, hex);
        } else if (!strncmp(p, "pass", 4))
            break;
        else {
            logp("FAIL line %d: what is \"%s\"?", lineno, p);
            return 1;
        }
    }
    fclose(f);
    return 0;
}

static void finish(void)
{
    /* the stack's low-water mark: A5h from the variables' end up */
    int tail = S("__BSS_END_tail"), n = 0;
    uint8_t buf[1024];
    zxdebug_read(dbg, ZX_SPACE_CPU, (uint32_t)tail, buf, sizeof buf);
    while (n < (int)sizeof buf && buf[n] == 0xA5)
        n++;
    logp("GUARD %ld frames, %ld missed", frames_seen, misses);
    logp("STACK %d bytes never touched above %04X (to the engine: %d)", n, tail, 0xDC03 - tail);
}

int main(int argc, char **argv)
{
    if (argc != 6) {
        fprintf(stderr, "usage: zxprobe OUTDIR MAP TAP LIBFUJINET STEPS\n");
        return 2;
    }
    outdir = argv[1];
    load_map(argv[2]);
    const char *tap = argv[3], *lib = argv[4], *steps = argv[5];
    if (!read_tap(tap)) {
        fprintf(stderr, "zxprobe: %s: no program block\n", tap);
        return 2;
    }
    char cfg[1024], dat[1024], path[1024];
    mkdir(outdir, 0755);
    snprintf(cfg, sizeof cfg, "%s/config", outdir);
    snprintf(dat, sizeof dat, "%s/data", outdir);
    {   /* a fresh session each run: CONFIG lists the SD's files by place */
        char cmd[2200];
        snprintf(cmd, sizeof cmd, "rm -rf '%s' '%s'", cfg, dat);
        if (system(cmd) != 0)
            return 2;
    }
    mkdir(cfg, 0755);
    mkdir(dat, 0755);
    snprintf(path, sizeof path, "%s/probe.txt", outdir);
    logf_ = fopen(path, "w");
    snprintf(path, sizeof path, "%s/samples.csv", outdir);
    csv = fopen(path, "w");
    if (!logf_ || !csv)
        return 2;
    fprintf(csv, "t,fuse,zxf,fc,phase,round,turn,myseat,live,script,late,myturn,nd,cells,fire,fscan,"
                 "req,lat,latmax,full,sreal,sframes,sn,seglen,segno,segsid,tv,engine,states,huds,"
                 "h_other,h_wait,h_render,h_player,h_net,h_frame,h_hud,h_terrain,h_decode,h_state,"
                 "h_aim,h_room\n");
    {
        const char *nm = getenv("NAMCO");
        load_namco(nm ? nm : "gfx/coco/namco.bin");
    }
    a_frames = S("_zx_frames");
    a_fc = S("_frame_count");
    a_st = S("_st");
    a_live = S("_fld_live");
    a_script = S("_in_script");
    a_late = S("_ply_late");
    a_nd = S("_fld_nd");
    a_myturn = S("_my_turn");
    a_seglen = S("_seg_len");
    a_segno = S("_seg_no");
    a_segsid = S("_seg_sid");
    a_tv = S("_net_tv");
    a_engine = S("_zx_engine");
    have_stats = S_opt("_zs_hist") >= 0;   /* (a STATS=1 tape; a TEST=1 one has none) */
    if (have_stats) {
    a_zs_hist = S("_zs_hist");
    a_zs_cells = S("_zs_cells");
    a_zs_fire = S("_zs_fire");
    a_zs_fscan = S("_zs_fscan");
    a_zs_req = S("_zs_req");
    a_zs_lat = S("_zs_lat");
    a_zs_latmax = S("_zs_latmax");
    a_zs_full = S("_zs_full");
    a_zs_states = S("_zs_states");
    a_zs_huds = S("_zs_huds");
    a_seg_real = S("_h89_seg_real");
    a_seg_frames = S("_h89_seg_frames");
    a_seg_n = S("_h89_seg_n");
    }

    zxsession_paths paths = {cfg, dat, lib, NULL};
    sess = zxsession_new(&paths);
    if (!sess)
        return 1;
    zxsession_start_opts opts;
    zxsession_default_opts(sess, &opts);
    opts.enable_audio = 0;
    opts.enable_gamepad = 0;
    t0 = now_s();
    if (zxsession_start(sess, &opts) != 0) {
        logp("FAIL: %s", zxsession_last_error(sess));
        return 1;
    }
    dbg = zxsession_debugger(sess);
    {
        char dest[1024];
        if (zxsession_import_to_sd(sess, tap, dest, sizeof dest) != 0) {
            logp("FAIL: %s: %s", tap, zxsession_last_error(sess));
            return 1;
        }
        logp("imported %s", dest);
    }
    pthread_t th;
    pthread_create(&th, NULL, sampler, NULL);
    int rc = run(steps);
    sampling = 0;
    sleep_ms(50);
    finish();
    sampler_quit = 1;
    pthread_join(th, NULL);
    fclose(csv);
    logp(rc ? "FAIL" : "PASS");
    fclose(logf_);
    _exit(rc);                          /* (the session's threads: no teardown wait) */
}

/* the lobby's appkeys (creator 1, app 1): the name (key 0), the room (13h);
 * written once the tape is in slot 1 (a FujiNet/ folder would come first in
 * the list, and CONFIG takes the slot's file by its place) */
static void appkeys(void)
{
    char path[1024];
    {
        const char *sd = zxsession_sd_path(sess);
        const char *name = getenv("NAME"), *room = getenv("ROOM");
        FILE *k;
        snprintf(path, sizeof path, "%s/FujiNet", sd);
        mkdir(path, 0755);
        snprintf(path, sizeof path, "%s/FujiNet/00010100.key", sd);
        if ((k = fopen(path, "w"))) {
            fputs(name ? name : "ZX", k);
            fclose(k);
        }
        snprintf(path, sizeof path, "%s/FujiNet/00010113.key", sd);
        if ((k = fopen(path, "w"))) {
            fputs(room ? room : "tcp://127.0.0.1:9913/?table=dev1", k);
            fclose(k);
        }
    }
}
