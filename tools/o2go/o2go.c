/* o2go -- tools/o2sim's scenarios on FujiNet Go Odyssey 2 Desktop's core
 * instead of MAME (tools/o2sim/o2sim.py runs it with O2SIM_GO=1).
 *
 *   o2go IMAGE OUTDIR FUJINET SECONDS [pal] [fast] [roms DIR] < STEPS
 *
 * STEPS: one a line, its numbers in decimal, as o2sim.py hands them on: wait
 * hold key snap shot record log until xram iram xpoke. The machine is stepped
 * a frame at a time against the clock (fast: as it comes). roms: bios.rom and
 * font.bin, the console's own; without them the core's stand-ins run. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <zlib.h>

#include "o2_internal.h"

static o2_machine_t mach;
static const char *outdir, *bgname;
static int frames, maxframes, bgevery, fast;
static double fps = 59.92;

static uint8_t *slurp(const char *path, uint32_t *size)
{
    FILE *file = fopen(path, "rb");
    uint8_t *buf = calloc(1, 1 << 20);
    if (!file)
        return NULL;
    *size = (uint32_t)fread(buf, 1, 1 << 20, file);
    fclose(file);
    return buf;
}

static void be32(uint8_t *at, uint32_t val)
{
    at[0] = (uint8_t)(val >> 24), at[1] = (uint8_t)(val >> 16), at[2] = (uint8_t)(val >> 8), at[3] = (uint8_t)val;
}

static void chunk(FILE *file, const char *type, const uint8_t *data, uint32_t len)
{
    uint8_t word[4];
    uint32_t crc = crc32(crc32(0, (const uint8_t *)type, 4), data, len);
    be32(word, len);
    fwrite(word, 1, 4, file);
    fwrite(type, 1, 4, file);
    fwrite(data, 1, len, file);
    be32(word, crc);
    fwrite(word, 1, 4, file);
}

static void png(const char *name)
{
    static uint8_t raw[O2_FB_HEIGHT * (1 + 3 * O2_FB_WIDTH)], packed[sizeof raw + 4096];
    char path[1024];
    uint8_t head[13] = { 0 }, *put = raw;
    uLongf len = sizeof packed;
    FILE *file;

    for (int row = 0; row < O2_FB_HEIGHT; row++) {
        *put++ = 0;
        for (int col = 0; col < O2_FB_WIDTH; col++) {
            uint32_t dot = mach.fb[row * O2_FB_WIDTH + col];
            *put++ = (uint8_t)(dot >> 16), *put++ = (uint8_t)(dot >> 8), *put++ = (uint8_t)dot;
        }
    }
    compress2(packed, &len, raw, sizeof raw, 1);
    snprintf(path, sizeof path, "%s/%s.png", outdir, name);
    if (!(file = fopen(path, "wb")))
        return;
    fwrite("\x89PNG\r\n\x1a\n", 1, 8, file);
    be32(head, O2_FB_WIDTH), be32(head + 4, O2_FB_HEIGHT);
    head[8] = 8, head[9] = 2;
    chunk(file, "IHDR", head, 13);
    chunk(file, "IDAT", packed, (uint32_t)len);
    chunk(file, "IEND", head, 0);
    fclose(file);
}

static void memshot(const char *name)
{
    png(name);
    printf("RAM %s %d ", name, frames);
    for (int at = 0; at < 128; at++)
        printf("%02x", mach.ram[at]);
    printf(" ");
    for (int at = 0x400; at < 0x800; at++)
        printf("%02x", o2_machine_peek(&mach, 0, (uint16_t)at));
    printf(" ");
    for (int at = 0; at < 64; at++)
        printf("%02x", mach.cpu.ram[at]);
    printf("\n");
}

static void frame(void)
{
    static struct timespec next;
    char name[256];

    if (frames >= maxframes) {
        printf("O2SIM: out of frames\n");
        exit(0);
    }
    o2_machine_run_frame(&mach);
    frames++;
    if (bgevery > 0 && frames % bgevery < 4) {
        snprintf(name, sizeof name, "%s_%05d", bgname, frames);
        memshot(name);
    }
    if (fast)
        return;
    if (!next.tv_sec)
        clock_gettime(CLOCK_MONOTONIC, &next);
    next.tv_nsec += (long)(1e9 / fps);
    if (next.tv_nsec >= 1000000000)
        next.tv_nsec -= 1000000000, next.tv_sec++;
    clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, &next, NULL);
}

static void run(int count)
{
    while (count-- > 0)
        frame();
}

int main(int argc, char **argv)
{
    static char line[512], word[8][256];
    uint32_t image_n = 0, bios_n = 0, font_n = 0;
    uint8_t *image, *bios = NULL, *font = NULL;
    o2_fujinet_t *net = o2_fujinet_create();
    o2_machine_opts_t opts = { 0 };
    char why[160];

    if (argc < 5) {
        fprintf(stderr, "usage: o2go IMAGE OUTDIR FUJINET SECONDS [pal] [fast] [roms DIR] < STEPS\n");
        return 2;
    }
    outdir = argv[2];
    opts.machine = O2_MACHINE_ODYSSEY2;
    for (int num = 5; num < argc; num++) {
        if (!strcmp(argv[num], "pal"))
            opts.machine = O2_MACHINE_VIDEOPAC, fps = 50.0;
        else if (!strcmp(argv[num], "fast"))
            fast = 1;
        else if (!strcmp(argv[num], "roms") && num + 1 < argc) {
            snprintf(line, sizeof line, "%s/bios.rom", argv[++num]);
            bios = slurp(line, &bios_n);
            snprintf(line, sizeof line, "%s/font.bin", argv[num]);
            font = slurp(line, &font_n);
        }
    }
    maxframes = (int)(atoi(argv[4]) * fps);
    opts.bios = bios && bios_n == O2_BIOS_SIZE ? bios : NULL;
    opts.font = font && font_n == 512 ? font : NULL;
    if (!(image = slurp(argv[1], &image_n)) ||
        o2_fujinet_power_on(net, image, image_n, argv[3], true, why, sizeof why) != 0) {
        fprintf(stderr, "o2go: %s: %s\n", argv[1], image ? why : "no such file");
        return 2;
    }
    opts.cart = o2_fujinet_cart(net);
    opts.fujinet = net;
    o2_machine_init(&mach, &opts);
    setvbuf(stdout, NULL, _IOLBF, 0);

    while (fgets(line, sizeof line, stdin)) {
        int have = 0, num[8] = { 0 };
        for (char *part = strtok(line, " \n"); part && have < 8; part = strtok(NULL, " \n")) {
            snprintf(word[have], sizeof word[have], "%s", part);
            num[have] = atoi(part);
            have++;
        }
        if (!have)
            continue;
        if (!strcmp(word[0], "wait"))
            run(num[1]);
        else if (!strcmp(word[0], "hold")) {
            mach.joy_live[0] = (uint8_t)num[1];
            run(num[2]);
            mach.joy_live[0] = 0;
            run(4);
        } else if (!strcmp(word[0], "key")) {   /* (row 9: the console's RESET) */
            if (num[1] == 9)
                mach.reset_live = true;
            else
                for (int col = 0; col < 8; col++)
                    if (num[2] >> col & 1)
                        mach.keys_live |= 1ull << (num[1] * 8 + col);
            run(num[3]);
            mach.keys_live = 0;
            mach.reset_live = false;
            run(4);
        } else if (!strcmp(word[0], "snap"))
            png(word[1]);
        else if (!strcmp(word[0], "shot"))
            memshot(word[1]);
        else if (!strcmp(word[0], "record")) {
            bgname = strdup(word[1]);
            bgevery = num[2];
        } else if (!strcmp(word[0], "log")) {
            mach.joy_live[0] = (uint8_t)num[4];
            for (int count = 0; count < num[2]; count++) {
                char name[300];
                frame();
                snprintf(name, sizeof name, "%s_%03d", word[1], count);
                if (count % num[3] == 0)
                    memshot(name);
            }
            mach.joy_live[0] = 0;
        } else if (!strcmp(word[0], "until")) {
            int left = num[3];
            while (mach.ram[num[1] & 127] != num[2] && left-- > 0)
                frame();
            printf("UNTIL %03X = %02X after %d frames\n", num[1], mach.ram[num[1] & 127], frames);
        } else if (!strcmp(word[0], "xram") || !strcmp(word[0], "iram")) {
            const uint8_t *from = word[0][0] == 'x' ? mach.ram : mach.cpu.ram;
            printf("PEEK %s %03X:", word[0], num[1]);
            for (int at = 0; at < num[2]; at++)
                printf(" %02X", from[(num[1] + at) & (word[0][0] == 'x' ? 127 : 63)]);
            printf("\n");
        } else if (!strcmp(word[0], "xpoke"))
            mach.ram[num[1] & 127] = (uint8_t)num[2];
        else
            printf("O2SIM: no step %s here\n", word[0]);
    }
    o2_fujinet_destroy(net);
    return 0;
}
