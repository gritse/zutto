//
//  ZuttoDeflate.h
//  Zutto
//

#pragma once

#include <stddef.h>
#include <stdint.h>

/// Compresses bytes into a zlib stream (RFC 1950), fast rather than small, with the
/// system's zlib.
///
/// Returns how many bytes were written to `output`, or 0 when the stream does not fit
/// into `capacity` bytes or could not be made.
size_t zutto_deflate(const uint8_t *bytes, size_t count, uint8_t *output, size_t capacity);
