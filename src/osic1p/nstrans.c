/*
 * nstrans.c -- the link to the server on the Challenger 1P: an N:TCP socket
 * on the FujiNet card, spoken to in FujiBus packets by hand through its
 * pipe at $C200, never waited on (FujiBlast's src/osic1p/nstrans.c, from
 * the H89's src/h89/nstrans.c, whose card speaks the same packets; with
 * FujiBarrage's hold).
 *
 * fujinet-lib's fuji_bus_call writes a request, then spins until the reply
 * has come in whole: the game would stop for every round trip. Here a
 * request is written whole and its reply gathered from the pipe on the
 * passes that follow.
 *
 * Each step is one of: a WRITE of the frames queued (it goes first), else
 * a STATUS, whose reply says how many bytes wait and whether the socket is
 * up, and a READ only when some do (older firmware lost the bytes a short
 * READ left behind).
 *
 * A packet: device, command, length (16 bits, the header's 6 bytes
 * included), a checksum of it all (taken with itself 0), a field
 * descriptor, then the fields and data; SLIP-framed on the wire. The reply
 * is the same, with ACK (06h) for the command.
 *
 * nst_frame takes the bytes up to a frame's end, undoes the COBS and
 * checks the Fletcher sum. The open and the close, the appkeys (fuji.c)
 * and the boot mode are calls waited for (ns_call: fujinet-lib's
 * fuji_bus_call on these packets, so the program needs none of the lib);
 * before one, or before the disk is read (an overlay: ovl.s), the call
 * going finishes. While a script plays (nst_hold) no STATUS is asked. The
 * per-byte loops are src/osic1p/nsfast.s.
 */
#include <string.h>
#include "nstrans.h"
#include "plat.h"
#include "osi.h"

#define DEV_NET   0x71          /* N1: */
#define C_STATUS  0x53
#define C_READ    0x52
#define C_WRITE   0x57
#define C_OPEN    0x4F
#define C_CLOSE   0x43
#define F_DATA    0x08
#define F_A1A2_D  0x0A          /* two 8-bit fields, then data */
#define F_REPLY   0x10
#define F_B12_D   0x0D          /* a 16-bit field, then data */
#define F_B12_R   0x15          /* a 16-bit field; data back */
#define ACK       0x06

#define WAIT_MAX   90           /* jiffies for a reply before it's given up */
#define CALL_WAIT  300          /* (a call waited for: an open is a connect) */
#define DOWN_AFTER 60           /* statuses saying the socket is shut */
#define WRITE_TRIES 10
#ifndef STATUS_EVERY
#define STATUS_EVERY 2          /* jiffies between STATUSes, at least (the server
                                 * pushes 20 a second at most) */
#endif
#define FMAX 136                /* an encoded frame, at most (nsfast.s's too) */
#define OMAX 64                 /* a frame we send, at most */
#define RBUF 255                /* the most a read takes (8-bit: nsfast.s) */
#define QBUF 96                 /* frames flushed, not yet written */

/* the card's pipe STATUS: a signature in bits 6-1 */
#define ST_SIG_MASK 0x7E
#define ST_SIG      0x2C

enum { T_IDLE, T_STATUS, T_READ, T_WRITE };

uint8_t nst_buf[FMAX];
#pragma bss-name (push, "LOWBSS")       /* (below the program, beside net.c's) */
uint8_t rbuf[RBUF];             /* (nsfast.s decodes it) */
static uint8_t qbuf[QBUF];                  /* frames flushed, not yet written */
static uint8_t obuf[OMAX];                  /* the frame being put */
#pragma bss-name (pop)
static uint8_t tbuf[2 + QBUF];              /* the write going: its length, the frames */

uint8_t nst_taken;
uint16_t nst_reads, nst_bad;    /* for a rig: READs done, replies bad or late */

static char dev[72];
static uint8_t open_aux[2 + sizeof(dev)];
static uint8_t state, down, wtries, is_open, lost, garbled, hold, held;
uint8_t rlen, rpos;
static uint16_t polled, started, want;
uint8_t ns_dec[4];              /* the frame being decoded: */
#define dlen  ns_dec[0]         /* its length so far */
#define drem  ns_dec[1]         /* bytes before the next COBS code */
#define dzero ns_dec[2]         /* a 0 comes before the next code */
#define dbad  ns_dec[3]         /* too long: wait for the next 0 */
uint8_t ns_decode(void);        /* nsfast.s */
static uint8_t olen, oover, qlen, tlen;

/* the reply coming in (nsfast.s's ns_collect reads it) */
uint8_t ns_hdr[6];
uint8_t *ns_dptr;               /* the data's place, less 6 (the header's) */
uint16_t ns_dend, ns_got;       /* 6 + the room for the data; bytes in */
uint8_t ns_sum, ns_inframe, ns_esc;
static uint8_t sbuf[4];
uint8_t ns_collect(void);                       /* nsfast.s */
uint8_t __fastcall__ ns_fletcher(uint8_t len);
uint16_t nst_bytes;             /* for a rig: bytes read */

/* A request goes, whole (nsfast.s's ns_request); its reply's data will land
 * in to[0..max). */
uint8_t ns_rq[6];
const uint8_t *ns_rq_data;
uint8_t ns_rq_n, ns_stuck;
void ns_request(void);

static uint8_t rq_dev = DEV_NET, rq_cmd, rq_fields, rq_n;
static const uint8_t *rq_data;
static uint8_t *rq_to;
static uint8_t rq_max;

static void request(void)
{
    ns_dptr = rq_to - 6;
    ns_dend = rq_max + 6;
    ns_got = 0;
    ns_sum = 0;
    ns_inframe = 1;                 /* (its first END may be lost) */
    ns_esc = 0;
    started = frame_count;
    ns_rq[0] = rq_dev;
    ns_rq[1] = rq_cmd;
    ns_rq[2] = 6 + rq_n;
    ns_rq[3] = 0;
    ns_rq[4] = 0;
    ns_rq[5] = rq_fields;
    ns_rq_data = rq_data;
    ns_rq_n = rq_n;
    ns_request();
}

/* The reply, judged once its header's length is in (its last END isn't
 * waited for: it may be lost): 1 an ACK, 2 bad (or a NAK). */
static uint8_t judge(void)
{
    ns_inframe = 0;
    if (ns_got != (ns_hdr[2] | (uint16_t)ns_hdr[3] << 8) || ns_sum != ns_hdr[4]
        || ns_hdr[0] != ns_rq[0])
        return 2;
    return ns_hdr[1] == ACK ? 1 : 2;
}

uint16_t nst_req[3];            /* for a rig: STATUS, READ, WRITE requests */
static void start_status(void)
{
    ++nst_req[0];
    rq_cmd = C_STATUS;
    rq_fields = F_REPLY;
    rq_data = 0;
    rq_n = 0;
    rq_to = sbuf;
    rq_max = sizeof(sbuf);
    request();
    state = T_STATUS;
}

static void start_read(void)
{
    static uint8_t len[2];
    len[0] = (uint8_t)want;
    len[1] = want >> 8;
    ++nst_req[1];
    rq_cmd = C_READ;
    rq_fields = F_B12_R;
    rq_data = len;
    rq_n = 2;
    rq_to = rbuf;
    rq_max = sizeof(rbuf);
    request();
    state = T_READ;
}

static void start_write(void)
{
    ++nst_req[2];
    rq_cmd = C_WRITE;
    rq_fields = F_B12_D;
    rq_data = tbuf;
    rq_n = tlen;
    rq_to = 0;
    rq_max = 0;
    request();
    state = T_WRITE;
}

/* One look at the wire: what finished is taken, and the next call started. */
static void step(void)
{
    uint8_t res;

    if (state != T_IDLE) {
        res = ns_collect() ? judge() : 0;
        if (res == 0 && (uint16_t)(frame_count - started) < WAIT_MAX)
            return;                         /* still going */
        if (res != 1)
            ++nst_bad;
        switch (state) {
        case T_STATUS:
            state = T_IDLE;
            if (res != 1)
                break;
            if (sbuf[2])                    /* connected */
                down = 0;
            else if (down < 255)
                ++down;
            want = sbuf[0] | (uint16_t)sbuf[1] << 8;
            if (want && !hold && !held) {
                if (want > sizeof(rbuf))
                    want = sizeof(rbuf);
                start_read();
                return;
            }
            break;
        case T_READ:
            state = T_IDLE;
            ++nst_reads;
            if (res == 1) {
                rlen = ns_got - 6 > sizeof(rbuf) ? sizeof(rbuf) : (uint8_t)(ns_got - 6);
                rpos = 0;
                nst_bytes += rlen;
            } else {
                garbled = 1;                /* (the FujiNet took them from the socket all the same) */
            }
            return;                         /* (the bytes first) */
        case T_WRITE:
            state = T_IDLE;
            if (res != 1 && ++wtries < WRITE_TRIES) {
                start_write();              /* the same again */
                return;
            }
            if (res != 1)
                lost = 1;
            tlen = 0;
            break;
        }
    }
    if (hold)
        return;
    if (qlen) {
        tbuf[0] = qlen;
        tbuf[1] = 0;
        memcpy(tbuf + 2, qbuf, qlen);
        tlen = qlen + 2;
        qlen = 0;
        wtries = 0;
        start_write();
        return;
    }
    if (!held && (uint16_t)(frame_count - polled) >= STATUS_EVERY) {
        polled = frame_count;
        start_status();
    }
}

/* What's going finishes (bounded: a reply that never comes times out). */
static void quiesce(void)
{
    hold = 1;                               /* (nothing new starts) */
    while (state != T_IDLE) {
        osi_ms();                           /* (the clock runs on) */
        step();
    }
    hold = 0;
}

/* A call waited for: dev's cmd with fields and n bytes of data (its aux
 * fields first); the reply's data into to[0..max). 1 if it was ACKed. */
uint8_t ns_call(uint8_t dev, uint8_t cmd, uint8_t fields, const uint8_t *data, uint8_t len,
                uint8_t *dest, uint8_t max)
{
    if (is_open)
        quiesce();
    rq_cmd = cmd;
    rq_fields = fields;
    rq_data = data;
    rq_n = len;
    rq_to = dest;
    rq_max = max;
    rq_dev = dev;
    request();
    rq_dev = DEV_NET;
    while ((uint16_t)(frame_count - started) < CALL_WAIT) {
        osi_ms();
        if (ns_collect())
            return judge() == 1;
    }
    ns_inframe = 0;
    return 0;
}

uint8_t nst_open(const char *host, uint16_t port)
{
    uint8_t idx;
    char *pos = dev, num[6];
    const char *src = "N:TCP://";

    nst_close();
    if ((PIPE_STATUS & ST_SIG_MASK) != ST_SIG)
        return 0;                   /* no card */
    while (*src)
        *pos++ = *src++;
    while (*host && pos < dev + sizeof(dev) - 8)
        *pos++ = *host++;
    *pos++ = ':';
    idx = 5;
    num[5] = 0;
    do {
        num[--idx] = '0' + port % 10;
        port /= 10;
    } while (port);
    strcpy(pos, num + idx);
    strcat(pos, "/");
    state = T_IDLE;
    rlen = rpos = 0;
    dlen = drem = dzero = dbad = 0;
    olen = oover = qlen = tlen = 0;
    down = lost = garbled = 0;
    nst_taken = 0;
    polled = frame_count - STATUS_EVERY;
    open_aux[0] = 0x0C;             /* read/write */
    open_aux[1] = 0;                /* no translation */
    strcpy((char *)open_aux + 2, dev);
    if (!ns_call(DEV_NET, C_OPEN, F_A1A2_D, open_aux, 2 + strlen(dev), 0, 0))
        return 0;
    is_open = 1;
    nst_put(0);                     /* ends whatever came before: our first frame is clean */
    return 1;
}

void nst_close(void)
{
    if (is_open) {
        is_open = 0;
        quiesce();
        qlen = tlen = 0;
        ns_call(DEV_NET, C_CLOSE, 0, 0, 0, 0, 0);
    }
}

/* A frame is gathered, then queued for the next write at its closing 0. */
void __fastcall__ nst_put(uint8_t byte)
{
    if (olen < OMAX)
        obuf[olen++] = byte;
    else
        oover = 1;
    if (byte)
        return;
    if (!oover && is_open && qlen + olen <= sizeof(qbuf)) {
        memcpy(qbuf + qlen, obuf, olen);
        qlen += olen;
        if (state == T_IDLE)
            step();                         /* it goes now */
    } else if (is_open) {
        lost = 1;                           /* a frame that can't go: the link is out of step */
    }
    olen = oover = 0;
}

/* The frame's end: its Fletcher sum checked (nsfast.s); its length, or 255. */
static uint8_t frame_end(void)
{
    uint8_t len = dlen;
    if (dbad || drem || len < 3)
        return 255;
    len -= 2;
    return ns_fletcher(len) ? len : 255;
}

/* Bytes up to a frame's end, the COBS undone as they come (nsfast.s's
 * ns_decode, up to and with a 0): a code byte n says n-1 bytes follow, then
 * a 0 (unless n is $FF, or the frame ends). */
uint8_t nst_frame(void)
{
    uint8_t len;
    if (rpos >= rlen && is_open)
        step();
    while (rpos < rlen) {
        if (!ns_decode())
            break;                      /* (all taken, no end yet) */
        len = dlen || drem || dbad ? frame_end() : 0;
        dlen = drem = dzero = dbad = 0;
        if (len)
            return len;
    }
    return 0;
}

uint8_t nst_lost(void)
{
    return is_open && (lost || down >= DOWN_AFTER);
}

uint8_t nst_garbled(void)
{
    uint8_t was = garbled;
    garbled = 0;
    return was;
}

/* The appkeys (fujinet-lib) take the bus: what's going first finishes. */
void nst_pause(void)
{
    quiesce();
}

void nst_resume(void)
{
}

/* a script plays: no status asked till it is over (a write still goes) */
void nst_hold(void)
{
    held = 1;
}

void nst_wake(void)
{
    held = 0;
    polled = frame_count - STATUS_EVERY;        /* (ask at once) */
    if (is_open && state == T_IDLE)
        step();
}

/* the overlay loader reads the card's disk (ovl.s): the request in flight
 * finishes first */
void ovl_quiesce(void)
{
    if (is_open)
        quiesce();
}
