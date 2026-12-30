#ifndef IDRIC_AVC_SCREEN_H
#define IDRIC_AVC_SCREEN_H

#include "stream.h"

struct timing {
    unsigned posted, late, late_after_first;
    int64_t first_us, total_us, max_decode_us, max_late_us;
};

// Pixels are little-endian RGBA. All pitches are in pixels.
void render(uint32_t *image, int pitch, const uint8_t *picture);
void report(uint32_t *image, int pitch, const struct timing *times,
            const struct stream *s, enum status state);
#endif
