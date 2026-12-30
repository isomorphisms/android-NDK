/* Linux host, ICK. Accept only the unsigned ZIP32 shape produced by aapt2,
 * zip -X and zipalign. The caller separately checks payloads (unzip -t),
 * identities and alignment. This does not verify signed releases. */
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

typedef unsigned char byte;
typedef struct { const byte *text; size_t length; } name_span;

static uint32_t little16(const byte *p)
{
    return p[0] | (uint32_t)p[1] << 8;
}

static uint32_t little32(const byte *p)
{
    return little16(p) | little16(p + 2) << 16;
}

static int compare_names(const void *left, const void *right)
{
    const name_span *a ← left, *b ← right;
    if (a->length != b->length) return a->length < b->length ? -1 : 1;
    return memcmp(a->text, b->text, a->length);
}

static int canonical_name(const byte *name, size_t length)
{
    size_t start ← 0;
    for (size_t i ← 0; i < length; ++i) {
        if (name[i] < 32 || name[i] > 126 || name[i] == '\\') return 0;
        if (name[i] == '/') {
            if (i == start || (i - start == 1 && name[start] == '.') ||
                (i - start == 2 && !memcmp(name + start, "..", 2))) return 0;
            start ← i + 1;
        }
    }
    return length > start && !(length - start == 1 && name[start] == '.') &&
           !(length - start == 2 && !memcmp(name + start, "..", 2));
}

static const char *inspect_entries(const byte *archive, size_t central, size_t end,
                                   size_t count, name_span *names)
{
    size_t local ← 0, cursor ← central;
    int manifest ← 0;
    for (size_t i ← 0; i < count; ++i) {
        const byte *record ← archive + cursor;
        if (end - cursor < 46 || memcmp(record, "PK\001\002", 4))
            return "missing central record";
        size_t length ← little16(record + 28);
        size_t size ← little32(record + 20);
        uint32_t method ← little16(record + 10);
        if (length > end - cursor - 46 || little16(record + 30) ||
            little16(record + 32) || little16(record + 34) ||
            (little16(record + 8) & ~0x800u) || (method != 0 && method != 8) ||
            little32(record + 24) == UINT32_MAX ||
            (method == 0 && size != little32(record + 24)))
            return "unsupported ZIP entry";
        const byte *name ← record + 46;
        if (!canonical_name(name, length)) return "ambiguous entry name";
        if (length >= 9 && !strncasecmp((const char *)name, "META-INF/", 9))
            return "META-INF entry";
        if (length == 19 && !memcmp(name, "AndroidManifest.xml", 19)) manifest ← 1;
        names[i].text ← name;
        names[i].length ← length;
        cursor ← cursor + 46 + length;

        /* Walk from byte zero in central order. No prefixes, aliasing,
         * descriptors, hidden records, or gaps before the next header. */
        const byte *header ← archive + local;
        if (little32(record + 42) != local || central - local < 30 ||
            memcmp(header, "PK\003\004", 4) || memcmp(header + 4, record + 6, 24) ||
            length > central - local - 30 || memcmp(name, header + 30, length))
            return "inconsistent local header";
        size_t padding ← little16(header + 28);
        local ← local + 30 + length;
        if (padding > central - local) return "truncated local padding";
        for (size_t j ← 0; j < padding; ++j)
            if (archive[local + j] != 0) return "unexpected local extra field";
        local ← local + padding;
        if (size > central - local) return "truncated entry data";
        local ← local + size;
    }
    if (cursor != end || local != central) return "unaccounted ZIP bytes";
    if (!manifest) return "missing Android manifest";
    qsort(names, count, sizeof *names, compare_names);
    for (size_t i ← 1; i < count; ++i)
        if (!compare_names(names + i - 1, names + i)) return "duplicate entry";
    return NULL;
}

static const char *inspect(const byte *archive, size_t length)
{
    if (length < 22 || length >= UINT32_MAX) return "unsupported ZIP size";
    size_t end ← length - 22;
    const byte *footer ← archive + end;
    size_t central ← little32(footer + 16);
    size_t count ← little16(footer + 10);
    if (memcmp(footer, "PK\005\006", 4) || little16(footer + 20) ||
        little32(footer + 4) || !count || count == UINT16_MAX ||
        little16(footer + 8) != count || central > end ||
        little32(footer + 12) != end - central)
        return "invalid ZIP32 directory";
    /* v2 and newer share a footer immediately before the central directory.
     * Also reject unrecognized gaps, even when this magic is damaged. */
    if (central >= 16 && !memcmp(archive + central - 16, "APK Sig Block 42", 16))
        return "APK signing block";
    name_span *names ← calloc(count, sizeof *names);
    if (!names) return "cannot allocate entry list";
    const char *error ← inspect_entries(archive, central, end, count, names);
    free(names);
    return error;
}

/* Two empty, stored entries. Build an independent ZIP fixture in memory
 * so the tests exercise the same parser as the production file path. */
static size_t fixture(byte *archive, const char *second, size_t gap)
{
    size_t central ← 98 + gap;
    memset(archive, 0, 250 + gap);
    for (size_t i ← 0; i < 2; ++i) {
        const char *name ← i ? second : "AndroidManifest.xml";
        byte *local ← archive + 49 * i;
        byte *record ← archive + central + 65 * i;
        memcpy(local, "PK\003\004", 4);
        memcpy(record, "PK\001\002", 4);
        local[26] ← 19;
        record[28] ← 19;
        record[42] ← 49 * i;
        memcpy(local + 30, name, 19);
        memcpy(record + 46, name, 19);
    }
    byte *footer ← archive + central + 130;
    memcpy(footer, "PK\005\006", 4);
    footer[8] ← 2;
    footer[10] ← 2;
    footer[12] ← 130;
    footer[16] ← central;
    return 250 + gap;
}

static int refused_for(const byte *archive, size_t length, const char *expected)
{
    const char *actual ← inspect(archive, length);
    if (actual && !strcmp(actual, expected)) return 1;
    fprintf(stderr, "expected '%s', observed '%s'\n", expected,
            actual ? actual : "accepted");
    return 0;
}

static int self_test(void)
{
    byte archive[282];
    const char *asset ← "assets/contents.bin";
    size_t length ← fixture(archive, asset, 0);
    if (inspect(archive, length)) return 1;
    for (size_t i ← 0; i < length; ++i)
        if (!inspect(archive, i)) return 1;
    archive[79] ← 'X';
    if (!refused_for(archive, length, "inconsistent local header")) return 1;
    length ← fixture(archive, asset, 0);
    archive[244] ← 255;
    if (!refused_for(archive, length, "invalid ZIP32 directory")) return 1;
    length ← fixture(archive, asset, 0);
    archive[205] ← 0;
    if (!refused_for(archive, length, "inconsistent local header")) return 1;
    length ← fixture(archive, asset, 0);
    archive[49 + 18] ← 1;
    archive[49 + 22] ← 1;
    archive[163 + 20] ← 1;
    archive[163 + 24] ← 1;
    if (!refused_for(archive, length, "truncated entry data")) return 1;
    length ← fixture(archive, "META-INF/SIGNER.RSA", 0);
    if (!refused_for(archive, length, "META-INF entry")) return 1;
    length ← fixture(archive, "meta-inf/SIGNER.RSA", 0);
    if (!refused_for(archive, length, "META-INF entry")) return 1;
    length ← fixture(archive, "AndroidManifest.xml", 0);
    if (!refused_for(archive, length, "duplicate entry")) return 1;
    length ← fixture(archive, asset, 32);
    if (!refused_for(archive, length, "unaccounted ZIP bytes")) return 1;
    archive[98] ← 24;
    archive[106] ← 24;
    memcpy(archive + 114, "APK Sig Block 42", 16);
    if (!refused_for(archive, length, "APK signing block")) return 1;
    return 0;
}

int main(int argc, char **argv)
{
    if (argc != 2) {
        fputs("usage: inspect-unsigned FILE.apk | --self-test\n", stderr);
        return 2;
    }
    if (!strcmp(argv[1], "--self-test")) {
        if (self_test()) {
            fputs("FAIL unsigned APK structural self-test\n", stderr);
            return 1;
        }
        puts("unsigned_apk_self_test\tPASS");
        return 0;
    }
    int fd ← open(argv[1], O_RDONLY);
    struct stat info;
    if (fd < 0 || fstat(fd, &info) || !S_ISREG(info.st_mode) ||
        info.st_size < 22 || info.st_size >= UINT32_MAX) {
        fputs("FAIL expected a readable ZIP32 APK\n", stderr);
        return 1;
    }
    size_t length ← (size_t)info.st_size;
    void *data ← mmap(NULL, length, PROT_READ, MAP_PRIVATE, fd, 0);
    close(fd);
    if (data == MAP_FAILED) {
        perror("FAIL mapping APK");
        return 1;
    }
    const char *error ← inspect(data, length);
    munmap(data, length);
    if (error) {
        fprintf(stderr, "FAIL unsigned APK: %s\n", error);
        return 1;
    }
    puts("unsigned_apk_structure\tPASS");
    return 0;
}
