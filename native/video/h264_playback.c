#include "h264_playback.h"
#include <media/NdkMediaCodec.h>
#include <media/NdkMediaExtractor.h>
#include <string.h>
#include <time.h>
#include <limits.h>

static int64_t now_us(void) {
    struct timespec time;
    clock_gettime(CLOCK_MONOTONIC, &time);
    return (int64_t) time.tv_sec * 1000000 + time.tv_nsec / 1000;
}

static bool wait_until(int64_t deadline, const atomic_bool *cancelled) {
    while (!atomic_load(cancelled)) {
        int64_t left = deadline - now_us();
        if (left <= 0) return true;
        struct timespec delay = {0, (long)(left < 5000 ? left : 5000) * 1000};
        nanosleep(&delay, NULL);
    }
    return false;
}

struct observations {
    unsigned count;
    int64_t first_ns, last_ns;
};

// The codec serializes callbacks on its internal thread. Read the observations
// only after unregistering the callback and deleting the codec.
static void rendered(AMediaCodec *codec, void *context, int64_t pts, int64_t time_ns) {
    (void)codec;
    if (pts < 0 || pts == INT64_MAX || time_ns <= 0) return;
    struct observations *times = context;
    if (times->count++ == 0) times->first_ns = time_ns;
    times->last_ns = time_ns;
}

static bool matches(const struct video_clip *clip, unsigned index, int64_t pts) {
    if (index >= clip->frames || pts < 0) return false;
    int64_t wanted = clip->timeline_us[index];
    // Extractors may truncate rather than round fractional microseconds.
    return pts >= wanted - 1 && pts <= wanted + 1;
}

static bool feed(const struct video_clip *clip, AMediaExtractor *reader,
                 AMediaCodec *codec, size_t index, struct playback_report *report,
                 bool *input_end) {
    ssize_t bytes = AMediaExtractor_getSampleSize(reader);
    if (bytes == -1 && report->queued == clip->frames) {
        *input_end = true;
        return AMediaCodec_queueInputBuffer(codec, index, 0, 0, 0,
                       AMEDIACODEC_BUFFER_FLAG_END_OF_STREAM) == AMEDIA_OK;
    }
    int64_t pts = AMediaExtractor_getSampleTime(reader);
    if (bytes <= 0 || !matches(clip, report->queued, pts)) return false;
    size_t capacity = 0;
    uint8_t *buffer = AMediaCodec_getInputBuffer(codec, index, &capacity);
    if (!buffer || (size_t)bytes > capacity ||
        AMediaExtractor_readSampleData(reader, buffer, capacity) != bytes ||
        AMediaCodec_queueInputBuffer(codec, index, 0, bytes, pts, 0) != AMEDIA_OK)
        return false;
    report->queued++;
    return AMediaExtractor_advance(reader) == (report->queued < clip->frames);
}

static const char *stream(const struct video_clip *clip, AMediaExtractor *reader,
                          AMediaCodec *codec, const atomic_bool *cancelled,
                          struct playback_report *report, int64_t started) {
    bool input_end = false;
    int64_t origin = 0, last_progress = now_us();
    while (!atomic_load(cancelled)) {
        if (now_us() - last_progress > 3000000) return "stalled";
        if (!input_end) {
            ssize_t index = AMediaCodec_dequeueInputBuffer(codec, 0);
            if (index >= 0) {
                if (!feed(clip, reader, codec, index, report, &input_end)) return "input";
                last_progress = now_us();
            } else if (index != AMEDIACODEC_INFO_TRY_AGAIN_LATER) return "input-buffer";
        }
        AMediaCodecBufferInfo info = {0};
        ssize_t index = AMediaCodec_dequeueOutputBuffer(codec, &info, 2000);
        if (index == AMEDIACODEC_INFO_OUTPUT_FORMAT_CHANGED ||
            index == AMEDIACODEC_INFO_OUTPUT_BUFFERS_CHANGED ||
            index == AMEDIACODEC_INFO_TRY_AGAIN_LATER) continue;
        if (index < 0) return "output-buffer";

        bool output_end = (info.flags & AMEDIACODEC_BUFFER_FLAG_END_OF_STREAM) != 0;
        bool picture = info.size > 0 && !(info.flags & AMEDIACODEC_BUFFER_FLAG_CODEC_CONFIG);
        if (picture) {
            unsigned n = report->decoded;
            if (!matches(clip, n, info.presentationTimeUs)) return "output-clock";
            if (n == 0) {
                report->first_output_us = now_us() - started;
                origin = now_us() + 20000;
            }
            int64_t target = origin + clip->timeline_us[n];
            // Leave only a small amount of future work queued to the surface.
            if (!wait_until(target - 12000, cancelled)) return "cancelled";
            int64_t now = now_us(), late = now - target;
            report->last_output_us = now - started;
            if (late > report->maximum_late_us) report->maximum_late_us = late;
            if (now >= origin + clip->timeline_us[n+1]) {
                if (AMediaCodec_releaseOutputBuffer(codec, index, false) != AMEDIA_OK)
                    return "drop";
                report->late_drops++;
            } else {
                if (AMediaCodec_releaseOutputBufferAtTime(codec, index, target * 1000) != AMEDIA_OK)
                    return "surface";
                report->submitted++;
            }
            report->decoded++;
            last_progress = now_us();
        } else if (AMediaCodec_releaseOutputBuffer(codec, index, false) != AMEDIA_OK)
            return "release";
        if (output_end) {
            if (!input_end || report->decoded != clip->frames) return "incomplete";
            // Keep the last frame alive and allow delayed render notifications.
            return wait_until(origin + clip->timeline_us[clip->frames] + 250000, cancelled)
                   ? "complete" : "cancelled";
        }
    }
    return "cancelled";
}

bool play_h264(const struct video_clip *clip, ANativeWindow *window,
               const atomic_bool *cancelled, struct playback_report *report) {
    if (!report) return false;
    *report = (struct playback_report){.status="invalid-input"};
    if (!clip || !window || !cancelled || !clip->frames || !clip->timeline_us ||
        clip->timeline_us[0] != 0 || clip->fd < 0 || clip->offset < 0 || clip->length <= 0)
        return false;
    for (unsigned i = 0; i < clip->frames; i++)
        if (clip->timeline_us[i+1] <= clip->timeline_us[i]) return false;

    int64_t started = now_us();
    AMediaExtractor *reader = AMediaExtractor_new();
    AMediaFormat *format = NULL;
    AMediaCodec *codec = NULL;
    bool running = false, observing = false;
    struct observations times = {0};
    const char *mime = NULL;
    int32_t width = 0, height = 0;
    char *name = NULL;
    report->status = "extractor";
    if (!reader || AMediaExtractor_setDataSourceFd(reader, clip->fd, clip->offset, clip->length) != AMEDIA_OK ||
        AMediaExtractor_getTrackCount(reader) != 1) goto done;
    report->status = "track";
    format = AMediaExtractor_getTrackFormat(reader, 0);
    if (!format || !AMediaFormat_getString(format, AMEDIAFORMAT_KEY_MIME, &mime) ||
        strcmp(mime, "video/avc") ||
        !AMediaFormat_getInt32(format, AMEDIAFORMAT_KEY_WIDTH, &width) || width != clip->width ||
        !AMediaFormat_getInt32(format, AMEDIAFORMAT_KEY_HEIGHT, &height) || height != clip->height ||
        AMediaExtractor_selectTrack(reader, 0) != AMEDIA_OK) goto done;
    report->status = "decoder";
    codec = AMediaCodec_createDecoderByType(mime);
    if (!codec || AMediaCodec_getName(codec, &name) != AMEDIA_OK || !name) goto done;
    size_t count = strlen(name);
    if (count >= sizeof report->codec) count = sizeof report->codec - 1;
    memcpy(report->codec, name, count); // report starts zero-filled
    AMediaCodec_releaseName(codec, name);
    report->status = "configure";
    if (AMediaCodec_configure(codec, format, window, NULL, 0) != AMEDIA_OK) goto done;
    report->status = "callback";
    if (AMediaCodec_setOnFrameRenderedCallback(codec, rendered, &times) != AMEDIA_OK) goto done;
    observing = true;
    report->status = "start";
    if (AMediaCodec_start(codec) != AMEDIA_OK) goto done;
    running = true;
    report->status = stream(clip, reader, codec, cancelled, report, started);

done:
    if (observing) AMediaCodec_setOnFrameRenderedCallback(codec, NULL, NULL);
    if (running) AMediaCodec_stop(codec);
    if (codec) AMediaCodec_delete(codec);
    if (format) AMediaFormat_delete(format);
    if (reader) AMediaExtractor_delete(reader);
    report->callback_count = times.count;
    report->callback_span_us = (times.last_ns - times.first_ns) / 1000;
    if (atomic_load(cancelled)) report->status = "cancelled";
    return strcmp(report->status, "complete") == 0;
}
