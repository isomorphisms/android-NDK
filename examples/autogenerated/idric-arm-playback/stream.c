#include "stream.h"

// The decoder takes three native pointers and one 32-bit count on both ABIs.
// The input includes the one-byte NAL header.
extern int decode_picture(const uint8_t *payload, unsigned size,
                          const uint8_t *previous, uint8_t *output);

// This example has exactly one configuration. Accept only its parameter
// sets, including the Annex B start codes, rather than guessing the profile.
static const uint8_t parameters[] = {
    0, 0, 0, 1, 0x67, 0x42, 0xc0, 0x15, 0xda, 0x05, 0x07, 0xe8, 0x40,
    0, 0, 3, 0, 0x40, 0, 0, 7, 0xa1, 0, 0, 0, 1, 0x68, 0xce, 2, 0xbc, 0x80
};

enum status open_stream(struct stream *s, const uint8_t *data, unsigned size) {
    if (!data || size < sizeof parameters) return bad_parameters;
    for (unsigned i = 0; i < sizeof parameters; ++i)
        if (data[i] != parameters[i]) return bad_parameters;
    s->position = data + sizeof parameters;
    s->end = data + size;
    s->checksum = 2166136261u;
    s->decoded = 0;
    s->error = 0;
    return complete;
}

static int start_code(const uint8_t *p, const uint8_t *end) {
    return end - p >= 4 && !p[0] && !p[1] && !p[2] && p[3] == 1;
}

// Stream syntax is limited to one NAL unit per picture. A byte stream
// 00 00 03 xx stands for 00 00 xx when xx is 00, 01, 02 or 03.
static unsigned read_slice(struct stream *s) {
    const uint8_t *p = s->position;
    if (!start_code(p, s->end)) return 0;
    p += 4;
    if (p == s->end || *p != (s->decoded ? 0x41 : 0x65)) return 0;
    unsigned size = 0, zeros = 0;
    while (p < s->end && !start_code(p, s->end)) {
        uint8_t byte = *p++;
        if (zeros == 2) {
            if (byte < 3) return 0;
            if (byte == 3) {
                if (p == s->end || *p > 3 || start_code(p, s->end)) return 0;
                zeros = 0;
                continue;
            }
        }
        if (size == max_payload) return 0;
        s->payload[size++] = byte;
        zeros = byte ? 0 : zeros + 1;
    }
    s->position = p;
    return size;
}

enum status next_picture(struct stream *s) {
    const unsigned n = s->decoded;
    if (n >= frames) return trailing_data;
    unsigned size = read_slice(s);
    if (size < 2) return bad_slice;
    // The restricted P header begins with three ue(0) fields. Keep the
    // four-bit frame_num synchronized with the sole reference picture.
    if (n && s->payload[1] >> 1 != (0x70u | (n & 15))) return bad_slice;
    if (n + 1 == frames && s->position != s->end) return trailing_data;
    uint8_t *dst = s->picture[n & 1];
    const uint8_t *src = n ? current_picture(s) : 0;
    s->error = decode_picture(s->payload, size, src, dst);
    if (s->error) return bad_decode;
    uint32_t hash = s->checksum;
    for (unsigned i = 0; i < picture_bytes; i++)
        hash = (hash ^ dst[i]) * 16777619u;
    s->checksum = hash;
    ++s->decoded;
    return complete;
}
