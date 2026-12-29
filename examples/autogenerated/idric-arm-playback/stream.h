#ifndef IDRIC_AVC_STREAM_H
#define IDRIC_AVC_STREAM_H

#include <stdint.h>

enum {
    width = 320, height = 240, picture_bytes = width * height * 3 / 2,
    frames = 150, frame_rate = 15, max_payload = 128 * 1024
};

enum status {
    complete, no_asset, no_memory, bad_parameters, bad_slice, bad_decode,
    trailing_data, mismatch, bad_window, cancelled
};

struct stream {
    const uint8_t *position;
    const uint8_t *end;
    uint8_t payload[max_payload];
    uint8_t picture[2][picture_bytes];
    uint32_t checksum;
    unsigned decoded;
    unsigned intra_only;
    int error;
};

// The caller retains the encoded buffer throughout decoding.
enum status open_stream(struct stream *s, const uint8_t *data, unsigned size);
enum status next_picture(struct stream *s);
static inline const uint8_t *current_picture(const struct stream *s) {
    return s->picture[(s->decoded - 1) & 1];
}
#endif
