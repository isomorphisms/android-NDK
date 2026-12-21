#include <stdint.h>
#include "font_generated.h"
/* No startup constructor, allocator, decompressor, or mutable font cache. */
static const uint8_t font_data[FONT_ROWS] = FONT_INITIALIZER;
const uint8_t *font_rows(void) { return font_data; }
int font_row(int index) {
    return (unsigned)index < FONT_ROWS ? font_data[index] : -1;
}
