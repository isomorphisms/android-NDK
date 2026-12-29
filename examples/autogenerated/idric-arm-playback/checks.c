// Unit checks only. The APK and full replay use both Idriç implementations.
#include "screen.h"

static struct stream probe;
static unsigned calls;
static unsigned intra_calls;
static const uint8_t data[] = {
    0, 0, 0, 1, 0x67, 0x42, 0xc0, 0x15, 0xda, 0x05, 0x07, 0xe8, 0x40,
    0, 0, 3, 0, 0x40, 0, 0, 7, 0xa1, 0, 0, 0, 1, 0x68, 0xce, 2, 0xbc, 0x80,
    0, 0, 0, 1, 0x65, 0, 0, 3, 1, 0x80,
    0, 0, 0, 1, 0x41, 0xe2, 0, 0, 3, 3, 0x80
};

int decode_picture(const uint8_t *p, unsigned size, const uint8_t *prev, uint8_t *dst) {
    if (size != (calls ? 6u : 5u) || p[0] != (calls ? 0x41 : 0x65)) return 1;
    if (calls) ++p;
    if (p[1] || p[2] || p[3] != (calls ? 3 : 1) || p[4] != 0x80) return 1;
    if (calls ? !prev || prev == dst || *prev != 16 : prev != 0) return 2;
    ++calls;
    dst[0] = 16;
    dst[1] = 235;
    dst[width * height] = dst[width * height * 5 / 4] = 128;
    dst[2] = 81;
    dst[width * height + 1] = 90;
    dst[width * height * 5 / 4 + 1] = 240;
    return 0;
}

int decode_intra(const uint8_t *p, unsigned size, const uint8_t *prev, uint8_t *dst) {
    if (prev || dst != probe.picture[intra_calls & 1] || size != 5 ||
        p[0] != 0x65 || p[1] || p[2] || p[3] != 2 || p[4] != 0x80) return 1;
    ++intra_calls;
    dst[0] = (uint8_t)intra_calls;
    return 0;
}

static int check_intra(void) {
    static const uint8_t headers[] = {
        0, 0, 0, 1, 9, 0x10, 0, 0, 0, 1, 0x67, 0x42, 0xc0, 0x0c, 0xdc, 0x14,
        0x1f, 0xa1, 0, 0, 3, 0, 1, 0, 0, 3, 0, 0x1e, 0x0f, 0x14, 0x2b, 0x80,
        0, 0, 0, 1, 0x68, 0xce, 0x3c, 0x80
    };
    static const uint8_t info[] = {
        0, 0, 1, 6, 5, 16, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 0x80
    };
    static const uint8_t slice[] = {0, 0, 1, 0x65, 0, 0, 3, 2, 0x80};
    static uint8_t pair[2 * (sizeof headers + sizeof slice) + sizeof info];
    unsigned n = 0;
    for (unsigned i = 0; i < 2; ++i) {
        for (unsigned j = 0; j < sizeof headers; ++j) pair[n++] = headers[j];
        if (!i)
            for (unsigned j = 0; j < sizeof info; ++j) pair[n++] = info[j];
        for (unsigned j = 0; j < sizeof slice; ++j) pair[n++] = slice[j];
    }
    unsigned first_slice = sizeof headers + sizeof info;
    unsigned second_header = first_slice + sizeof slice;
    if (open_stream(&probe, pair, n) != complete || !probe.intra_only ||
        next_picture(&probe) != complete || current_picture(&probe)[0] != 1 ||
        next_picture(&probe) != complete || current_picture(&probe)[0] != 2 ||
        probe.position != probe.end || intra_calls != 2) return 11;
    pair[sizeof headers + 5] = 17; // Length exceeds available SEI data.
    if (open_stream(&probe, pair, n) != bad_parameters) return 12;
    pair[sizeof headers + 5] = 16;
    pair[first_slice + 3] = 0x41; // Never switch to inter prediction.
    if (open_stream(&probe, pair, n) != complete || next_picture(&probe) != bad_slice)
        return 13;
    pair[first_slice + 3] = 0x65;
    if (open_stream(&probe, pair, second_header - 2) != complete ||
        next_picture(&probe) != bad_slice) return 14; // Truncated escape.
    pair[first_slice + 7] = 4;
    if (open_stream(&probe, pair, n) != complete ||
        next_picture(&probe) != bad_slice || intra_calls != 2) return 15;
    pair[first_slice + 7] = 2;
    pair[second_header + sizeof headers - 2] ^= 1;
    if (open_stream(&probe, pair, n) != complete || next_picture(&probe) != complete ||
        next_picture(&probe) != bad_parameters || intra_calls != 3) return 16;
    pair[second_header + sizeof headers - 2] ^= 1;
    if (open_stream(&probe, pair, n) != complete) return 17;
    probe.decoded = frames - 1;
    probe.position = pair;
    if (next_picture(&probe) != trailing_data || intra_calls != 3 || calls != 2) return 18;
    return 0;
}

enum { pitch = width + 13 };
static uint32_t window[height * pitch];
static const struct timing times = {.posted = 150, .total_us = 10000000};

int checks(void) {
    if (open_stream(&probe, data + 1, sizeof data - 1) != bad_parameters) return 1;
    if (open_stream(&probe, data, sizeof data - 13) != complete ||
        next_picture(&probe) != bad_slice || calls) return 2; // terminal 00 00 03
    if (open_stream(&probe, data, sizeof data) != complete) return 3;
    if (next_picture(&probe) != complete) return 4;
    const uint8_t *second = probe.position;
    probe.decoded = 2; // The forthcoming picture has frame_num 1.
    if (next_picture(&probe) != bad_slice || calls != 1) return 7;
    probe.position = second;
    probe.decoded = 1;
    if (next_picture(&probe) != complete ||
        next_picture(&probe) != bad_slice || calls != 2) return 4;
    for (int y = 0; y < height; y++) window[y * pitch + width] = 0x1234;
    render(window, pitch, current_picture(&probe));
    if (window[0] != 0xff000000 || window[1] != 0xffffffff ||
        window[2] != 0xff0000ff) return 5;
    report(window, pitch, &times, &probe, complete);
    for (int y = 0; y < height; y++)
        if (window[y * pitch + width] != 0x1234) return 6;
    return check_intra();
}
