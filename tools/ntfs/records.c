// Synthetic NTFS records. Run on either CI host without access to a volume.
#include "../../app/ntfs_record.h"
#include <assert.h>
#include <stdio.h>

static uint8_t record[4096], names[1024];
static NtfsRow rows[4];
static NtfsBatch batch;
static unsigned pos;

static void put16(uint8_t *p, uint16_t x) { memcpy(p, &x, 2); }
static void put32(uint8_t *p, uint32_t x) { memcpy(p, &x, 4); }
static void put64(uint8_t *p, uint64_t x) { memcpy(p, &x, 8); }

static void start(unsigned length) {
    memset(record, 0, sizeof(record));
    memcpy(record, "FILE", 4);
    put16(record + 4, 48);
    put16(record + 6, 1 + length/512);
    put16(record + 16, 3);
    pos = length == 1024 ? 56 : 72;
    put16(record + 20, pos);
    put16(record + 22, 1);
    put32(record + 28, length);
    put32(record + 44, 21);
    batch = (NtfsBatch){rows, names, 4, sizeof(names), 0, 0};
}

static uint8_t *attribute(unsigned type, unsigned span) {
    assert(pos + span + 8 <= nt32(record + 28));
    uint8_t *a = record + pos;
    put32(a, type);
    put32(a + 4, span);
    pos += span;
    return a;
}

static uint8_t *resident(unsigned type, unsigned bytes) {
    uint8_t *a = attribute(type, (bytes + 31) & ~7u);
    put32(a + 16, bytes);
    put16(a + 20, 24);
    return a + 24;
}

static void filename(uint64_t parent, unsigned space, const uint16_t *text, unsigned length) {
    uint8_t *v = resident(0x30, 66 + 2*length);
    put64(v, parent);
    v[64] = length;
    v[65] = space;
    memcpy(v + 66, text, 2*length);
}

static void finish(void) {
    put32(record + pos, UINT32_MAX);
    put32(record + 24, pos + 8);
    put16(record + 48, 0x5a5a);
    for (unsigned i = 1; i < nt16(record + 6); ++i) {
        uint8_t *tail = record + 512*i - 2;
        put16(record + 48 + 2*i, nt16(tail));
        put16(tail, 0x5a5a);
    }
}

static bool decode(void) {
    return ntfs_decode(record, nt32(record + 28), 21, &batch);
}

static void names_and_links(void) {
    start(1024);
    // Place a real name across the 512-byte update sequence boundary.
    resident(0x40, 336);
    filename(5, 1, (uint16_t[]){'a', 0x21b, 0x4e2d, 0xd83e, 0xde78}, 5);
    filename(5, 2, (uint16_t[]){'A'}, 1);
    filename(23, 3, (uint16_t[]){'b'}, 1);
    resident(0x80, 5);
    finish();
    assert(decode() && batch.count == 2 && batch.bytes == 11);
    assert(!memcmp(names, "a\xc8\x9b\xe4\xb8\xad\xf0\x9f\xa9\xb8" "b", 11));
    assert(rows[0].id == UINT64_C(0x3000000000015));
    assert(rows[0].parent == 5 && rows[0].disk == 8 && rows[0].size == 5);
    assert(rows[1].parent == 23 && rows[1].offset == 10 && !rows[1].flags);
    assert(rows[1].id == rows[0].id && rows[1].length == 1);

    start(4096);
    put16(record + 22, 3);
    filename(11, 0, (uint16_t[]){'x'}, 1);
    finish();
    assert(decode() && !batch.bytes && batch.count == 1);
    assert(rows[0].flags == (NTFS_BASE | NTFS_DIR | NTFS_INTERNAL));
}

static void streams(void) {
    start(1024);
    uint8_t *a = attribute(0x80, 80);
    a[8] = 1;
    put16(a + 12, 0x8000);
    put16(a + 32, 72);
    put64(a + 40, 1048576);
    put64(a + 48, 1000000);
    put64(a + 64, 4096);
    uint8_t *ext = attribute(0x80, 72);
    ext[8] = 1;
    put64(ext + 16, 5);
    put16(ext + 32, 64);
    uint8_t *other = attribute(0x80, 40);
    other[9] = 1;
    put16(other + 10, 24);
    put16(other + 24, 'a');
    put16(other + 20, 32);
    put32(other + 16, 1);
    finish();
    assert(decode() && batch.count == 1 && rows[0].disk == 4096 && rows[0].size == 1000000);

    start(1024);
    put64(record + 32, 51);
    uint8_t *wof = attribute(0x80, 112);
    wof[8] = 1;
    const char name[] = "WofCompressedData";
    wof[9] = sizeof(name) - 1;
    put16(wof + 10, 64);
    put16(wof + 32, 104);
    put64(wof + 40, 8192);
    for (unsigned i = 0; i < sizeof(name) - 1; ++i) put16(wof + 64 + 2*i, name[i]);
    put32(resident(0xc0, 24), 0x80000017);
    finish();
    assert(decode() && batch.count == 1 && rows[0].id == 51);
    assert(rows[0].backing == 8192 && rows[0].flags == (NTFS_WOF | NTFS_REPARSE | NTFS_BACKING));
}

static void invalid_records(void) {
    start(1024);
    put16(record + 22, 0);
    filename(5, 1, (uint16_t[]){'x'}, 1);
    finish();
    assert(decode() && !batch.count && !batch.bytes);
    start(1024); finish(); record[510] ^= 1; assert(!decode());
    start(4096); finish(); record[4094] ^= 1; assert(!decode());
    start(1024); finish(); put16(record + 4, 510); assert(!decode());
    start(1024); finish(); put32(record + 44, 22); assert(!decode());
    start(1024); finish(); batch.row_cap = 0; assert(!decode());
    start(1024); resident(0x80, 3); finish(); put32(record + 60, 0); assert(!decode());
    start(1024); resident(0x80, 3); finish(); put32(record + 72, UINT32_MAX); assert(!decode());
    start(1024); resident(0x30, 64); finish(); assert(!decode());
    start(1024); filename(5, 1, (uint16_t[]){'x'}, 1); finish(); batch.name_cap = 0; assert(!decode());
    start(1024); filename(5, 1, (uint16_t[]){'.','.'}, 2); finish(); assert(!decode());
    start(1024); filename(5, 1, (uint16_t[]){'\\'}, 1); finish(); assert(!decode());
    start(1024); filename(5, 1, (uint16_t[]){0xd800}, 1); finish(); assert(!decode());
    start(1024); filename(5, 1, (uint16_t[]){0xdc00}, 1); finish(); assert(!decode());
    start(1024);
    filename(5, 1, (uint16_t[]){'a'}, 1);
    filename(5, 1, (uint16_t[]){'b'}, 1);
    finish(); batch.row_cap = 1; assert(!decode());
}

int main(void) {
    names_and_links();
    streams();
    invalid_records();
    puts("NTFS record tests passed");
    return 0;
}
