#include "stream.h"

// arm-linux-androideabi, Thumb-2. The input includes the one-byte NAL header.
extern int decode_picture(const uint8_t *payload, unsigned size,
                          const uint8_t *previous, uint8_t *output);
extern int decode_intra(const uint8_t *payload, unsigned size,
                        const uint8_t *previous, uint8_t *output);

// Original encoder with one parameter pair, then IDR and 149 P pictures.
static const uint8_t parameters[] = {
    0, 0, 0, 1, 0x67, 0x42, 0xc0, 0x15, 0xda, 0x05, 0x07, 0xe8, 0x40,
    0, 0, 3, 0, 0x40, 0, 0, 7, 0xa1, 0, 0, 0, 1, 0x68, 0xce, 2, 0xbc, 0x80
};

static unsigned start_code(const uint8_t *p, const uint8_t *end) {
    if (end - p < 3 || p[0] || p[1]) return 0;
    if (p[2] == 1) return 3;
    return end - p >= 4 && !p[2] && p[3] == 1 ? 4 : 0;
}

static int next_header(const struct stream *s) {
    unsigned prefix = start_code(s->position, s->end);
    if (!prefix || s->position + prefix == s->end) return -1;
    return s->position[prefix];
}

// Return a complete NAL header and RBSP in payload. A byte stream 00 00
// 03 xx stands for 00 00 xx when xx is 00, 01, 02 or 03.
static unsigned read_unit(struct stream *s) {
    const uint8_t *p = s->position;
    unsigned prefix = start_code(p, s->end);
    if (!prefix) return 0;
    p += prefix;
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

static int exact_unit(struct stream *s, const uint8_t *bytes, unsigned count) {
    if (read_unit(s) != count) return 0;
    for (unsigned i = 0; i < count; ++i)
        if (s->payload[i] != bytes[i]) return 0;
    return 1;
}

// x264 can attach one unregistered user-data SEI carrying its encoder
// identity. Bound the payload length, including its 16-byte UUID, and
// require a terminal stop bit. No other supplemental messages are used.
static int encoder_info(struct stream *s) {
    unsigned size = read_unit(s);
    if (size < 20 || s->payload[1] != 5 || s->payload[size - 1] != 0x80) return 0;
    unsigned length = 0, i = 2;
    while (i < size - 1 && s->payload[i] == 255) {
        length += 255;
        ++i;
    }
    if (i == size - 1) return 0;
    length += s->payload[i++];
    return length >= 16 && length == size - 1 - i;
}

// Unescaped x264 headers for 320x240, progressive, 15 Hz, CAVLC, QP 26.
// Check them on every access unit before handing its slice to Idriç.
static int intra_headers(struct stream *s) {
    static const uint8_t delimiter[] = {0x09, 0x10};
    static const uint8_t sequence[] = {
        0x67, 0x42, 0xc0, 0x0c, 0xdc, 0x14, 0x1f, 0xa1, 0, 0, 0, 1,
        0, 0, 0, 0x1e, 0x0f, 0x14, 0x2b, 0x80
    };
    static const uint8_t picture[] = {0x68, 0xce, 0x3c, 0x80};
    return exact_unit(s, delimiter, sizeof delimiter) &&
           exact_unit(s, sequence, sizeof sequence) &&
           exact_unit(s, picture, sizeof picture) &&
           (next_header(s) != 0x06 || encoder_info(s));
}

enum status open_stream(struct stream *s, const uint8_t *data, unsigned size) {
    if (!data || size < sizeof parameters) return bad_parameters;
    s->position = data;
    s->end = data + size;
    s->checksum = 2166136261u;
    s->decoded = 0;
    s->error = 0;
    s->intra_only = next_header(s) == 0x09;
    if (s->intra_only) {
        if (!intra_headers(s)) return bad_parameters;
    } else {
        for (unsigned i = 0; i < sizeof parameters; ++i)
            if (data[i] != parameters[i]) return bad_parameters;
        s->position += sizeof parameters;
    }
    return complete;
}

enum status next_picture(struct stream *s) {
    const unsigned n = s->decoded;
    if (n >= frames) return trailing_data;
    if (s->intra_only && n && !intra_headers(s)) return bad_parameters;
    unsigned size = read_unit(s);
    int predicted = !s->intra_only && n;
    if (size < 2 || s->payload[0] != (predicted ? 0x41 : 0x65)) return bad_slice;
    // The restricted P header begins with three ue(0) fields. Keep the
    // four-bit frame_num synchronized with the sole reference picture.
    if (predicted && s->payload[1] >> 1 != (0x70u | (n & 15))) return bad_slice;
    if (n + 1 == frames && s->position != s->end) return trailing_data;
    uint8_t *dst = s->picture[n & 1];
    const uint8_t *src = predicted ? current_picture(s) : 0;
    if (s->intra_only) s->error = decode_intra(s->payload, size, 0, dst);
    else s->error = decode_picture(s->payload, size, src, dst);
    if (s->error) return bad_decode;
    uint32_t hash = s->checksum;
    for (unsigned i = 0; i < picture_bytes; i++)
        hash = (hash ^ dst[i]) * 16777619u;
    s->checksum = hash;
    ++s->decoded;
    return complete;
}
