// Read-only physical I/O for a verified local NTFS volume. The filesystem
// supplies the mapping of $MFT itself. Never read arbitrary file data runs.
#ifndef _WIN32_WINNT
#define _WIN32_WINNT 0x0A00
#endif
#include <windows.h>
#include <winioctl.h>
#include <stddef.h>
#include "ntfs_record.h"

enum { BLOCK_BYTES = 2 * 1024 * 1024, QUEUE_DEPTH = 12 };
typedef struct {
    uint64_t handle, records, cursor, rows, bytes;
} MftInfo;
_Static_assert(sizeof(MftInfo) == 40 && sizeof(NtfsRow) == 48, "MFT ABI must match windows.blood");

typedef struct {
    OVERLAPPED io;
    uint8_t *buffer;
    uint64_t index;
    DWORD length;
    bool pending;
} Block;

typedef struct {
    HANDLE volume;
    uint8_t *memory;
    RETRIEVAL_POINTERS_BUFFER *map;
    uint64_t size, offset, cluster;
    DWORD record, run, next;
    Block blocks[QUEUE_DEPTH];
} MftReader;

void bd_win_mft_close(uint64_t handle) {
    MftReader *m = (MftReader *)(uintptr_t)handle;
    if (!m) return;
    if (m->volume != INVALID_HANDLE_VALUE) {
        CancelIoEx(m->volume, NULL);
        for (unsigned i = 0; i < QUEUE_DEPTH; ++i) {
            Block *b = &m->blocks[i];
            DWORD ignored;
            if (b->pending) GetOverlappedResult(m->volume, &b->io, &ignored, TRUE);
            if (b->io.hEvent) CloseHandle(b->io.hEvent);
        }
        CloseHandle(m->volume);
    }
    if (m->memory) VirtualFree(m->memory, 0, MEM_RELEASE);
    free(m->map);
    free(m);
}

// A fragmented MFT can occupy multiple runs. Validate all of them before
// issuing any reads. Unusual layouts go through the ordinary directory API.
static bool map_mft(MftReader *m, HANDLE file, const NTFS_VOLUME_DATA_BUFFER *v) {
    STARTING_VCN_INPUT_BUFFER start = {0};
    DWORD got;
    for (DWORD cap = 4096; cap <= 16 * 1024 * 1024; cap *= 2) {
        free(m->map);
        m->map = malloc(cap);
        if (!m->map) return false;
        if (!DeviceIoControl(file, FSCTL_GET_RETRIEVAL_POINTERS, &start, sizeof(start),
                             m->map, cap, &got, NULL)) {
            if (GetLastError() == ERROR_MORE_DATA) continue;
            return false;
        }
        const RETRIEVAL_POINTERS_BUFFER *p = m->map;
        size_t header = offsetof(RETRIEVAL_POINTERS_BUFFER, Extents);
        if (got < header || p->ExtentCount > (got - header) / sizeof(p->Extents[0]) ||
            !p->ExtentCount || p->StartingVcn.QuadPart != 0 ||
            p->Extents[0].Lcn.QuadPart != v->MftStartLcn.QuadPart) return false;
        int64_t previous = 0;
        for (DWORD i = 0; i < p->ExtentCount; ++i) {
            int64_t end = p->Extents[i].NextVcn.QuadPart;
            int64_t lcn = p->Extents[i].Lcn.QuadPart;
            if (end <= previous || lcn < 0 || end > v->TotalClusters.QuadPart ||
                lcn > v->TotalClusters.QuadPart - (end - previous)) return false;
            previous = end;
        }
        return (uint64_t)previous * m->cluster >= m->size;
    }
    return false;
}

static bool queue_read(MftReader *m, Block *b) {
    if (m->offset == m->size) return true;
    const RETRIEVAL_POINTERS_BUFFER *map = m->map;
    if (m->run >= map->ExtentCount) return false;
    uint64_t start = m->run ? map->Extents[m->run - 1].NextVcn.QuadPart * m->cluster : 0;
    uint64_t end = map->Extents[m->run].NextVcn.QuadPart * m->cluster;
    uint64_t disk = map->Extents[m->run].Lcn.QuadPart * m->cluster + (m->offset - start);
    uint64_t remaining = (end < m->size ? end : m->size) - m->offset;
    b->length = remaining < BLOCK_BYTES ? (DWORD)remaining : BLOCK_BYTES;
    b->index = m->offset / m->record;
    m->offset += b->length;
    if (m->offset == end) ++m->run;
    HANDLE event = b->io.hEvent;
    ResetEvent(event);
    b->io = (OVERLAPPED){0};
    b->io.hEvent = event;
    b->io.Offset = (DWORD)disk;
    b->io.OffsetHigh = (DWORD)(disk >> 32);
    if (!ReadFile(m->volume, b->buffer, b->length, NULL, &b->io) &&
        GetLastError() != ERROR_IO_PENDING) return false;
    b->pending = true;
    return true;
}

static bool mft_enabled(const char *root, size_t len) {
    if (len != 3 || root[1] != ':' || (root[2] != '\\' && root[2] != '/') ||
        !((root[0] >= 'a' && root[0] <= 'z') || (root[0] >= 'A' && root[0] <= 'Z'))) return false;
    wchar_t opt[2];
    return GetEnvironmentVariableW(L"BLOODDISK_MFT", opt, 2) != 1 || opt[0] != '0';
}

static HANDLE open_volume(char letter) {
    wchar_t path[] = L"\\\\.\\C:";
    path[4] = letter;
    return CreateFileW(path, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                       NULL, OPEN_EXISTING, FILE_FLAG_OVERLAPPED | FILE_FLAG_NO_BUFFERING, NULL);
}

// The picker probes just the selected drive. Only an access denial for a
// local NTFS root can justify a UAC prompt. Never try to elevate twice.
enum { DIRECTORY_SCAN, MFT_DIRECT, MFT_ASK };
int32_t bd_win_mft_mode(const char *root, size_t len) {
    if (!mft_enabled(root, len)) return DIRECTORY_SCAN;
    wchar_t drive[] = L"C:\\", fs[32];
    drive[0] = root[0];
    UINT type = GetDriveTypeW(drive);
    if ((type != DRIVE_FIXED && type != DRIVE_REMOVABLE && type != DRIVE_RAMDISK) ||
        !GetVolumeInformationW(drive, NULL, 0, NULL, NULL, NULL, fs, 32) ||
        _wcsicmp(fs, L"NTFS") != 0) return DIRECTORY_SCAN;
    HANDLE dir = CreateFileW(drive, FILE_READ_ATTRIBUTES, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                             NULL, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OPEN_REPARSE_POINT, NULL);
    if (dir == INVALID_HANDLE_VALUE) return DIRECTORY_SCAN;
    BY_HANDLE_FILE_INFORMATION stat;
    bool real_root = GetFileInformationByHandle(dir, &stat) && stat.nFileIndexLow == 5 &&
                     !(stat.nFileIndexHigh & 0xffff) && !(stat.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT);
    CloseHandle(dir);
    if (!real_root) return DIRECTORY_SCAN;
    HANDLE vol = open_volume(root[0]);
    if (vol != INVALID_HANDLE_VALUE) {
        CloseHandle(vol);
        return MFT_DIRECT;
    }
    if (GetLastError() != ERROR_ACCESS_DENIED) return DIRECTORY_SCAN;
    TOKEN_ELEVATION elevation;
    DWORD got;
    if (!GetTokenInformation(GetCurrentProcessToken(), TokenElevation, &elevation, sizeof(elevation), &got) ||
        elevation.TokenIsElevated) return DIRECTORY_SCAN;
    return MFT_ASK;
}

// The root was already opened without following reparse points. Confirm its
// serial and file number to exclude SUBST paths, redirected drives and races.
int32_t bd_win_mft_open(const char *root, size_t len, uint64_t serial, uint64_t root_id, MftInfo *out) {
    if (!mft_enabled(root, len) || (root_id & NTFS_INDEX_MASK) != 5) return ERROR_NOT_SUPPORTED;
    wchar_t table[] = L"\\\\?\\C:\\$MFT::$DATA";
    table[4] = root[0];
    const DWORD share = FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE;
    HANDLE vol = open_volume(root[0]);
    if (vol == INVALID_HANDLE_VALUE) return (int32_t)GetLastError();
    struct { NTFS_VOLUME_DATA_BUFFER v; NTFS_EXTENDED_VOLUME_DATA ex; } data = {0};
    DWORD got = 0;
    OVERLAPPED request = {0};
    if (!DeviceIoControl(vol, FSCTL_GET_NTFS_VOLUME_DATA, NULL, 0, &data, sizeof(data), &got, &request) &&
        (GetLastError() != ERROR_IO_PENDING || !GetOverlappedResult(vol, &request, &got, TRUE))) {
        DWORD code = GetLastError();
        CloseHandle(vol);
        return (int32_t)code;
    }
    NTFS_VOLUME_DATA_BUFFER *v = &data.v;
    DWORD record = v->BytesPerFileRecordSegment, cluster = v->BytesPerCluster;
    int64_t size = v->MftValidDataLength.QuadPart;
    if (got < sizeof(*v) + 8 || data.ex.MajorVersion != 3 || data.ex.MinorVersion != 1 ||
        (uint32_t)v->VolumeSerialNumber.QuadPart != serial ||
        (record != 1024 && record != 4096) || cluster < record || cluster % record ||
        !v->BytesPerSector || cluster % v->BytesPerSector || size < 16 * (int64_t)record ||
        size % record || size % v->BytesPerSector || v->TotalClusters.QuadPart <= 0 ||
        v->TotalClusters.QuadPart > INT64_MAX / cluster || size / record > UINT32_MAX) {
        CloseHandle(vol);
        return ERROR_NOT_SUPPORTED;
    }
    // Leave room for the previous tree, UI, and other applications.
    MEMORYSTATUSEX available = {.dwLength = sizeof(available)};
    if (!GlobalMemoryStatusEx(&available) || (uint64_t)(size / record) > available.ullAvailPhys / 256) {
        CloseHandle(vol);
        return ERROR_NOT_ENOUGH_MEMORY;
    }
    MftReader *m = calloc(1, sizeof(*m));
    if (!m) { CloseHandle(vol); return ERROR_NOT_ENOUGH_MEMORY; }
    m->volume = vol;
    m->size = (uint64_t)size;
    m->cluster = cluster;
    m->record = record;
    HANDLE file = CreateFileW(table, FILE_READ_ATTRIBUTES, share, NULL, OPEN_EXISTING,
                              FILE_FLAG_BACKUP_SEMANTICS, NULL);
    if (file == INVALID_HANDLE_VALUE) goto failed;
    BY_HANDLE_FILE_INFORMATION info;
    bool ok = GetFileInformationByHandle(file, &info) && info.dwVolumeSerialNumber == serial &&
              info.nFileIndexLow == 0 && (info.nFileIndexHigh & 0xffff) == 0 &&
              map_mft(m, file, v);
    CloseHandle(file);
    if (!ok) goto failed;
    // VirtualAlloc supplies sector-aligned buffers for unbuffered volume reads.
    m->memory = VirtualAlloc(NULL, BLOCK_BYTES * QUEUE_DEPTH, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE);
    if (!m->memory) goto failed;
    for (unsigned i = 0; i < QUEUE_DEPTH; ++i) {
        Block *b = &m->blocks[i];
        b->buffer = m->memory + i * BLOCK_BYTES;
        b->io.hEvent = CreateEventW(NULL, TRUE, FALSE, NULL);
        if (!b->io.hEvent || !queue_read(m, b)) goto failed;
    }
    *out = (MftInfo){ .handle = (uintptr_t)m, .records = m->size / record };
    return 0;
failed:
    bd_win_mft_close((uintptr_t)m);
    return ERROR_READ_FAULT;
}

// Return periodically even on slow media so Blood can service cancellation.
// 0 = finished, 1 = batch, 2 = waiting for I/O, negative = discard this scan.
int32_t bd_win_mft_next(MftInfo *info, NtfsRow *rows, size_t row_cap,
                        uint8_t *names, size_t name_cap) {
    MftReader *m = (MftReader *)(uintptr_t)info->handle;
    Block *b = &m->blocks[m->next];
    if (!b->pending) return info->cursor == info->records ? 0 : -ERROR_READ_FAULT;
    DWORD wait = WaitForSingleObject(b->io.hEvent, 40);
    if (wait == WAIT_TIMEOUT) return 2;
    DWORD got;
    if (wait != WAIT_OBJECT_0 || !GetOverlappedResult(m->volume, &b->io, &got, FALSE) ||
        got != b->length || b->index != info->cursor) return -ERROR_READ_FAULT;
    b->pending = false;
    NtfsBatch batch = { rows, names, row_cap, name_cap, 0, 0 };
    for (DWORD at = 0; at < got; at += m->record) {
        if (!ntfs_decode(b->buffer + at, m->record, info->cursor, &batch))
            return -ERROR_INVALID_DATA;
        ++info->cursor;
    }
    if (!queue_read(m, b)) return -ERROR_READ_FAULT;
    m->next = (m->next + 1) % QUEUE_DEPTH;
    info->rows = batch.count;
    info->bytes = batch.bytes;
    return 1;
}
