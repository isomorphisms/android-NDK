#include "screen.h"

#include <android/asset_manager.h>
#include <android/input.h>
#include <android/log.h>
#include <android/looper.h>
#include <android/native_activity.h>
#include <android/window.h>
#include <inttypes.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stdlib.h>
#include <time.h>

struct player {
    ANativeActivity *activity;
    AAssetManager *assets;
    ANativeWindow *window;
    AInputQueue *input;
    bool resumed, started, replay_down;
    pthread_t thread;
    atomic_bool cancelled, replay_ready;
};

static int64_t now_us(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (int64_t)t.tv_sec * 1000000 + t.tv_nsec / 1000;
}

static bool wait_until(struct player *p, int64_t due) {
    while (!atomic_load(&p->cancelled)) {
        int64_t left = due - now_us();
        if (left <= 0) return true;
        struct timespec delay = {0, (long)(left > 5000 ? 5000 : left) * 1000};
        nanosleep(&delay, NULL);
    }
    return false;
}

static bool configure(ANativeWindow *window) {
    int w = ANativeWindow_getWidth(window), h = ANativeWindow_getHeight(window);
    if (w <= 0 || h <= 0 || w > 16384 || h > 16384) return false;
    int dw = (w * height + h / 2) / h;
    int dh = (h * width + w / 2) / w;
    if (dw < width) dw = width;
    if (dh < height) dh = height;
    return dw <= 2048 && dh <= 2048 &&
        ANativeWindow_setBuffersGeometry(window, dw, dh, WINDOW_FORMAT_RGBA_8888) == 0;
}

static bool paint(ANativeWindow *window, const struct stream *s,
                  const struct timing *times, enum status state) {
    ANativeWindow_Buffer b;
    if (ANativeWindow_lock(window, &b, NULL) != 0) return false;
    bool ok = b.bits && b.format == WINDOW_FORMAT_RGBA_8888 && b.width >= width &&
              b.height >= height && b.stride >= b.width;
    if (ok) {
        uint32_t *pixels = b.bits;
        for (int y = 0; y < b.height; ++y)
            for (int x = 0; x < b.width; ++x)
                pixels[y * b.stride + x] = times ? 0xff211f0au : 0xff000000u;
        pixels += (b.height - height) / 2 * b.stride + (b.width - width) / 2;
        if (times) report(pixels, b.stride, times, s, state);
        else render(pixels, b.stride, current_picture(s));
    }
    return ANativeWindow_unlockAndPost(window) == 0 && ok;
}

static enum status play(struct player *p, struct stream *s, struct timing *times,
                        const uint32_t expected[frames]) {
    int64_t origin = now_us();
    for (unsigned n = 0; n < frames; n++) {
        if (atomic_load(&p->cancelled)) return cancelled;
        int64_t before = now_us();
        enum status state = next_picture(s);
        if (state != complete) return state;
        int64_t elapsed = now_us() - before;
        if (elapsed > times->max_decode_us) times->max_decode_us = elapsed;
        if (s->checksum != expected[n]) return mismatch;
        int64_t due = origin + n * 1000000u / frame_rate;
        if (!wait_until(p, due)) return cancelled;
        if (!paint(p->window, s, NULL, complete)) return bad_window;
        int64_t lag = now_us() - due;
        if (!n) times->first_us = lag;
        if (lag > times->max_late_us) times->max_late_us = lag;
        if (lag * frame_rate >= 1000000) {
            times->late++;
            if (n) times->late_after_first++;
        }
        times->posted++;
    }
    if (!wait_until(p, origin + frames * 1000000 / frame_rate)) return cancelled;
    times->total_us = now_us() - origin;
    return complete;
}

static void *run(void *opaque) {
    struct player *p = opaque;
    struct stream *s = calloc(1, sizeof *s);
    if (!s) {
        __android_log_print(ANDROID_LOG_ERROR, "IdricAVC", "cannot allocate frame buffers");
        return NULL;
    }
    struct timing times = {0};
    ANativeActivity_setWindowFlags(p->activity, AWINDOW_FLAG_KEEP_SCREEN_ON, 0);
    AAsset *file = AAssetManager_open(p->assets, "camera.264", AASSET_MODE_BUFFER);
    AAsset *ledger = AAssetManager_open(p->assets, "camera.fnv", AASSET_MODE_BUFFER);
    uint32_t expected[frames];
    enum status state = no_asset;
    bool ready = configure(p->window);
    if (!ready) state = bad_window;
    else if (file && ledger && AAsset_getLength64(file) > 0 &&
             AAsset_getLength64(file) <= 2 * max_payload * (frames + 2) &&
             AAsset_getLength64(ledger) == (int64_t)sizeof expected &&
             AAsset_read(ledger, expected, sizeof expected) == (int)sizeof expected) {
        state = open_stream(s, AAsset_getBuffer(file), (unsigned)AAsset_getLength64(file));
        if (state == complete) state = play(p, s, &times, expected);
    }
    if (ledger) AAsset_close(ledger);
    if (file) AAsset_close(file);
    bool shown = ready && !atomic_load(&p->cancelled) && paint(p->window, s, &times, state);
    ANativeActivity_setWindowFlags(p->activity, 0, AWINDOW_FLAG_KEEP_SCREEN_ON);
    __android_log_print(state == complete && shown ? ANDROID_LOG_INFO : ANDROID_LOG_ERROR,
            "IdricAVC", "status=%u decoder=%d decoded=%u posted=%u late=%u checksum=%08x "
            "first_us=%" PRId64 " max_decode_us=%" PRId64 " max_lag_us=%" PRId64
            " total_us=%" PRId64 " report=%d late_after_first=%u", (unsigned)state, s->error, s->decoded,
            times.posted, times.late, s->checksum, times.first_us, times.max_decode_us,
            times.max_late_us, times.total_us, (int)shown, times.late_after_first);
    free(s);
    // Once published the worker needs no further window or asset access.
    atomic_store(&p->replay_ready, shown);
    return NULL;
}

// Only Android's activity thread changes window, started or resumed.
static void stop(struct player *player) {
    player->replay_down = false;
    if (!player->started) return;
    atomic_store(&player->cancelled, true);
    pthread_join(player->thread, NULL);
    atomic_store(&player->replay_ready, false);
    player->started = false;
}

static void start(struct player *player) {
    if (!player->resumed || !player->window || player->started) return;
    atomic_store(&player->cancelled, false);
    player->started = pthread_create(&player->thread, NULL, run, player) == 0;
    if (!player->started)
        __android_log_print(ANDROID_LOG_ERROR, "IdricAVC", "cannot start decoder thread");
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

// Drain the queue on the activity thread, including after the last frame.
// Leave unhandled events such as Back to the framework.
static int drain_input(int fd, int events, void *data) {
    (void)fd;
    (void)events;
    struct player *player = data;
    AInputQueue *queue = player->input;
    AInputEvent *event;
    while (AInputQueue_getEvent(queue, &event) >= 0) {
        if (AInputQueue_preDispatchEvent(queue, event)) continue;
        bool replay = false;
        bool motion = AInputEvent_getType(event) == AINPUT_EVENT_TYPE_MOTION;
        if (motion) {
            int action = AMotionEvent_getAction(event) & AMOTION_EVENT_ACTION_MASK;
            if (action == AMOTION_EVENT_ACTION_DOWN)
                player->replay_down = atomic_load(&player->replay_ready);
            else if (action != AMOTION_EVENT_ACTION_MOVE) {
                replay = action == AMOTION_EVENT_ACTION_UP && player->replay_down;
                player->replay_down = false;
            }
        }
        AInputQueue_finishEvent(queue, event, motion);
        if (replay) {
            stop(player);
            start(player);
        }
    }
    return 1;
}

static void input_created(ANativeActivity *activity, AInputQueue *queue) {
    struct player *player = activity->instance;
    ALooper *looper = ALooper_forThread();
    if (!looper) {
        ANativeActivity_finish(activity);
        return;
    }
    if (player->input) AInputQueue_detachLooper(player->input);
    player->replay_down = false;
    player->input = queue;
    AInputQueue_attachLooper(queue, looper, ALOOPER_POLL_CALLBACK, drain_input, player);
}

static void input_destroyed(ANativeActivity *activity, AInputQueue *queue) {
    struct player *player = activity->instance;
    if (queue != player->input) return;
    AInputQueue_detachLooper(queue);
    player->input = NULL;
    player->replay_down = false;
}

static void destroy(ANativeActivity *activity) {
    struct player *player = activity->instance;
    if (player->input) input_destroyed(activity, player->input);
    stop(player);
    free(player);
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
    atomic_init(&player->replay_ready, false);
    activity->instance = player;
    activity->callbacks->onResume = resume;
    activity->callbacks->onPause = pause_playback;
    activity->callbacks->onNativeWindowCreated = created;
    activity->callbacks->onNativeWindowDestroyed = removed;
    activity->callbacks->onInputQueueCreated = input_created;
    activity->callbacks->onInputQueueDestroyed = input_destroyed;
    activity->callbacks->onDestroy = destroy;
}
