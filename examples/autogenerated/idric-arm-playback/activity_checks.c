// Freestanding Linux test. Exercise the Android callbacks and the actual
// decoder worker, scheduling input deterministically between window posts.
#include "screen.h"
#include <android/asset_manager.h>
#include <android/input.h>
#include <android/log.h>
#include <android/native_activity.h>
#include <pthread.h>
#include <stdbool.h>
#include <time.h>

extern int write_all(unsigned fd, const void *data, unsigned size);
extern const uint8_t camera[], camera_end[], ledger_end[];
extern const uint32_t ledger[];

// Report the line of the first failed expectation as the process exit code.
static int failure;
#define expect(test) do { if (!(test) && !failure) failure = __LINE__; } while (0)

// At most two live allocations, the player and its worker's stream.
static _Alignas(16) uint8_t pool[sizeof(struct stream) + 512];
static size_t used;
void *memset(void *dst, int c, size_t size) {
    for (size_t i = 0; i < size; i++) ((uint8_t *)dst)[i] = c;
    return dst;
}
void *calloc(size_t count, size_t size) {
    if (!count || size > (sizeof pool - used) / count) return NULL;
    void *p = pool + used;
    used += (count * size + 15) & ~(size_t)15;
    return memset(p, 0, count * size);
}
void free(void *p) { if (p) used = (uint8_t *)p - pool; }

struct AAsset { const uint8_t *begin, *end; };
static AAsset video = {camera, camera_end}, sums = {(const uint8_t *)ledger, ledger_end};
static bool matches(const char *a, const char *b) {
    while (*a && *a == *b) { a++; b++; }
    return *a == *b;
}
AAsset *AAssetManager_open(AAssetManager *mgr, const char *name, int mode) {
    expect(mode == AASSET_MODE_BUFFER);
    if (matches(name, "camera.264")) return &video;
    if (matches(name, "camera.fnv")) return &sums;
    return NULL;
}
void AAsset_close(AAsset *asset) {}
off64_t AAsset_getLength64(AAsset *asset) {
    return (uintptr_t)asset->end - (uintptr_t)asset->begin;
}
const void *AAsset_getBuffer(AAsset *asset) { return asset->begin; }
int AAsset_read(AAsset *asset, void *buf, size_t count) {
    if (count != (size_t)AAsset_getLength64(asset)) return -1;
    for (size_t i = 0; i < count; i++) ((uint8_t *)buf)[i] = asset->begin[i];
    return (int)count;
}

struct ALooper { int id; };
struct AInputQueue { int id; };
struct AInputEvent { int action; };
static ALooper main_loop;
static AInputQueue *attached;
static ALooper_callbackFunc drain;
static void *context;
static const int *pending;
static AInputEvent event;
static bool outstanding, dispatched;
enum { end = -3, intercepted, back, down = AMOTION_EVENT_ACTION_DOWN,
       up = AMOTION_EVENT_ACTION_UP, move = AMOTION_EVENT_ACTION_MOVE,
       cancel = AMOTION_EVENT_ACTION_CANCEL };

ALooper *ALooper_forThread(void) { return &main_loop; }
void AInputQueue_attachLooper(AInputQueue *q, ALooper *loop, int ident,
                              ALooper_callbackFunc callback, void *data) {
    expect(!attached && loop == &main_loop && ident == ALOOPER_POLL_CALLBACK);
    attached = q;
    drain = callback;
    context = data;
}
void AInputQueue_detachLooper(AInputQueue *q) {
    expect(q == attached && !outstanding);
    attached = NULL;
    drain = NULL;
}
int32_t AInputQueue_getEvent(AInputQueue *q, AInputEvent **out) {
    expect(q == attached && !outstanding);
    if (*pending == end) return -1;
    event.action = *pending++;
    *out = &event;
    outstanding = true;
    dispatched = false;
    return 0;
}
int32_t AInputQueue_preDispatchEvent(AInputQueue *q, AInputEvent *e) {
    expect(q == attached && e == &event && outstanding && !dispatched);
    dispatched = true;
    if (event.action == intercepted) outstanding = false;
    return !outstanding;
}
int32_t AInputEvent_getType(const AInputEvent *e) {
    expect(dispatched && outstanding);
    return e->action == back ? AINPUT_EVENT_TYPE_KEY : AINPUT_EVENT_TYPE_MOTION;
}
int32_t AMotionEvent_getAction(const AInputEvent *e) { return e->action; }
void AInputQueue_finishEvent(AInputQueue *q, AInputEvent *e, int handled) {
    expect(q == attached && e == &event && outstanding && dispatched);
    expect(handled == (event.action != back));
    outstanding = false;
}
static void deliver(const int *actions) {
    pending = actions;
    expect(drain && drain(7, ALOOPER_EVENT_INPUT, context) == 1);
    expect(*pending == end && !outstanding);
    pending = NULL;
}
#define send(...) deliver((const int[]){__VA_ARGS__, end})

static unsigned started, joined, posts, now;
static void *(*worker)(void *);
static void *argument;
int pthread_create(pthread_t *thread, const pthread_attr_t *attr,
                   void *(*run)(void *), void *arg) {
    expect(!outstanding && started == joined);
    *thread = ++started;
    worker = run;
    argument = arg;
    posts = now = 0;
    return 0;
}
static void execute(void) {
    void *(*run)(void *) = worker;
    worker = NULL;
    expect(run != NULL);
    if (run) run(argument);
}
int pthread_join(pthread_t thread, void **result) {
    expect(!outstanding && thread == (pthread_t)started && started == joined + 1);
    if (worker) execute(); // Window removed before the worker was scheduled.
    joined++;
    return 0;
}
int clock_gettime(clockid_t clock, struct timespec *t) {
    expect(clock == CLOCK_MONOTONIC);
    t->tv_sec = now / 1000000;
    t->tv_nsec = now % 1000000 * 1000;
    return 0;
}
int nanosleep(const struct timespec *duration, struct timespec *remaining) {
    now += duration->tv_sec * 1000000 + duration->tv_nsec / 1000;
    return 0;
}
int __android_log_print(int priority, const char *tag, const char *fmt, ...) {
    if (started <= 2) expect(priority == ANDROID_LOG_INFO);
    return 0;
}
void ANativeActivity_finish(ANativeActivity *a) { expect(false); }
void ANativeActivity_setWindowFlags(ANativeActivity *a, uint32_t add, uint32_t remove) {}

struct ANativeWindow { int id; };
enum { columns = 427, pitch = 448, lag = 66925 };
static uint32_t surface[height * pitch], image[height * width];
int32_t ANativeWindow_getWidth(ANativeWindow *w) { return 1280; }
int32_t ANativeWindow_getHeight(ANativeWindow *w) { return 720; }
int32_t ANativeWindow_setBuffersGeometry(ANativeWindow *w, int32_t x, int32_t y, int32_t format) {
    expect(x == columns && y == height && format == WINDOW_FORMAT_RGBA_8888);
    return 0;
}
int32_t ANativeWindow_lock(ANativeWindow *w, ANativeWindow_Buffer *b, ARect *bounds) {
    b->bits = surface;
    b->width = columns;
    b->height = height;
    b->stride = pitch;
    b->format = WINDOW_FORMAT_RGBA_8888;
    return 0;
}
static void verify_report(void) {
    static struct stream expected;
    const struct timing times = {.posted = frames, .late = 1, .late_after_first = started == 2,
        .first_us = started == 1 ? lag : 0, .max_late_us = lag,
        .total_us = frames * 1000000 / frame_rate};
    expected.decoded = frames;
    expected.checksum = ledger[frames - 1];
    for (int i = 0; i < width * height; i++) image[i] = 0xff211f0au;
    report(image, width, &times, &expected, complete);
    for (int y = 0; y < height; y++)
        for (int x = 0; x < width; x++)
            expect(image[y * width + x] == surface[y * pitch + x + (columns - width) / 2]);
}
int32_t ANativeWindow_unlockAndPost(ANativeWindow *w) {
    if (!posts) send(intercepted, back, down, move, up, down);
    // Delay the first post, then move the same delay one second into replay.
    unsigned late = started == 1 ? 0 : frame_rate;
    if (posts == late) now += lag;
    unsigned due = posts * 1000000 / frame_rate;
    if (posts == late || posts == late + 1) due = late * 1000000 / frame_rate + lag;
    expect(posts <= frames && now == due);
    if (started == 1) {
        for (int y = 0; y < height; y++) {
            for (int x = 0; x < width; x++)
                image[y * width + x] = surface[y * pitch + x + (columns - width) / 2];
            for (int x = columns; x < pitch; x++) expect(surface[y * pitch + x] == 0);
        }
        expect(write_all(posts == frames ? 3 : 1, image, sizeof image));
    }
    if (posts == frames) verify_report();
    posts++;
    return 0;
}

int checks(void) {
    ANativeActivityCallbacks cb = {0};
    ANativeActivity activity = {.callbacks = &cb};
    ANativeWindow window = {0};
    AInputQueue first = {1}, second = {2};
    ANativeActivity_onCreate(&activity, NULL, 0);
    if (!cb.onInputQueueCreated || !cb.onInputQueueDestroyed) return 1;
    cb.onInputQueueCreated(&activity, &first);
    cb.onResume(&activity);
    expect(!started && attached == &first);
    cb.onNativeWindowCreated(&activity, &window);
    execute();
    expect(posts == frames + 1 && started == 1 && joined == 0);

    send(up, back, intercepted); // DOWN was during playback.
    send(down, cancel, up);
    send(down);
    cb.onInputQueueDestroyed(&activity, &first);
    expect(!attached);
    cb.onInputQueueCreated(&activity, &second);
    send(up); // DOWN was on the old queue.
    send(down, move);
    expect(attached == &second && started == 1 && joined == 0);
    send(up, back);
    expect(started == 2 && joined == 1);
    execute();
    expect(posts == frames + 1 && started == 2 && joined == 1);

    send(down);
    cb.onPause(&activity);
    expect(joined == 2);
    cb.onResume(&activity);
    send(up); // DOWN was before pause.
    expect(started == 3);
    cb.onNativeWindowDestroyed(&activity, &window);
    expect(joined == 3 && !posts);
    cb.onDestroy(&activity);
    expect(!attached && !activity.instance && !used);
    return failure < 255 ? failure : 255;
}
