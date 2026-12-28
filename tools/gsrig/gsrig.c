/*
 * gsrig.c -- the Apple IIgs build live: GSplus's core (a private, patched
 * copy: patch.py) as a machine with a FujiNet on its SmartPort, driven by a
 * script. The counterpart of tools/a2rig; it is GSplus's "driver" here, so
 * there is no window. The FujiNet is fujinet-go-apple2-desktop's
 * libfujinet.so in this process, reached as AppleWin reaches it: SmartPort
 * calls as SLIP packets over TCP on port 1985 (docs in the desktop's
 * AppleWin, source/devrelay).
 *
 *   GSplus -config FILE    with, in the environment:
 *     GSRIG_FN      libfujinet.so ("": no FujiNet, the config's disks)
 *     GSRIG_ROOT    FujiNet's root (fnconfig.ini, data/, SD/)
 *     GSRIG_SCRIPT  the script
 *     GSRIG_OUT     where its output goes
 *     GSRIG_FAST    frames flat out
 *
 * Script, one command a line (# comments; numbers decimal or 0x hex; ADDR
 * 24 bits, bank first):
 *   wait N            N frames (sixtieths)
 *   until ADDR V [N]  until the byte at ADDR is V (at most N frames, 3600)
 *   untilne ADDR V [N]
 *   peek ADDR [N]     print N bytes
 *   dump FILE ADDR N  N bytes to OUTDIR/FILE
 *   load FILE ADDR    a file into memory
 *   poke ADDR V
 *   regs              the 65816's registers, the speed, the video's switches
 *   key K             a key, down then up (a character, or a number: 13
 *                     RETURN, 27 ESC, 8 left, 21 right, 11 up, 10 down)
 *   keydown K / keyup K
 *   joy X Y           the stick, -32768..32767 each
 *   btn N 0|1         button 0 or 1
 *   snap NAME         the screen as GSplus draws it, to OUTDIR/NAME.png
 *   film N NAME       N frames, every 4th to OUTDIR/NAME-NNN.png
 *   wav N FILE        N frames, the sound (48 kHz stereo) to OUTDIR/FILE
 *   prof N FILE       N frames, PC samples to OUTDIR/FILE ("BBAAAA COUNT")
 *   watch EVERY FILE ADDR N [ADDR N ...]   from here on, every EVERY frames,
 *                     those bytes on the end of OUTDIR/FILE, gzipped (watch 0: no more)
 *   text              the text screen (40 or 80 columns)
 *   print TEXT
 */
#define _GNU_SOURCE
#include "defc.h"
#include "glog.h"
#include "sound.h"

#include <arpa/inet.h>
#include <dlfcn.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <pthread.h>
#include <semaphore.h>
#include <stdarg.h>
#include <sys/socket.h>
#include <zlib.h>

#define SLIP_PORT 1985
#define FB_W 1024
#define FB_H 640

extern Engine_reg engine;
extern int g_cur_a2_stat;
extern int g_c036_val_speed;
extern int g_audio_enable;
extern int g_joystick_type, g_joystick_native_type1;
extern int g_paddle_buttons;
extern int g_paddle_val[];
extern int g_video_act_width, g_video_act_height;
extern double g_cur_dcycs;
extern int g_screen_depth;
extern int g_lores_colors[];
extern word32 g_palette_8to1624[256];
extern word32 g_a2palette_8to1624[256];
extern Kimage g_mainwin_kimage;
extern word32 *g_sound_shm_addr;
extern int rig_a2code(int ascii, int *shift);           /* adb.c, patched in */
extern int get_byte_at_address(int addr);
void paddle_update_trigger_dcycs(double dcycs);

int g_screen_mdepth = 0;
int g_screenshot_requested = 0;
int g_use_shmem = 0;
int rig_fast;

static const char *outdir = ".";
static FILE *res;
static long frames;
static word32 fb[FB_W * FB_H];

static void say(const char *fmt, ...) {
  va_list ap;
  va_start(ap, fmt);
  vprintf(fmt, ap);
  va_end(ap);
  fflush(stdout);
  if (res) {
    va_start(ap, fmt);
    vfprintf(res, fmt, ap);
    va_end(ap);
    fflush(res);
  }
}

/* ---- FujiNet: SmartPort over SLIP ---------------------------------------- */

typedef int (*start_fn)(const char *, const char *, const char *, const char *, int);
static int sock = -1, devices, disk_unit = 1;
static byte seq;

static int slip_send(const byte *p, int n) {
  static byte out[4096 * 2 + 64];
  int o = 0, i;
  out[o++] = 0xc0;
  for (i = 0; i < n; ++i) {
    if (p[i] == 0xc0) { out[o++] = 0xdb; out[o++] = 0xdc; }
    else if (p[i] == 0xdb) { out[o++] = 0xdb; out[o++] = 0xdd; }
    else out[o++] = p[i];
  }
  out[o++] = 0xc0;
  return send(sock, out, o, MSG_NOSIGNAL) == o;
}

static int slip_recv(byte *p, int max) {
  static byte buf[4096];
  static int have, at;
  int n = 0, in = 0, esc = 0;
  for (;;) {
    byte c;
    if (at == have) {
      have = recv(sock, buf, sizeof(buf), 0);
      at = 0;
      if (have <= 0) { have = 0; return -1; }
    }
    c = buf[at++];
    if (c == 0xc0) {
      if (in && n) return n;
      in = 1;
      n = 0;
    } else if (in) {
      if (esc) { c = c == 0xdc ? 0xc0 : 0xdb; esc = 0; }
      else if (c == 0xdb) { esc = 1; continue; }
      if (n < max) p[n++] = c;
    }
  }
}

/* A SmartPort call: its error, and the answer's data in ans (n of them). */
static byte ans[4096];
static int ansn;

static int sp_call(int cmd, int params, int unit, const byte *arg, int argn, const byte *data, int n) {
  static byte pk[4096];
  int r;
  byte me = seq++;
  memset(pk, 0, 11);
  pk[0] = me;
  pk[1] = cmd;
  pk[2] = params;
  pk[3] = unit;
  if (argn) memcpy(pk + 6, arg, argn);
  if (n) memcpy(pk + 11, data, n);
  ansn = 0;
  if (sock < 0 || !slip_send(pk, 11 + n)) return 0x27;
  do {
    r = slip_recv(pk, sizeof(pk));
    if (r < 2) { say("gsrig: FujiNet does not answer call %02x\n", cmd); return 0x27; }
  } while (pk[0] != me);
  ansn = r - 2;
  memcpy(ans, pk + 2, ansn);
  return pk[1];
}

static int fn_begin(const char *lib, const char *root) {
  static char cfg[600], sd[600], data[600];
  static const byte three[2] = { 3, 0 };
  struct sockaddr_in a;
  struct timeval tv = { 30, 0 };
  int one = 1, l = socket(AF_INET, SOCK_STREAM, 0), i;
  void *h;
  start_fn start;
  setsockopt(l, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
  memset(&a, 0, sizeof(a));
  a.sin_family = AF_INET;
  a.sin_port = htons(SLIP_PORT);
  a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  if (bind(l, (struct sockaddr *)&a, sizeof(a)) || listen(l, 1)) { perror("gsrig: 1985"); return 0; }
  h = dlopen(lib, RTLD_NOW | RTLD_LOCAL);
  if (!h || !(start = (start_fn)dlsym(h, "fujinet_desktop_start_runtime"))) {
    fprintf(stderr, "gsrig: %s\n", dlerror());
    return 0;
  }
  snprintf(cfg, sizeof(cfg), "%s/fnconfig.ini", root);
  snprintf(sd, sizeof(sd), "%s/SD", root);
  snprintf(data, sizeof(data), "%s/data", root);
  if (!start(root, cfg, sd, data, SLIP_PORT)) { fprintf(stderr, "gsrig: FujiNet did not start\n"); return 0; }
  setsockopt(l, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
  sock = accept(l, 0, 0);
  if (sock < 0) { perror("gsrig: accept"); return 0; }
  setsockopt(sock, IPPROTO_TCP, TCP_NODELAY, &one, sizeof(one));
  setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
  for (i = 1; i < 64; ++i) {            /* INIT until one says it is the last */
    int e = sp_call(5, 1, i, 0, 0, 0, 0);
    devices = i;
    if (e) break;
  }
  for (i = devices; i >= 1; --i) {      /* the first disk: slot 7's drive 1 */
    if (sp_call(0, 3, i, three, 2, 0, 0) == 0 && ansn >= 22) {
      say("unit %d: %02x \"%.*s\" type %02x\n", i, ans[0], ans[4] & 15, ans + 5, ans[21]);
      if ((ans[21] == 1 || ans[21] == 2 || ans[21] == 10) && (ans[0] & 0x10)) disk_unit = i;
    }
  }
  say("fujinet up, %d devices, the disk is unit %d\n", devices, disk_unit);
  return 1;
}

static void fin(int err, int count) {
  engine.acc = (engine.acc & 0xff00) | err;
  engine.xreg = count & 0xff;
  engine.yreg = (count >> 8) & 0xff;
  engine.psr = err ? engine.psr | 1 : engine.psr & ~1;
}

static void put(word32 a, const byte *p, int n) {
  while (n-- > 0) set_memory_c(a++, *p++, 0);
}

static void take(word32 a, byte *p, int n) {
  while (n-- > 0) *p++ = get_memory_c(a++, 0);
}

/* $C70D: SmartPort. 0: not ours (no FujiNet), GSplus's own disks. */
int rig_c70d(void) {
  word32 rts, list, ptr;
  int cmd, ext, params, unit, e = 0, n = 0;
  byte arg[8];
  static byte data[2048];
  if (sock < 0) return 0;
  engine.stack = ((engine.stack + 1) & 0xff) + 0x100;
  rts = get_memory_c(engine.stack, 0);
  engine.stack = ((engine.stack + 1) & 0xff) + 0x100;
  rts = (rts + 256 * get_memory_c(engine.stack, 0) + 1) & 0xffff;
  cmd = get_memory_c(rts, 0);
  ext = cmd & 0x40 ? 2 : 0;
  list = get_memory_c(rts + 1, 0) + 256 * get_memory_c(rts + 2, 0);
  if (ext) list += 65536 * get_memory_c(rts + 3, 0);
  params = get_memory_c(list, 0);
  unit = get_memory_c(list + 1, 0);
  ptr = get_memory_c(list + 2, 0) + 256 * get_memory_c(list + 3, 0);
  if (ext) ptr += 65536 * get_memory_c(list + 4, 0);
  take(list + 4 + ext, arg, 5);
  if (params < 4) arg[1] = (cmd & 15) == 0 || (cmd & 15) == 4 ? 0 : arg[1];
  engine.kpc = (rts + 3 + ext) & 0xffff;
  set_memory_c(0x7f8, 0xc7, 0);
  switch (cmd & 0x3f) {
  case 0:
    if (unit == 0 && arg[0] == 0) {
      static const byte st[8] = { 0, 0x40, 0x4d, 0x46, 0x0a, 0x10, 0, 0 };
      put(ptr, st, 8);
      set_memory_c(ptr, devices, 0);
      n = 8;
      break;
    }
    e = sp_call(0, params, unit, arg, 2, 0, 0);
    if (!e) { put(ptr, ans, ansn); n = ansn; }
    break;
  case 1:
    e = sp_call(1, params, unit, arg, 3, 0, 0);
    if (!e) { put(ptr, ans, 512); n = 512; }
    break;
  case 2:
    take(ptr, data, 512);
    e = sp_call(2, params, unit, arg, 3, data, 512);
    break;
  case 4:
    n = get_memory_c(ptr, 0) + 256 * get_memory_c(ptr + 1, 0) + 2;
    if (n > (int)sizeof(data)) n = sizeof(data);
    take(ptr, data, n);
    e = sp_call(4, params, unit, arg, 2, data, n);
    n = 0;
    break;
  case 8:
    e = sp_call(8, params, unit, arg, 5, 0, 0);
    if (!e) { put(ptr, ans, ansn); n = ansn; }
    break;
  case 9:
    n = arg[0] + 256 * arg[1];
    if (n > (int)sizeof(data)) n = sizeof(data);
    take(ptr, data, n);
    e = sp_call(9, params, unit, arg, 5, data, n);
    n = 0;
    break;
  case 3: case 5: case 6: case 7:
    e = sp_call(cmd & 0x3f, params, unit, 0, 0, 0, 0);
    break;
  default:
    e = 1;
  }
  fin(e, n);
  return 1;
}

static int block(int cmd, word32 buf, int blk) {
  byte arg[3] = { blk, blk >> 8, blk >> 16 }, data[512];
  int e;
  if (cmd == 2) {
    take(buf, data, 512);
    return sp_call(2, 3, disk_unit, arg, 3, data, 512);
  }
  e = sp_call(1, 3, disk_unit, arg, 3, 0, 0);
  if (!e) put(buf, ans, 512);
  return e;
}

/* $C70A: ProDOS's block driver (slot 7, drive 1). */
int rig_c70a(int rom) {
  word32 d = engine.direct;
  int cmd = get_memory_c(d + 0x42, 0), unit = get_memory_c(d + 0x43, 0), e = 0, n = 0;
  if (sock < 0) return 0;
  engine.kpc = rom >= 3 ? 0xc764 : 0xc765;
  if (unit != 0x70) { fin(0x28, 0); return 1; }
  if (cmd == 0) {
    static const byte zero[2] = { 0, 0 };
    e = sp_call(0, 3, disk_unit, zero, 2, 0, 0);
    if (!e && !(ans[0] & 0x10)) e = 0x27;
    if (!e) n = ans[1] + 256 * ans[2];
  } else if (cmd < 3) {
    e = block(cmd, get_memory_c(d + 0x44, 0) + 256 * get_memory_c(d + 0x45, 0),
              get_memory_c(d + 0x46, 0) + 256 * get_memory_c(d + 0x47, 0));
  } else
    e = 0x27;
  fin(e, n);
  return 1;
}

/* the boot block; -1: no FujiNet */
int rig_boot(void) { return sock < 0 ? -1 : block(1, 0x800, 0); }

/* ---- PNG, the screen ------------------------------------------------------ */

static void be32(byte *p, word32 v) { p[0] = v >> 24; p[1] = v >> 16; p[2] = v >> 8; p[3] = v; }

static void chunk(FILE *f, const char *type, const byte *data, word32 n) {
  byte h[8];
  word32 crc = crc32(0, (const byte *)type, 4);
  be32(h, n);
  memcpy(h + 4, type, 4);
  fwrite(h, 1, 8, f);
  if (n) fwrite(data, 1, n, f);
  if (n) crc = crc32(crc, data, n);
  be32(h, crc);
  fwrite(h, 1, 4, f);
}

static void snap(const char *name) {
  char file[600];
  byte ihdr[13] = { 0 };
  int w = g_video_act_width, hh = g_video_act_height, x, y;
  size_t n, i = 0;
  byte *raw, *z;
  uLongf zn;
  FILE *f;
  if (w > FB_W) w = FB_W;
  if (hh > FB_H) hh = FB_H;
  n = (size_t)hh * (w * 3 + 1);
  raw = malloc(n);
  for (y = 0; y < hh; ++y) {
    raw[i++] = 0;
    for (x = 0; x < w; ++x) {
      word32 p = fb[y * FB_W + x];
      raw[i++] = p >> 16;
      raw[i++] = p >> 8;
      raw[i++] = p;
    }
  }
  zn = compressBound(n);
  z = malloc(zn);
  compress2(z, &zn, raw, n, 6);
  snprintf(file, sizeof(file), "%s/%s.png", outdir, name);
  f = fopen(file, "wb");
  if (!f) { perror(file); exit(1); }
  fwrite("\x89PNG\r\n\x1a\n", 1, 8, f);
  be32(ihdr, w);
  be32(ihdr + 4, hh);
  ihdr[8] = 8;
  ihdr[9] = 2;
  chunk(f, "IHDR", ihdr, 13);
  chunk(f, "IDAT", z, zn);
  chunk(f, "IEND", 0, 0);
  fclose(f);
  free(raw);
  free(z);
  say("snap %s (frame %ld)\n", file, frames);
}

void x_push_kimage(Kimage *k, int dx, int dy, int sx, int sy, int w, int h) {
  int y;
  for (y = 0; y < h; ++y)
    if (dy + y < FB_H && dx + w <= FB_W)
      memcpy(fb + (dy + y) * FB_W + dx, (word32 *)k->data_ptr + (sy + y) * k->width_act + sx, w * 4);
}

/* ---- the script, a frame at a time ---------------------------------------- */

static sem_t go, done;
static FILE *wav, *script;
static long wavn;
static long prof_left;
static word32 *prof_n;

static gzFile watched;
static long watch_every;
static word32 watch_at[24], watch_len[24];
static int watch_n;

static void frame(void) {
  sem_post(&done);
  sem_wait(&go);
  ++frames;
  if (watched && frames % watch_every == 0) {
    int i;
    word32 k;
    for (i = 0; i < watch_n; ++i)
      for (k = 0; k < watch_len[i]; ++k) gzputc(watched, get_memory_c(watch_at[i] + k, 0));
  }
}

/* GSplus asks for input once a frame: the script's turn */
void check_input_events(void) {
  sem_post(&go);
  sem_wait(&done);
}

/* patched into run_prog: each entry of the engine (every 37 of the slow
 * clock's cycles while there is a prof) */
void rig_sample(void) {
  if (prof_n && prof_left) prof_n[engine.kpc & 0xffffff]++;
}
int rig_profiling(void) { return prof_left != 0; }

void rig_sound(int real, int pos, int n) {
  static const word32 zero = 0;
  if (!wav) return;
  wavn += n;
  while (n-- > 0) {
    fwrite(real ? &g_sound_shm_addr[pos] : &zero, 4, 1, wav);
    pos = (pos + 1) % SOUND_SHM_SAMP_SIZE;
  }
}

static void wav_head(FILE *f, word32 n) {
  word32 v;
  short s;
  rewind(f);
  fwrite("RIFF", 1, 4, f); v = 36 + n * 4; fwrite(&v, 4, 1, f);
  fwrite("WAVEfmt ", 1, 8, f); v = 16; fwrite(&v, 4, 1, f);
  s = 1; fwrite(&s, 2, 1, f); s = 2; fwrite(&s, 2, 1, f);
  v = 48000; fwrite(&v, 4, 1, f); v = 192000; fwrite(&v, 4, 1, f);
  s = 4; fwrite(&s, 2, 1, f); s = 16; fwrite(&s, 2, 1, f);
  fwrite("data", 1, 4, f); v = n * 4; fwrite(&v, 4, 1, f);
}

static long num(const char *s) {
  if (!s) return 0;
  if (s[0] && !s[1] && !(s[0] >= '0' && s[0] <= '9')) return (unsigned char)s[0];
  return strtol(s, 0, 0);
}

static void keyev(int up, long k) {
  int shift = 0, c = rig_a2code((int)k, &shift);
  if (c < 0) { say("no key %ld\n", k); return; }
  if (shift && !up) adb_physical_key_update(0x38, 0);
  adb_physical_key_update(c, up);
  if (shift && up) adb_physical_key_update(0x38, 1);
}

static void text(void) {
  int row, col, wide = (g_cur_a2_stat & ALL_STAT_VID80) != 0;
  for (row = 0; row < 24; ++row) {
    char line[90];
    int o = 0, a = 0x400 + (row & 7) * 0x80 + (row >> 3) * 0x28;
    for (col = 0; col < 40; ++col) {
      int b;
      for (b = wide ? 1 : 0; b >= 0; --b) {
        int c = get_byte_at_address(0xe00000 + b * 0x10000 + a + col) & 0x7f;
        if (c < 0x20) c += 0x40;
        line[o++] = c == 0x7f ? ' ' : c;
      }
    }
    while (o && line[o - 1] == ' ') --o;
    line[o] = 0;
    say("|%s\n", line);
  }
}

static void run_script(void) {
  char line[512], file[600];
  while (fgets(line, sizeof(line), script)) {
    char *w[40] = { 0 }, *p = strchr(line, '#');
    int n = 0;
    if (p) *p = 0;
    for (p = strtok(line, " \t\r\n"); p && n < 40; p = strtok(0, " \t\r\n")) w[n++] = p;
    if (!n) continue;
    if (!strcmp(w[0], "wait")) {
      long k = num(w[1]);
      while (k-- > 0) frame();
    } else if (!strcmp(w[0], "until") || !strcmp(w[0], "untilne")) {
      word32 a = num(w[1]);
      int v = num(w[2]) & 255, ne = w[0][5] == 'n';
      long k = w[3] ? num(w[3]) : 3600;
      while (k-- > 0 && (((int)get_memory_c(a, 0) == v) == ne)) frame();
      say("%s %06X %02X: %s (frame %ld)\n", w[0], a, v, k >= 0 ? "ok" : "TIMEOUT", frames);
    } else if (!strcmp(w[0], "peek")) {
      word32 a = num(w[1]);
      long k = w[2] ? num(w[2]) : 1;
      char out[500];
      int o = snprintf(out, sizeof(out), "peek %06X:", a);
      while (k-- > 0 && o < 480) o += snprintf(out + o, sizeof(out) - o, " %02X", get_memory_c(a++, 0));
      say("%s  (frame %ld)\n", out, frames);
    } else if (!strcmp(w[0], "dump") || !strcmp(w[0], "load")) {
      word32 a = num(w[2]), k = num(w[3]), i;
      int out = w[0][0] == 'd', c;
      FILE *f;
      snprintf(file, sizeof(file), "%s%s%s", w[1][0] == '/' ? "" : outdir, w[1][0] == '/' ? "" : "/", w[1]);
      f = fopen(file, out ? "wb" : "rb");
      if (!f) { say("cannot open %s\n", file); continue; }
      if (out)
        for (i = 0; i < k; ++i) fputc(get_memory_c(a + i, 0), f);
      else
        for (i = 0; (c = fgetc(f)) != EOF; ++i) set_memory_c(a + i, c, 0);
      fclose(f);
      say("%s %s %06X %u (frame %ld)\n", w[0], file, a, i, frames);
    } else if (!strcmp(w[0], "poke")) {
      set_memory_c(num(w[1]), num(w[2]), 0);
    } else if (!strcmp(w[0], "regs")) {
      say("pc %06X a %04X x %04X y %04X s %04X d %04X p %03X dbr %02X speed %02X video %06X (frame %ld)\n",
          engine.kpc, engine.acc, engine.xreg, engine.yreg, engine.stack, engine.direct, engine.psr,
          engine.dbank, g_c036_val_speed, g_cur_a2_stat, frames);
    } else if (!strcmp(w[0], "key")) {
      keyev(0, num(w[1]));
      frame();
      frame();
      keyev(1, num(w[1]));
      frame();
    } else if (!strcmp(w[0], "keydown")) {
      keyev(0, num(w[1]));
    } else if (!strcmp(w[0], "keyup")) {
      keyev(1, num(w[1]));
    } else if (!strcmp(w[0], "joy")) {
      g_paddle_val[0] = num(w[1]);
      g_paddle_val[1] = num(w[2]);
    } else if (!strcmp(w[0], "btn")) {
      int b = 1 << num(w[1]);
      g_paddle_buttons = num(w[2]) ? g_paddle_buttons | b : g_paddle_buttons & ~b;
    } else if (!strcmp(w[0], "snap")) {
      snap(w[1]);
    } else if (!strcmp(w[0], "film")) {
      long k = num(w[1]), j;
      for (j = 0; j < k; ++j) {
        frame();
        if (j % 4 == 0) {
          snprintf(file, sizeof(file), "%s-%03ld", w[2], j / 4);
          snap(file);
        }
      }
    } else if (!strcmp(w[0], "wav")) {
      long k = num(w[1]);
      snprintf(file, sizeof(file), "%s/%s", outdir, w[2]);
      wavn = 0;
      wav = fopen(file, "wb+");
      wav_head(wav, 0);
      while (k-- > 0) frame();
      wav_head(wav, wavn);
      fclose(wav);
      wav = 0;
      say("wav %s %ld samples (frame %ld)\n", file, wavn, frames);
    } else if (!strcmp(w[0], "prof")) {
      FILE *f;
      long i;
      prof_n = calloc(1 << 24, 4);
      prof_left = num(w[1]);
      while (prof_left > 0) { frame(); --prof_left; }
      snprintf(file, sizeof(file), "%s/%s", outdir, w[2]);
      f = fopen(file, "w");
      for (i = 0; i < 1 << 24; ++i)
        if (prof_n[i]) fprintf(f, "%06lX %u\n", i, prof_n[i]);
      fclose(f);
      free(prof_n);
      prof_n = 0;
      say("prof %s (frame %ld)\n", file, frames);
    } else if (!strcmp(w[0], "watch")) {
      int i;
      if (watched) gzclose(watched);
      watched = 0;
      watch_every = num(w[1]);
      if (watch_every > 0) {
        snprintf(file, sizeof(file), "%s/%s", outdir, w[2]);
        watched = gzopen(file, "wb1");
        for (i = 3, watch_n = 0; i + 1 < n && watch_n < 24; i += 2) {
          watch_at[watch_n] = num(w[i]);
          watch_len[watch_n++] = num(w[i + 1]);
        }
      }
    } else if (!strcmp(w[0], "text")) {
      text();
    } else if (!strcmp(w[0], "print")) {
      int i;
      for (i = 1; i < n; ++i) say("%s ", w[i]);
      say("(frame %ld)\n", frames);
    } else {
      say("gsrig: what is \"%s\"?\n", w[0]);
      break;
    }
  }
  if (watched) gzclose(watched);
  say("done (frame %ld)\n", frames);
  fflush(0);
  _exit(0);
}

static void *script_thread(void *arg) {
  sem_wait(&go);
  run_script();
  return arg;
}

int main(int argc, char **argv) {
  pthread_t th;
  const char *lib = getenv("GSRIG_FN"), *s;
  char file[600];
  if (getenv("GSRIG_OUT")) outdir = getenv("GSRIG_OUT");
  rig_fast = (s = getenv("GSRIG_FAST")) != 0 && *s;
  snprintf(file, sizeof(file), "%s/gsrig.out", outdir);
  res = fopen(file, "w");
  s = getenv("GSRIG_SCRIPT");
  if (!s || !(script = fopen(s, "r"))) { fprintf(stderr, "gsrig: no script\n"); return 1; }
  if (lib && *lib && !fn_begin(lib, getenv("GSRIG_ROOT"))) return 1;
  sem_init(&go, 0, 0);
  sem_init(&done, 0, 0);
  pthread_create(&th, 0, script_thread, 0);
  return gsplusmain(argc, argv);
}

/* ---- what a GSplus driver must have ---------------------------------------- */

void dev_video_init() {
  int i;
  g_screen_depth = 24;
  g_screen_mdepth = 32;
  g_audio_enable = 1;
  g_joystick_native_type1 = 0;
  g_joystick_type = JOYSTICK_TYPE_NATIVE_1;
  video_get_kimages();
  video_get_kimage(&g_mainwin_kimage, 0, g_screen_depth, g_screen_mdepth);
  for (i = 0; i < 256; i++) {
    video_update_color_raw(i, g_lores_colors[i & 0xf]);
    g_a2palette_8to1624[i] = g_palette_8to1624[i];
  }
}

void x_get_kimage(Kimage *k) { k->data_ptr = calloc(k->width_req * k->height, 8); }

void joystick_init() {
  g_paddle_val[2] = g_paddle_val[3] = 32767;
  g_paddle_buttons = 0xc;
}
void joystick_update(double dcycs) { paddle_update_trigger_dcycs(dcycs); }
void joystick_update_buttons() {}
void joystick_shut() {}

int clipboard_get_char() { return 0; }
void clipboard_paste(void) {}
void x_dialog_create_gsport_conf(const char *str) {}
int x_show_alert(int is_fatal, const char *str) { say("alert: %s\n", str); return 0; }
void get_ximage(Kimage *k) {}
void x_toggle_status_lines() {}
void x_redraw_status_lines() {}
void x_hide_pointer(int do_hide) {}
void x_auto_repeat_on(int must) {}
void x_auto_repeat_off(int must) {}
void x_release_kimage(Kimage *k) {}
int x_calc_ratio(float x, float y) { return 1; }
void x_set_mask_and_shift(word32 m, word32 *mp, int *l, int *r) {}
void x_update_color(int n, int r, int g, int b, word32 rgb) {}
void x_update_physical_colormap() {}
void show_xcolor_array() {}
void xdriver_end() {}
void x_push_done() {}
void x_full_screen(int do_full) {}
