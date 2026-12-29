// Unit checks only. The APK and full replay use decoder.o from Idriç.
#include "screen.h"

static struct stream probe;
static unsigned calls;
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
    return 0;
}
