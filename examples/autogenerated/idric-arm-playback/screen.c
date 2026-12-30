#include "screen.h"

static uint32_t clip(int value) {
    return value < 0 ? 0 : value > 255 ? 255 : (uint32_t)value;
}

// Limited-range YUV420p (BT.601) to little-endian RGBA. The output remains
// at camera resolution. Android scales the surface to fit the window.
void render(uint32_t *image, int pitch, const uint8_t *picture) {
    const uint8_t *u = picture + width * height;
    const uint8_t *v = u + width * height / 4;
    for (int row = 0; row < height; row++) {
        uint32_t *dst = image + row * pitch;
        for (int col = 0; col < width; col += 2) {
            int n = row / 2 * (width / 2) + col / 2;
            int cb = u[n] - 128, cr = v[n] - 128;
            int r = 409 * cr, g = -100 * cb - 208 * cr, b = 516 * cb;
            for (int i = 0; i < 2; i++) {
                int y = 298 * (*picture++ - 16) + 128;
                *dst++ = 0xff000000u | clip((y + r) >> 8)
                        | (clip((y + g) >> 8) << 8) | (clip((y + b) >> 8) << 16);
            }
        }
    }
}

// The same 5x7 glyphs as the Media NDK comparison app.
static const char alphabet[] = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ.-_/";
static const unsigned char columns[][5] = {
    {62,81,73,69,62}, {0,66,127,64,0}, {98,81,73,73,70}, {34,65,73,73,54},
    {24,20,18,127,16}, {39,69,69,69,57}, {62,73,73,73,50}, {1,113,9,5,3},
    {54,73,73,73,54}, {38,73,73,73,62}, {126,9,9,9,126}, {127,73,73,73,54},
    {62,65,65,65,34}, {127,65,65,34,28}, {127,73,73,73,65}, {127,9,9,9,1},
    {62,65,73,73,122}, {127,8,8,8,127}, {0,65,127,65,0}, {32,64,65,63,1},
    {127,8,20,34,65}, {127,64,64,64,64}, {127,2,12,2,127}, {127,4,8,16,127},
    {62,65,65,65,62}, {127,9,9,9,6}, {62,65,81,33,94}, {127,9,25,41,70},
    {38,73,73,73,50}, {1,1,127,1,1}, {63,64,64,64,63}, {31,32,64,32,31},
    {127,32,24,32,127}, {99,20,8,20,99}, {7,8,112,8,7}, {97,81,73,69,67},
    {0,96,96,0,0}, {8,8,8,8,8}, {64,64,64,64,64}, {32,16,8,4,2}
};

static void label(uint32_t *image, int pitch, int x, int y, unsigned size,
                  uint32_t color, const char *text) {
    while (*text && x + (int)size * 5 <= width) {
        unsigned n = 0;
        while (alphabet[n] && alphabet[n] != *text) ++n;
        if (alphabet[n]) {
            for (unsigned i = 0; i < 5 * size; ++i)
                for (unsigned j = 0; j < 7 * size; ++j)
                    if (columns[n][size == 1 ? i : i / 2] & (1 << (size == 1 ? j : j / 2)))
                        image[(y + j) * pitch + x + i] = color;
        }
        ++text;
        x += size * 6;
    }
}

static void field(uint32_t *image, int pitch, int y, const char *name, uint32_t value,
                  int hex) {
    const uint32_t white = 0xffedf7f6u;
    char digits[11];
    digits[10] = 0;
    unsigned start = 10;
    do {
        digits[--start] = "0123456789ABCDEF"[hex ? value & 15 : value % 10];
        value = hex ? value >> 4 : value / 10;
    } while (value || (hex && start > 2));
    label(image, pitch, 22, y, 1, white, name);
    label(image, pitch, 168, y, 1, white, digits + start);
}

void report(uint32_t *image, int pitch, const struct timing *t,
            const struct stream *s, enum status state) {
    static const char *const labels[] = {
        "COMPLETE", "ASSET ERROR", "OUT OF MEMORY", "PARAMETER ERROR",
        "SLICE ERROR", "DECODE ERROR", "TRAILING DATA", "CHECKSUM ERROR",
        "WINDOW ERROR", "CANCELLED"
    };
    const uint32_t lime = 0xff5bf6dfu, red = 0xff7878ffu;
#if defined(__aarch64__)
    label(image, pitch, 22, 18, 2, lime, "IDRIC ARM64 / H.264 V2");
#elif defined(__arm__) && __ARM_ARCH == 7
    label(image, pitch, 22, 18, 2, lime, "IDRIC ARMV7 / H.264 V2");
#else
#error unsupported playback architecture
#endif
    label(image, pitch, 22, 43, 1, 0xffedf7f6u, "320 X 240    15 FPS    YUV420P");
    label(image, pitch, 22, 63, 2, state == complete ? lime : red, labels[state]);
    field(image, pitch, 89,  "DECODED", s->decoded, 0);
    field(image, pitch, 103, "POSTED", t->posted, 0);
    field(image, pitch, 117, "LATE POSTS", t->late, 0);
    field(image, pitch, 131, "LATE AFTER FIRST", t->late_after_first, 0);
    field(image, pitch, 145, "FIRST POST US", t->first_us, 0);
    field(image, pitch, 159, "MAX DECODE US", t->max_decode_us, 0);
    field(image, pitch, 173, "MAX POST LAG US", t->max_late_us, 0);
    field(image, pitch, 187, "ELAPSED MS", (uint32_t)t->total_us / 1000, 0);
    if (s->error) field(image, pitch, 201, "DECODER STATUS", (unsigned)s->error, 1);
    else field(image, pitch, 201, "YUV FNV1A", s->checksum, 1);
    label(image, pitch, 22, 220, 2, lime, "TAP TO REPLAY");
}
