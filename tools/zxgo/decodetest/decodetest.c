/* decodetest.c -- src/zxspectrum/nsta.asm's nst_scan against the C decoder it
 * replaced (nstrans.c's nst_frame before it), on z88dk-ticks: random streams
 * (good frames, bad sums, garbage, frames too long, empty ones) read in
 * random pieces through both, every answer and all the state compared.
 * tools/zxgo/decodetest/run.sh builds and runs it; it prints PASS or the
 * first difference, and the T-states a byte for both. */
#include <stdio.h>
#include <string.h>
#include <stdint.h>

#ifndef ROUNDS
#define ROUNDS 400
#endif
#define RMAX 256
#define FMAX 136

/* nsta.asm's state */
uint8_t nst_rbuf[RMAX];
uint16_t nst_rlen, nst_rpos;
uint8_t nst_dlen, nst_drem, nst_dzero, nst_dbad, nst_taken;
uint8_t nst_buf[FMAX];
uint8_t nst_scan(void);

/* the C, as it was */
static uint8_t rbuf[RMAX];
static uint16_t rlen, rpos;
static uint8_t dlen, drem, dzero, dbad, taken;
static uint8_t buf[FMAX];

static uint8_t add255(uint8_t a, uint8_t b)
{
    a += b;
    if (a < b)
        ++a;
    return a == 255 ? 0 : a;
}

static uint8_t frame_end(void)
{
    uint8_t i, o = dlen, s1 = 0, s2 = 0;
    if (dbad || drem || o < 3)
        return 255;
    o -= 2;
    for (i = 0; i < o; ++i) {
        s1 = add255(s1, buf[i]);
        s2 = add255(s2, s1);
    }
    if (s1 != buf[o] || s2 != buf[o + 1])
        return 255;
    return o;
}

static uint8_t ref_scan(void)
{
    uint8_t c, n;
    while (rpos < rlen) {
        c = rbuf[rpos++];
        ++taken;
        if (!c) {
            n = dlen || drem || dbad ? frame_end() : 0;
            dlen = drem = dzero = dbad = 0;
            if (n)
                return n;
            continue;
        }
        if (dlen >= FMAX - 1) {
            dbad = 1;
            continue;
        }
        if (!drem) {
            if (dzero)
                buf[dlen++] = 0;
            drem = c - 1;
            dzero = c < 0xFF;
        } else {
            buf[dlen++] = c;
            --drem;
        }
    }
    return 0;
}

static uint16_t seed = 0xACE1;
static uint8_t rnd(void)
{
    seed ^= seed << 7;
    seed ^= seed >> 9;
    seed ^= seed << 8;
    return (uint8_t)seed;
}

/* the stream: frames as the server makes them, with faults */
static uint8_t stream[2048];
static uint16_t slen;

static void put(uint8_t c)
{
    if (slen < sizeof stream)
        stream[slen++] = c;
}

static void frame(void)
{
    static uint8_t raw[300], enc[320];
    uint16_t n, i, o = 0, code_at = 0;
    uint8_t kind = rnd() & 15, s1 = 0, s2 = 0, code = 1;
    n = kind == 0 ? 140 + (rnd() & 63) : 1 + (rnd() % 120);    /* (0: too long) */
    for (i = 0; i < n; ++i) {
        uint8_t r = rnd();
        raw[i] = (r & 3) == 0 ? 0 : r & 7 ? r : 0xFF;
        s1 = add255(s1, raw[i]);
        s2 = add255(s2, s1);
    }
    raw[n++] = s1;
    raw[n++] = s2;
    if (kind == 1)
        raw[rnd() % n] ^= 1 + (rnd() & 7);             /* a bad sum */
    /* COBS */
    enc[o++] = 0;
    for (i = 0; i < n; ++i) {
        if (raw[i] == 0) {
            enc[code_at] = code;
            code_at = o++;
            code = 1;
        } else {
            enc[o++] = raw[i];
            if (++code == 0xFF) {
                enc[code_at] = code;
                code_at = o++;
                code = 1;
            }
        }
    }
    enc[code_at] = code;
    if (kind == 2 && o > 2)
        o -= 1 + rnd() % (o - 1);                      /* cut short */
    for (i = 0; i < o; ++i)
        put(enc[i]);
    if (kind == 3)
        for (i = rnd() & 15; i; --i)
            put(rnd() | 1);                            /* garbage before the 0 */
    put(0);
    if (kind == 4)
        put(0);                                        /* an empty frame */
}

static uint16_t fails;
static uint32_t nbytes;
static uint32_t frames_ok;

static uint8_t same(uint8_t a, uint8_t b, const char *what, uint16_t at)
{
    if (a == b)
        return 1;
    if (fails++ < 8)
        printf("DIFF %s at %u: C %u, asm %u\n", what, at, a, b);
    return 0;
}

int main(void)
{
    uint16_t round, p, k, i;
    for (round = 0; round < ROUNDS && fails < 8; ++round) {
        slen = 0;
        while (slen < sizeof stream - 330)
            frame();
        for (p = 0; p < slen && fails < 8;) {
            k = 1 + (rnd() & 0xFF);                    /* a read: 1-256 bytes */
            if (rnd() & 1)
                k = 1 + (rnd() & 7);
            if (k > slen - p)
                k = slen - p;
            memcpy(rbuf, stream + p, k);
            memcpy(nst_rbuf, stream + p, k);
            rlen = nst_rlen = k;
            rpos = nst_rpos = 0;
            p += k;
#ifdef TIME_ONLY                    /* (TIME_ONLY=1 the C, 2 the asm, 3 neither: run.sh time) */
            if (TIME_ONLY == 1)
                while (ref_scan())
                    ;
            else if (TIME_ONLY == 2)
                while (nst_scan())
                    ;
            nbytes += k;
            continue;
#endif
            for (;;) {
                uint8_t a = ref_scan(), b = nst_scan();
                same(a, b, "answer", p);
                same(rpos, nst_rpos, "rpos", p);
                same(taken, nst_taken, "taken", p);
                same(dlen, nst_dlen, "dlen", p);
                same(drem, nst_drem, "drem", p);
                same(dzero, nst_dzero, "dzero", p);
                same(dbad, nst_dbad, "dbad", p);
                if (a && a != 255) {
                    ++frames_ok;
                    for (i = 0; i < a; ++i)
                        if (!same(buf[i], nst_buf[i], "byte", i))
                            break;
                }
                if (!a || a != b)
                    break;
            }
        }
    }
#ifdef TIME_ONLY
    printf("BYTES %lu\n", (unsigned long)nbytes);
#endif
    printf("%s: %lu good frames compared, %u differences\n", fails ? "FAIL" : "PASS",
           (unsigned long)frames_ok, fails);
    return fails != 0;
}
