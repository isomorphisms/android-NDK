#ifndef H264_PLAYBACK_H
#define H264_PLAYBACK_H

#include <stdbool.h>
#include <stdint.h>
#include <stdatomic.h>
#include <android/native_window.h>

struct video_clip {
    int fd;
    int64_t offset, length;
    int width, height;
    // The last timestamp is the exclusive end. PTS start at zero.
    const int32_t *timeline_us;
    unsigned frames;
};

struct playback_report {
    char codec[128];
    const char *status;
    unsigned queued, decoded, submitted, late_drops, callback_count;
    int64_t first_output_us, maximum_late_us, last_output_us;
    int64_t callback_span_us;
};

// A single unencrypted, display-order AVC track. The caller retains the
// window, descriptor and clock until the synchronous call returns.
bool play_h264(const struct video_clip *clip, ANativeWindow *window,
               const atomic_bool *cancelled, struct playback_report *report);

#endif
