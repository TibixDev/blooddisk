// NTFS 3.1 file record decoder. Never retain data stream contents or freed names.
// See Microsoft Learn, "Master File Table (Developer Notes)" and "MULTI_SECTOR_HEADER".
#pragma once
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

// The sequence number occupies the high 16 bits of every NTFS file reference.
#define NTFS_INDEX_MASK UINT64_C(0x0000ffffffffffff)
enum {
    NTFS_BASE = 1, NTFS_DIR = 2, NTFS_REPARSE = 4, NTFS_DATA = 8,
    NTFS_WOF = 16, NTFS_INTERNAL = 32, NTFS_BACKING = 64
};

// Matches WinMftRow in windows.blood. A base or extension record may supply
// several names. Only the first row carries that record's metadata.
typedef struct {
    uint64_t id, parent, disk, size, backing;
    uint32_t offset;
    uint16_t length, flags;
} NtfsRow;
typedef struct {
    NtfsRow *rows;
    uint8_t *names;
    size_t row_cap, name_cap, count, bytes;
} NtfsBatch;

// NTFS fields are little-endian. memcpy permits unaligned loads on x86-64.
static inline uint16_t nt16(const uint8_t *p) { uint16_t x; memcpy(&x, p, 2); return x; }
static inline uint32_t nt32(const uint8_t *p) { uint32_t x; memcpy(&x, p, 4); return x; }
static inline uint64_t nt64(const uint8_t *p) { uint64_t x; memcpy(&x, p, 8); return x; }

// Most names are ASCII. Reject malformed UTF-16 and names that would change
// path components when used by Tree.path or a Windows shell operation.
static bool ntfs_name(NtfsBatch *b, NtfsRow *row, const uint8_t *s, unsigned n) {
    if (!n || n * 3 > b->name_cap - b->bytes ||
        (n <= 2 && nt16(s) == '.' && (n == 1 || nt16(s + 2) == '.'))) return false;
    row->offset = (uint32_t)b->bytes;
    uint8_t *out = b->names + b->bytes;
    for (unsigned i = 0; i < n; ++i) {
        uint32_t c = nt16(s + 2*i);
        if (!c || c == '/' || c == '\\' || c == ':') return false;
        if (c < 128) {
            *out++ = (uint8_t)c;
        } else if (c < 2048) {
            *out++ = (uint8_t)(0xc0 | (c >> 6));
            *out++ = 0x80 | (c & 63);
        } else {
            if (c >= 0xd800 && c <= 0xdfff) {
                if (c >= 0xdc00 || ++i >= n) return false;
                uint32_t low = nt16(s + 2*i);
                if (low < 0xdc00 || low > 0xdfff) return false;
                c = 0x10000 + ((c - 0xd800) << 10) + low - 0xdc00;
                *out++ = (uint8_t)(0xf0 | (c >> 18));
                *out++ = 0x80 | ((c >> 12) & 63);
            } else {
                *out++ = (uint8_t)(0xe0 | (c >> 12));
            }
            *out++ = 0x80 | ((c >> 6) & 63);
            *out++ = 0x80 | (c & 63);
        }
    }
    b->bytes = (size_t)(out - b->names);
    row->length = (uint16_t)(b->bytes - row->offset);
    return true;
}

// The Windows Overlay Filter stores the content of a compressed file in a
// named stream. Other alternate streams do not contribute to the main file.
static bool wof_stream(const uint8_t *a, unsigned off) {
    static const char name[] = "WofCompressedData";
    if (a[9] != sizeof(name) - 1) return false;
    for (unsigned i = 0; i < sizeof(name) - 1; ++i)
        if (nt16(a + off + 2*i) != name[i]) return false;
    return true;
}

static bool ntfs_decode(uint8_t *r, unsigned len, uint64_t index, NtfsBatch *b) {
    // The calling reader validates a fixed record size of 1024 or 4096.
    if (len != 1024 && len != 4096) return false;
    if (index < 16) return true; // Internal NTFS files. Root #5 comes from its handle.
    if (nt32(r) != 0x454c4946) return !nt32(r) && !nt16(r + 22);
    if (!(nt16(r + 22) & 1)) return true;

    // Restore every 512-byte stride's final word before looking at attributes.
    // A sequence mismatch indicates a torn record. Reject the entire attempt.
    unsigned usa = nt16(r + 4), words = nt16(r + 6), pos = nt16(r + 20);
    unsigned used = nt32(r + 24);
    if (words != 1 + len/512 || usa < 48 || (usa & 1) || usa + 2*words > 510 ||
        pos < usa + 2*words || (pos & 7) || used > len || nt32(r + 28) != len ||
        nt32(r + 44) != index || b->count == b->row_cap) return false;
    for (unsigned i = 1; i < words; ++i) {
        uint8_t *tail = r + i*512 - 2;
        if (nt16(tail) != nt16(r + usa)) return false;
        memcpy(tail, r + usa + 2*i, 2);
    }

    uint64_t base = nt64(r + 32);
    if (base && (base & NTFS_INDEX_MASK) < 16) return true;
    uint64_t id = base ? base : index | ((uint64_t)nt16(r + 16) << 48);
    NtfsRow *first = &b->rows[b->count];
    *first = (NtfsRow){.id = id};
    if (!base) first->flags = NTFS_BASE | ((nt16(r + 22) & 2) ? NTFS_DIR : 0);

    while (pos + 4 <= used) {
        uint8_t *a = r + pos;
        unsigned type = nt32(a);
        if (type == UINT32_MAX) {
            if (first->length || first->flags) ++b->count;
            return true;
        }
        if (used - pos < 24) return false;
        unsigned span = nt32(a + 4);
        if (span < 24 || span > used - pos || (span & 7) || a[8] > 1) return false;
        pos += span;
        if (type == 0xc0) {
            first->flags |= NTFS_REPARSE;
            if (a[8]) continue;
        } else if (type != 0x10 && type != 0x30 && type != 0x80) continue;
        bool backing = type == 0x80 && a[9];
        if (backing) {
            unsigned name = nt16(a + 10);
            if (name < 24 || name + 2u*a[9] > span) return false;
            if (!wof_stream(a, name)) continue;
        }
        if (a[8]) {
            if (type != 0x80 || span < 64 || nt16(a + 32) < 64 || nt16(a + 32) >= span) return false;
            if (nt64(a + 16)) continue; // Only the first extent contains sizes.
            bool physical = (nt16(a + 12) & 0x8001) != 0; // sparse or compressed
            if (physical && (span < 72 || nt16(a + 32) < 72)) return false;
            uint64_t disk = nt64(a + (physical ? 64 : 40)), size = nt64(a + 48);
            if (size > INT64_MAX || disk > INT64_MAX) return false;
            if (first->flags & (backing ? NTFS_BACKING : NTFS_DATA)) return false;
            if (backing) {
                first->backing = disk;
                first->flags |= NTFS_BACKING;
            } else {
                first->disk = disk;
                first->size = size;
                first->flags |= NTFS_DATA;
            }
            continue;
        }
        unsigned bytes = nt32(a + 16), off = nt16(a + 20);
        if (off < 24 || off > span || bytes > span - off) return false;
        uint8_t *v = a + off;
        if (type == 0xc0) {
            if (bytes < 4) return false;
            if (nt32(v) == 0x80000017) first->flags |= NTFS_WOF;
        } else if (type == 0x10) {
            if (bytes < 36) return false;
            if (nt32(v + 32) & 0x400) first->flags |= NTFS_REPARSE;
        } else if (backing) {
            if (first->flags & NTFS_BACKING) return false;
            first->backing = (bytes + 7u) & ~7u;
            first->flags |= NTFS_BACKING;
        } else if (type == 0x80) {
            if (first->flags & NTFS_DATA) return false;
            first->size = bytes;
            first->disk = (bytes + 7u) & ~7u;
            first->flags |= NTFS_DATA;
        } else {
            if (bytes < 66 || bytes < 66u + 2u*v[64] || v[65] > 3) return false;
            if (v[65] == 2) continue; // DOS-only alias, not a second hard link.
            uint64_t parent = nt64(v);
            if ((parent & NTFS_INDEX_MASK) < 16 && (parent & NTFS_INDEX_MASK) != 5) {
                first->flags |= NTFS_INTERNAL;
                continue;
            }
            NtfsRow *row = first;
            if (first->length) {
                if (++b->count == b->row_cap) return false;
                row = &b->rows[b->count];
                *row = (NtfsRow){.id = id};
            }
            row->parent = parent;
            if (!ntfs_name(b, row, v + 66, v[64])) return false;
        }
    }
    return false;
}
