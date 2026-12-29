// Freestanding integration test. Link the Android decoder and stream
// objects directly. No libc, Android services or reference decoder here.
#include "screen.h"

extern int write_all(unsigned fd, const void *data, unsigned size);
static struct stream video;
static uint32_t rgba[width * height];

int replay(const uint8_t *start, unsigned size, unsigned expect_intra_only) {
    if (open_stream(&video, start, size) != complete) return 1;
    if (video.intra_only != expect_intra_only) return 13;
    for (unsigned i = 0; i < frames; ++i) {
        enum status state = next_picture(&video);
        if (state != complete) return state;
        if (!write_all(1, current_picture(&video), picture_bytes)) return 10;
        if (!write_all(3, &video.checksum, sizeof video.checksum)) return 11;
        render(rgba, width, current_picture(&video));
        if (!write_all(4, rgba, sizeof rgba)) return 12;
    }
    return 0;
}
