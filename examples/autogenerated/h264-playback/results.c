// A one-frame readout after both decoders have disconnected. EGL can release
// the window to another decoder if the activity resumes on the same surface.
#include "results.h"
#include <EGL/egl.h>
#include <GLES/gl.h>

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

static void label(int x, int y, int size, const char *text) {
    for (int column = 0; *text && column < 38; text++, column++, x += 6 * size) {
        char c = *text;
        if (c >= 'a' && c <= 'z') c -= 'a' - 'A';
        unsigned index = 0;
        while (alphabet[index] && alphabet[index] != c) index++;
        if (!alphabet[index]) continue;
        const unsigned char *glyph = columns[index];
        for (int i = 0; i < 5; i++) {
            for (int j = 0; j < 7; j++) {
                if ((glyph[i] & (1 << j)) == 0) continue;
                glScissor(x + i * size, y - j * size, size, size);
                glClear(GL_COLOR_BUFFER_BIT);
            }
        }
    }
}

static void number(int x, int y, int size, unsigned value) {
    char digits[11] = {0};
    unsigned start = 10;
    do {
        digits[--start] = '0' + value % 10;
        value /= 10;
    } while (value);
    label(x, y, size, digits + start);
}

static void draw(int width, int height, const struct playback_report reports[2]) {
    int size = width / 252 < height / 143 ? width / 252 : height / 143;
    if (size < 1) size = 1;
    int left = (width - 228 * size) / 2, top = (height + 125 * size) / 2;
    glClearColor(.04f, .12f, .13f, 1);
    glClear(GL_COLOR_BUFFER_BIT);
    glEnable(GL_SCISSOR_TEST);
    glClearColor(.87f, .97f, .37f, 1);
    label(left, top, 2 * size, "H.264 / 30 FPS");
    for (int i = 0; i < 2; i++) {
        const struct playback_report *r = reports + i;
        int y = top - (22 + i * 55) * size;
        int right = left + 112 * size;
        glClearColor(.87f, .97f, .37f, 1);
        label(left, y, size, i ? "1080P" : "720P");
        label(left + 48 * size, y, size, r->status);
        glClearColor(.88f, .95f, .94f, 1);
        label(left, y - 10 * size, size, r->codec);
        label(left, y - 20 * size, size, "DECODED");
        number(left + 72 * size, y - 20 * size, size, r->decoded);
        label(right, y - 20 * size, size, "SUBMITTED");
        number(right + 78 * size, y - 20 * size, size, r->submitted);
        label(left, y - 30 * size, size, "LATE DROPS");
        number(left + 72 * size, y - 30 * size, size, r->late_drops);
        label(right, y - 30 * size, size, "CALLBACKS");
        number(right + 78 * size, y - 30 * size, size, r->callback_count);
        label(left, y - 40 * size, size, "FIRST MS");
        number(left + 72 * size, y - 40 * size, size, r->first_output_us / 1000);
        label(right, y - 40 * size, size, "MAX LATE MS");
        number(right + 78 * size, y - 40 * size, size, r->maximum_late_us / 1000);
    }
}

bool show_results(ANativeWindow *window, const struct playback_report reports[2]) {
    EGLDisplay display = eglGetDisplay(EGL_DEFAULT_DISPLAY);
    if (display == EGL_NO_DISPLAY || !eglInitialize(display, NULL, NULL)) return false;
    EGLConfig config;
    EGLint count, format, width, height;
    EGLint attributes[] = {EGL_SURFACE_TYPE, EGL_WINDOW_BIT,
        EGL_RENDERABLE_TYPE, EGL_OPENGL_ES_BIT, EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8,
        EGL_BLUE_SIZE, 8, EGL_NONE};
    EGLSurface surface = EGL_NO_SURFACE;
    EGLContext context = EGL_NO_CONTEXT;
    bool ok = false;
    if (!eglChooseConfig(display, attributes, &config, 1, &count) || !count ||
        !eglGetConfigAttrib(display, config, EGL_NATIVE_VISUAL_ID, &format) ||
        ANativeWindow_setBuffersGeometry(window, 0, 0, format) != 0) goto finish;
    surface = eglCreateWindowSurface(display, config, window, NULL);
    context = eglCreateContext(display, config, EGL_NO_CONTEXT, NULL);
    if (surface == EGL_NO_SURFACE || context == EGL_NO_CONTEXT ||
        !eglMakeCurrent(display, surface, surface, context) ||
        !eglQuerySurface(display, surface, EGL_WIDTH, &width) ||
        !eglQuerySurface(display, surface, EGL_HEIGHT, &height)) goto finish;
    draw(width, height, reports);
    ok = glGetError() == GL_NO_ERROR && eglSwapBuffers(display, surface);
finish:
    eglMakeCurrent(display, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
    if (context != EGL_NO_CONTEXT) eglDestroyContext(display, context);
    if (surface != EGL_NO_SURFACE) eglDestroySurface(display, surface);
    eglTerminate(display);
    eglReleaseThread();
    return ok;
}
