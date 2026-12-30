#include "h264_playback.h"
#include "results.h"
#include <android/asset_manager.h>
#include <android/log.h>
#include <android/native_activity.h>
#include <android/window.h>
#include <inttypes.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

enum { frames = 180 };
struct player {
    ANativeActivity *activity;
    AAssetManager *assets;
    ANativeWindow *window;
    bool resumed, started;
    pthread_t thread;
    atomic_bool cancelled;
};

static bool load_clock(AAssetManager *assets, int32_t timeline[frames+1]) {
    AAsset *asset = AAssetManager_open(assets, "timeline.us", AASSET_MODE_BUFFER);
    if (!asset) return false;
    char text[2048];
    int count = AAsset_read(asset, text, sizeof text - 1);
    bool ok = count > 0 && count == AAsset_getLength64(asset);
    AAsset_close(asset);
    if (!ok) return false;
    text[count] = 0;
    char *position = text;
    for (int i = 0; i <= frames; i++) {
        char *end;
        long value = strtol(position, &end, 10);
        if (end == position || *end != '\n' || value != (i * 1000000 + 15) / 30)
            return false;
        timeline[i] = value;
        position = end + 1;
    }
    return position == text + count;
}

// The generic APK packager can deflate mp4 assets. Use the APK descriptor
// when possible and a bounded anonymous descriptor otherwise.
static int open_clip(AAssetManager *assets, const char *path, struct video_clip *clip) {
    AAsset *asset = AAssetManager_open(assets, path, AASSET_MODE_STREAMING);
    if (!asset) return -1;
    int fd = AAsset_openFileDescriptor64(asset, &clip->offset, &clip->length);
    if (fd < 0) {
        clip->offset = 0;
        clip->length = AAsset_getLength64(asset);
        if (clip->length > 0 && clip->length <= 8 * 1024 * 1024)
            fd = memfd_create("avcprobe", MFD_CLOEXEC);
        int64_t left = clip->length;
        while (fd >= 0 && left > 0) {
            char bytes[16384];
            int n = AAsset_read(asset, bytes, sizeof bytes);
            if (n <= 0 || n > left || write(fd, bytes, n) != n) {
                close(fd);
                fd = -1;
                break;
            }
            left -= n;
        }
    }
    AAsset_close(asset);
    return fd;
}

static void *run(void *opaque) {
    struct player *player = opaque;
    int32_t timeline[frames+1];
    if (!load_clock(player->assets, timeline)) {
        __android_log_print(ANDROID_LOG_ERROR, "AvcProbe", "invalid presentation clock");
        return NULL;
    }
    ANativeActivity_setWindowFlags(player->activity, AWINDOW_FLAG_KEEP_SCREEN_ON, 0);
    struct playback_report reports[2] = {0};
    for (unsigned i = 0; i < 2 && !atomic_load(&player->cancelled); i++) {
        struct video_clip clip = {
            .width = i == 0 ? 1280 : 1920, .height = i == 0 ? 720 : 1080,
            .timeline_us = timeline, .frames = frames
        };
        clip.fd = open_clip(player->assets, i == 0 ? "720.mp4" : "1080.mp4", &clip);
        struct playback_report report;
        bool ok = play_h264(&clip, player->window, &player->cancelled, &report);
        if (clip.fd >= 0) close(clip.fd);
        reports[i] = report;
        __android_log_print(ok ? ANDROID_LOG_INFO : ANDROID_LOG_ERROR, "AvcProbe",
            "height=%d status=%s codec=%s queued=%u decoded=%u submitted=%u late_drops=%u "
            "callbacks=%u first_output_us=%" PRId64 " last_output_us=%" PRId64
            " maximum_late_us=%" PRId64 " callback_span_us=%" PRId64,
            clip.height, report.status, report.codec, report.queued, report.decoded,
            report.submitted, report.late_drops, report.callback_count, report.first_output_us,
            report.last_output_us, report.maximum_late_us, report.callback_span_us);
    }
    if (!atomic_load(&player->cancelled)) {
        bool shown = show_results(player->window, reports);
        __android_log_print(shown ? ANDROID_LOG_INFO : ANDROID_LOG_ERROR, "AvcProbe",
                            "readout=%s", shown ? "posted" : "failed");
    }
    ANativeActivity_setWindowFlags(player->activity, 0, AWINDOW_FLAG_KEEP_SCREEN_ON);
    return NULL;
}

// Only Android's activity thread changes window, started or resumed.
static void stop(struct player *player) {
    if (!player->started) return;
    atomic_store(&player->cancelled, true);
    pthread_join(player->thread, NULL);
    player->started = false;
}

static void start(struct player *player) {
    if (!player->resumed || !player->window || player->started) return;
    atomic_store(&player->cancelled, false);
    player->started = pthread_create(&player->thread, NULL, run, player) == 0;
    if (!player->started)
        __android_log_print(ANDROID_LOG_ERROR, "AvcProbe", "cannot start decoder thread");
}

static void resume(ANativeActivity *activity) {
    struct player *player = activity->instance;
    player->resumed = true;
    start(player);
}

static void pause_playback(ANativeActivity *activity) {
    struct player *player = activity->instance;
    player->resumed = false;
    stop(player);
}

static void created(ANativeActivity *activity, ANativeWindow *window) {
    struct player *player = activity->instance;
    stop(player);
    player->window = window;
    start(player);
}

static void removed(ANativeActivity *activity, ANativeWindow *window) {
    struct player *player = activity->instance;
    if (window != player->window) return;
    stop(player);
    player->window = NULL;
}

static void destroy(ANativeActivity *activity) {
    stop(activity->instance);
    free(activity->instance);
    activity->instance = NULL;
}

void ANativeActivity_onCreate(ANativeActivity *activity, void *saved, size_t bytes) {
    (void)saved;
    (void)bytes;
    struct player *player = calloc(1, sizeof *player);
    if (!player) {
        ANativeActivity_finish(activity);
        return;
    }
    player->activity = activity;
    player->assets = activity->assetManager;
    atomic_init(&player->cancelled, false);
    activity->instance = player;
    activity->callbacks->onResume = resume;
    activity->callbacks->onPause = pause_playback;
    activity->callbacks->onNativeWindowCreated = created;
    activity->callbacks->onNativeWindowDestroyed = removed;
    activity->callbacks->onDestroy = destroy;
}
