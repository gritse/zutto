//
//  ZuttoDeflate.c
//  Zutto
//

#include "ZuttoDeflate.h"

#include <zlib.h>

size_t zutto_deflate(const uint8_t *bytes, size_t count, uint8_t *output, size_t capacity) {
    uLongf written = capacity;

    if (compress2(output, &written, bytes, count, Z_BEST_SPEED) != Z_OK) {
        return 0;
    }

    return written;
}
