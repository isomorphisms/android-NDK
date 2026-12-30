#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include "font_generated.h"
extern const uint8_t *font_rows(void);
/* Control: exactly one explicit allocation and one copy per request. */
uint8_t *font_copy(void) {
    uint8_t *copy = malloc(FONT_ROWS);
    if (copy) memcpy(copy, font_rows(), FONT_ROWS);
    return copy;
}
