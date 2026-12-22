/*
 * fuji.c -- the appkeys on the Challenger 1P: fujinet-lib's
 * fuji_read_appkey and fuji_write_appkey (its fujiversal bus's packets:
 * OPEN_APPKEY, then READ_APPKEY or WRITE_APPKEY to the FujiNet device), made
 * through nstrans.c's ns_call, so the program needs none of the lib's code.
 * In the ROOM overlay: appkey.c calls them.
 */
#include <stdint.h>
#include <stdbool.h>
#include <string.h>
#include "fujinet-fuji.h"

#define DEV_FUJI    0x70
#define C_OPEN_KEY  0xDC
#define C_READ_KEY  0xDD
#define C_WRITE_KEY 0xDE
#define F_DATA      0x08
#define F_REPLY     0x10

uint8_t ns_call(uint8_t dev, uint8_t cmd, uint8_t fields, const uint8_t *data, uint8_t len,
                uint8_t *dest, uint8_t max);

uint16_t ak_creator_id;
uint8_t ak_app_id;
enum AppKeySize ak_appkey_size;

static uint8_t key_open(uint8_t key_id, uint8_t mode)
{
    static uint8_t key_id_buf[6];
    key_id_buf[0] = (uint8_t)ak_creator_id;
    key_id_buf[1] = ak_creator_id >> 8;
    key_id_buf[2] = ak_app_id;
    key_id_buf[3] = key_id;
    key_id_buf[4] = mode;
    key_id_buf[5] = 0;
    return ns_call(DEV_FUJI, C_OPEN_KEY, F_DATA, key_id_buf, 6, 0, 0);
}

/* the reply: a 16-bit length, then the key (64 bytes at most) */
bool fuji_read_appkey_common(uint8_t key_id, uint16_t *count, uint8_t *data)
{
    static uint8_t reply[2 + 64];
    uint16_t klen;
    if (!key_open(key_id, 0) || !ns_call(DEV_FUJI, C_READ_KEY, F_REPLY, 0, 0, reply, sizeof(reply)))
        return false;
    klen = reply[0] | (uint16_t)reply[1] << 8;
    if (klen > 64)
        return false;
    *count = klen;
    memcpy(data, reply + 2, klen);
    return true;
}

bool fuji_write_appkey(uint8_t key_id, uint16_t count, uint8_t *data)
{
    return key_open(key_id, 1) && ns_call(DEV_FUJI, C_WRITE_KEY, F_DATA, data, (uint8_t)count, 0, 0);
}
