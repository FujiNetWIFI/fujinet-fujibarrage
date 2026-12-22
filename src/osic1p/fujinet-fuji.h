/*
 * fujinet-fuji.h -- what of fujinet-lib's header appkey.c uses, for the
 * Challenger 1P, which has none of the lib: src/osic1p/fuji.c makes these
 * calls on nstrans.c's packets (the lib's fujiversal ones).
 */
#ifndef FUJINET_FUJI_H
#define FUJINET_FUJI_H

#include <stdint.h>
#include <stdbool.h>

enum AppKeySize { DEFAULT };            /* (64-byte keys) */
extern uint16_t ak_creator_id;
extern uint8_t ak_app_id;
extern enum AppKeySize ak_appkey_size;
#define fuji_set_appkey_details(creator, app, size) \
    (ak_creator_id = (creator), ak_app_id = (app), ak_appkey_size = (size))
bool fuji_read_appkey_common(uint8_t key_id, uint16_t *count, uint8_t *data);
#define fuji_read_appkey(key, count, data) fuji_read_appkey_common(key, count, data)
bool fuji_write_appkey(uint8_t key_id, uint16_t count, uint8_t *data);

#endif
