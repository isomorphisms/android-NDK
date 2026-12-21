#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
static size_t allocations, allocated_bytes, copies, copied_bytes;
void *__real_malloc(size_t);
void *__real_memcpy(void *, const void *, size_t);
void *__wrap_malloc(size_t n) { ++allocations; allocated_bytes += n; return __real_malloc(n); }
void *__wrap_memcpy(void *d, const void *s, size_t n) { ++copies; copied_bytes += n; return __real_memcpy(d, s, n); }
#include "font_generated.h"
extern const uint8_t *font_rows(void);
extern int font_row(int);
extern uint8_t *font_copy(void);
int main(void) {
    const uint8_t *a = font_rows(), *b = font_rows();
    if (a != b || font_row(-1) != -1 || font_row(FONT_ROWS) != -1) return 1;
    for (int i=0; i<FONT_ROWS; ++i) if (font_row(i) != a[i]) return 5;
    if (allocations || copies) return 6;
    fprintf(stderr, "mapped path\tallocations=%zu\tallocated_bytes=%zu\tcopies=%zu\tcopied_bytes=%zu\n", allocations, allocated_bytes, copies, copied_bytes);
    uint8_t *c = font_copy(), *d = font_copy();
    if (!c || !d || c == d) return 2;
    for (int i=0; i<FONT_ROWS; ++i) {
        if (a[i] != font_row(i) || c[i] != a[i] || d[i] != a[i]) return 3;
        printf("%d\n", font_row(i));
    }
    c[0] ^= 31;
    if (d[0] != a[0] || c[0] == a[0]) return 4;
    if (allocations != 2 || allocated_bytes != 2*FONT_ROWS || copies != 2 || copied_bytes != 2*FONT_ROWS) return 7;
    fprintf(stderr, "copy control (2 calls)\tallocations=%zu\tallocated_bytes=%zu\tcopies=%zu\tcopied_bytes=%zu\n", allocations, allocated_bytes, copies, copied_bytes);
    free(c); free(d);
    return 0;
}
