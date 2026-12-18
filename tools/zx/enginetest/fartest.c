/* fartest.c -- a function in a FAR page (card RAM at 1000h): M0's test. */
#include <stdint.h>

static const uint8_t magic[2] = { 0x5A, 0xFF };

uint8_t far_magic_far(void)
{
    return magic[0] ^ magic[1];
}
