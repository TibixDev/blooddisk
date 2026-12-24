// The Win32 boundary for BloodDisk. The graph, worker pool, accounting,
// cancellation, UI state and rendering stay in the shared Blood application.
#ifndef _WIN32_WINNT
#define _WIN32_WINNT 0x0A00
#endif
#ifndef COBJMACROS
#define COBJMACROS
#endif
#include <windows.h>
#include <winioctl.h>
#include <shlobj.h>
#include <shobjidl.h>
#include <stdint.h>
#include <stdlib.h>
#include <wchar.h>

// Match WinDirectory and WinEntry in windows.blood.
typedef struct { uint64_t handle, volume, id; } BdDirectory;
typedef struct { uint64_t id, disk, size; uint32_t attributes; } BdEntry;
typedef struct {
    HANDLE directory;
    FILE_ID_BOTH_DIR_INFO *next;
    // The kernel writes aligned, variable-size directory records here.
    uint64_t records[8192];
} BdReader;

static int to_utf8(const wchar_t *src, int len, char *out, size_t cap) {
    return WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, src, len,
                               out, (int)cap, NULL, NULL);
}

// Blood paths are UTF-8. Directory jobs carry only the part under the
// validated root. Convert to extended-length syntax only for filesystem I/O.
static wchar_t *wide_path(const char *root, size_t len, const char *relative,
                          size_t extra, BOOL extended) {
    if (!len || len > 131072 || extra > 131072 || memchr(root, 0, len) ||
        (extra && memchr(relative, 0, extra))) return NULL;
    wchar_t *path = malloc((len + extra + 10) * sizeof(*path));
    if (!path) return NULL;
    int n = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, root, (int)len, path, (int)len);
    if (!n) goto invalid;
    if (extra) {
        if (path[n-1] != L'\\' && path[n-1] != L'/') path[n++] = L'\\';
        int m = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, relative, (int)extra, path+n, (int)extra);
        if (!m) goto invalid;
        n += m;
    }
    path[n] = 0;
    for (int i = 0; i < n; ++i) if (path[i] == L'/') path[i] = L'\\';
    if (!extended || !wcsncmp(path, L"\\\\?\\", 4)) return path;
    if (n >= 3 && path[1] == L':' && path[2] == L'\\') {
        memmove(path + 4, path, (n + 1) * sizeof(*path));
        memcpy(path, L"\\\\?\\", 4 * sizeof(*path));
    } else if (!wcsncmp(path, L"\\\\", 2) && path[2] != L'.') {
        memmove(path + 8, path + 2, (n - 1) * sizeof(*path));
        memcpy(path, L"\\\\?\\UNC\\", 8 * sizeof(*path));
    }
    return path;
invalid:
    free(path);
    return NULL;
}

// Query the volume that contains the selected folder, including mounted
// volumes. No raw read rights are required for a storage property query.
int32_t bd_win_rotational(const char *root, size_t len) {
    wchar_t *path = wide_path(root, len, NULL, 0, FALSE);
    if (!path) return 0;
    wchar_t mount[32768], volume[64];
    BOOL found = GetVolumePathNameW(path, mount, ARRAYSIZE(mount));
    free(path);
    if (!found) return 0;
    UINT type = GetDriveTypeW(mount);
    if ((type != DRIVE_FIXED && type != DRIVE_REMOVABLE) ||
        !GetVolumeNameForVolumeMountPointW(mount, volume, ARRAYSIZE(volume))) return 0;
    size_t n = wcslen(volume);
    if (!n || volume[n-1] != L'\\') return 0;
    volume[n-1] = 0;
    HANDLE disk = CreateFileW(volume, 0, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                              NULL, OPEN_EXISTING, 0, NULL);
    if (disk == INVALID_HANDLE_VALUE) return 0;
    STORAGE_PROPERTY_QUERY query = { .PropertyId = StorageDeviceSeekPenaltyProperty,
                                     .QueryType = PropertyStandardQuery };
    DEVICE_SEEK_PENALTY_DESCRIPTOR info = {0};
    DWORD got;
    BOOL ok = DeviceIoControl(disk, IOCTL_STORAGE_QUERY_PROPERTY, &query, sizeof(query),
                              &info, sizeof(info), &got, NULL);
    CloseHandle(disk);
    return ok && got >= sizeof(info) && info.Size >= sizeof(info) && info.IncursSeekPenalty;
}

static uint64_t file_id(const BY_HANDLE_FILE_INFORMATION *info) {
    return ((uint64_t)info->nFileIndexHigh << 32) | info->nFileIndexLow;
}

int32_t bd_win_open(const char *root, size_t len, const char *relative, size_t extra, BdDirectory *out) {
    wchar_t *path = wide_path(root, len, relative, extra, TRUE);
    if (!path) return ERROR_INVALID_NAME;
    HANDLE h = CreateFileW(path, FILE_LIST_DIRECTORY | FILE_READ_ATTRIBUTES,
        FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, NULL, OPEN_EXISTING,
        FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OPEN_REPARSE_POINT, NULL);
    DWORD error = GetLastError();
    free(path);
    if (h == INVALID_HANDLE_VALUE) return (int32_t)error;
    BY_HANDLE_FILE_INFORMATION info;
    if (!GetFileInformationByHandle(h, &info)) error = GetLastError();
    else if (info.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) error = ERROR_CANT_ACCESS_FILE;
    else if (!(info.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY)) error = ERROR_DIRECTORY;
    else {
        BdReader *r = malloc(sizeof(*r));
        if (r) {
            r->directory = h;
            r->next = NULL;
            *out = (BdDirectory){(uintptr_t)r, info.dwVolumeSerialNumber, file_id(&info)};
            return 0;
        }
        error = ERROR_OUTOFMEMORY;
    }
    CloseHandle(h);
    return (int32_t)error;
}

// One kernel call per block. Return a UTF-8 name length, zero at EOF or
// a negative Win32 error. File IDs are scoped to the open volume.
int32_t bd_win_next(uint64_t handle, BdEntry *out, char *name, size_t cap) {
    BdReader *r = (BdReader *)(uintptr_t)handle;
    for (;;) {
        if (!r->next) {
            if (!GetFileInformationByHandleEx(r->directory, FileIdBothDirectoryInfo,
                                               r->records, sizeof(r->records))) {
                DWORD err = GetLastError();
                return err == ERROR_NO_MORE_FILES || err == ERROR_FILE_NOT_FOUND ? 0 : -(int32_t)err;
            }
            r->next = (FILE_ID_BOTH_DIR_INFO *)r->records;
        }
        FILE_ID_BOTH_DIR_INFO *e = r->next;
        size_t left = (char *)(r->records + 8192) - (char *)e;
        size_t header = offsetof(FILE_ID_BOTH_DIR_INFO, FileName);
        if (left < header || !e->FileNameLength || (e->FileNameLength & 1) ||
            e->FileNameLength > left - header ||
            (e->NextEntryOffset && (e->NextEntryOffset < header + e->FileNameLength ||
             e->NextEntryOffset > left - header))) return -ERROR_INVALID_DATA;
        r->next = e->NextEntryOffset ? (FILE_ID_BOTH_DIR_INFO *)((char *)e + e->NextEntryOffset) : NULL;
        int n = (int)(e->FileNameLength / sizeof(wchar_t));
        if (e->FileName[0] == L'.' && (n == 1 || (n == 2 && e->FileName[1] == L'.'))) continue;
        int bytes = to_utf8(e->FileName, n, name, cap);
        if (!bytes) return -(int32_t)GetLastError();
        *out = (BdEntry){
            (uint64_t)e->FileId.QuadPart,
            e->AllocationSize.QuadPart > 0 ? (uint64_t)e->AllocationSize.QuadPart : 0,
            e->EndOfFile.QuadPart > 0 ? (uint64_t)e->EndOfFile.QuadPart : 0,
            e->FileAttributes
        };
        return bytes;
    }
}

void bd_win_close(uint64_t handle) {
    BdReader *r = (BdReader *)(uintptr_t)handle;
    CloseHandle(r->directory);
    free(r);
}

uint32_t bd_win_drives(void) { return GetLogicalDrives(); }

int32_t bd_win_drive(const char *root, size_t len, char *label, size_t cap) {
    wchar_t *path = wide_path(root, len, NULL, 0, FALSE);
    if (!path) return 0;
    UINT previous = 0;
    BOOL changed = SetThreadErrorMode(SEM_FAILCRITICALERRORS, &previous);
    UINT kind = GetDriveTypeW(path);
    if (kind == DRIVE_FIXED || kind == DRIVE_REMOVABLE || kind == DRIVE_RAMDISK) {
        wchar_t title[256];
        if (!GetVolumeInformationW(path, title, 256, NULL, NULL, NULL, NULL, 0)) kind = DRIVE_UNKNOWN;
        else if (!to_utf8(title, -1, label, cap)) label[0] = 0;
    }
    if (changed) SetThreadErrorMode(previous, NULL);
    free(path);
    return (int32_t)kind;
}

int32_t bd_win_space(const char *root, size_t len, uint64_t *total, uint64_t *free_bytes, uint64_t *available) {
    wchar_t *path = wide_path(root, len, NULL, 0, TRUE);
    if (!path) return 0;
    ULARGE_INTEGER avail, size, remaining;
    BOOL ok = GetDiskFreeSpaceExW(path, &avail, &size, &remaining);
    free(path);
    if (!ok) return 0;
    *total = size.QuadPart;
    *free_bytes = remaining.QuadPart;
    *available = avail.QuadPart;
    return 1;
}

// Blood's window thread initializes an STA. Never send progress to a window
// outside this thread, even if another instance is in the foreground.
static HWND main_window(void) {
    HWND h = NULL;
    while ((h = FindWindowExW(NULL, h, L"BloodUiWindowClass", NULL))) {
        if (GetWindowThreadProcessId(h, NULL) == GetCurrentThreadId()) return h;
    }
    return NULL;
}

// Only called from the window thread after an explicit Fast scan. Build the
// entire argument list here. No user-supplied path or other flags are forwarded.
int32_t bd_win_elevate(uint8_t letter, int32_t icon) {
    if (!((letter >= 'A' && letter <= 'Z') || (letter >= 'a' && letter <= 'z'))) return 0;
    HWND owner = main_window();
    if (!owner) return 0;
    wchar_t exe[32768], args[32];
    DWORD length = GetModuleFileNameW(NULL, exe, ARRAYSIZE(exe));
    if (!length || length >= ARRAYSIZE(exe)) return 0;
    const wchar_t *mark = icon == 1 ? L"orbit" : icon == 2 ? L"tiles" : L"stack";
    if (swprintf(args, ARRAYSIZE(args), L"--icon=%ls %lc:\\", mark, (wint_t)letter) < 0) return 0;
    SHELLEXECUTEINFOW launch = {
        .cbSize = sizeof(launch), .hwnd = owner, .lpVerb = L"runas",
        .lpFile = exe, .lpParameters = args, .nShow = SW_SHOWNORMAL,
        .fMask = SEE_MASK_NOASYNC | SEE_MASK_FLAG_NO_UI
    };
    // Both Cancel and launch failures leave the original app running.
    return ShellExecuteExW(&launch) != FALSE;
}

void bd_win_progress(int32_t value) {
    static _Thread_local ITaskbarList3 *bar;
    HWND hwnd = main_window();
    if (value < 0) {
        if (bar) {
            if (hwnd) ITaskbarList3_SetProgressState(bar, hwnd, TBPF_NOPROGRESS);
            ITaskbarList3_Release(bar);
            bar = NULL;
        }
        return;
    }
    if (!hwnd) return;
    if (!bar) {
        if (FAILED(CoCreateInstance(&CLSID_TaskbarList, NULL, CLSCTX_INPROC_SERVER,
                                    &IID_ITaskbarList3, (void **)&bar))) return;
        if (FAILED(ITaskbarList3_HrInit(bar))) {
            ITaskbarList3_Release(bar);
            bar = NULL;
            return;
        }
    }
    ITaskbarList3_SetProgressValue(bar, hwnd, (ULONGLONG)value, 100);
}

int32_t bd_win_choose(const char *current, size_t len, char *out, size_t cap) {
    IFileDialog *picker = NULL;
    HRESULT hr = CoCreateInstance(&CLSID_FileOpenDialog, NULL, CLSCTX_INPROC_SERVER,
                                  &IID_IFileDialog, (void **)&picker);
    if (FAILED(hr)) return -1;
    FILEOPENDIALOGOPTIONS options = 0;
    hr = IFileDialog_GetOptions(picker, &options);
    if (SUCCEEDED(hr)) hr = IFileDialog_SetOptions(picker, options | FOS_PICKFOLDERS |
        FOS_FORCEFILESYSTEM | FOS_PATHMUSTEXIST | FOS_DONTADDTORECENT);
    if (SUCCEEDED(hr)) hr = IFileDialog_SetTitle(picker, L"Choose a folder to scan");
    wchar_t *path = wide_path(current, len, NULL, 0, FALSE);
    IShellItem *folder = NULL;
    if (path && SUCCEEDED(SHCreateItemFromParsingName(path, NULL, &IID_IShellItem, (void **)&folder))) {
        IFileDialog_SetFolder(picker, folder);
        IShellItem_Release(folder);
    }
    free(path);
    if (SUCCEEDED(hr)) hr = IFileDialog_Show(picker, main_window());
    int result = hr == HRESULT_FROM_WIN32(ERROR_CANCELLED) ? 0 : -1;
    IShellItem *item = NULL;
    if (SUCCEEDED(hr) && SUCCEEDED(IFileDialog_GetResult(picker, &item))) {
        PWSTR selected = NULL;
        if (SUCCEEDED(IShellItem_GetDisplayName(item, SIGDN_FILESYSPATH, &selected))) {
            result = to_utf8(selected, -1, out, cap) - 1;
            CoTaskMemFree(selected);
        }
        IShellItem_Release(item);
    }
    IFileDialog_Release(picker);
    return result;
}

int32_t bd_win_reveal(const char *name, size_t len, int32_t folder) {
    wchar_t *path = wide_path(name, len, NULL, 0, FALSE);
    if (!path) return 0;
    BOOL ok = FALSE;
    if (folder) {
        DWORD attr = GetFileAttributesW(path);
        if (attr != INVALID_FILE_ATTRIBUTES && (attr & FILE_ATTRIBUTE_DIRECTORY) &&
            !(attr & FILE_ATTRIBUTE_REPARSE_POINT)) {
            ok = (INT_PTR)ShellExecuteW(main_window(), L"explore", path, NULL, NULL, SW_SHOWNORMAL) > 32;
        }
    } else {
        PIDLIST_ABSOLUTE pidl = NULL;
        if (SUCCEEDED(SHParseDisplayName(path, NULL, &pidl, 0, NULL))) {
            ok = SUCCEEDED(SHOpenFolderAndSelectItems(pidl, 0, NULL, 0));
            CoTaskMemFree(pidl);
        }
    }
    free(path);
    return ok;
}

// Hold each checked directory open without FILE_SHARE_DELETE so it cannot
// be replaced while removing its scanned children. A disposition request
// operates on the checked handle itself and cannot remove a nonempty folder.
int32_t bd_win_lock(const char *name, size_t len, uint64_t volume, uint64_t id,
                    int32_t folder, int32_t removing, uint64_t *result) {
    wchar_t *path = wide_path(name, len, NULL, 0, TRUE);
    if (!path) return ERROR_INVALID_NAME;
    HANDLE h = CreateFileW(path, FILE_READ_ATTRIBUTES | (removing ? DELETE : 0),
        FILE_SHARE_READ | FILE_SHARE_WRITE, NULL, OPEN_EXISTING,
        FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OPEN_REPARSE_POINT, NULL);
    DWORD code = GetLastError();
    free(path);
    if (h == INVALID_HANDLE_VALUE) return (int32_t)code;
    BY_HANDLE_FILE_INFORMATION info;
    if (!GetFileInformationByHandle(h, &info)) code = GetLastError();
    else if (!id || volume != info.dwVolumeSerialNumber || id != file_id(&info) ||
             !!(info.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != !!folder ||
             (info.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT)) code = ERROR_NOT_FOUND;
    else {
        *result = (uintptr_t)h;
        return 0;
    }
    CloseHandle(h);
    return (int32_t)code;
}

void bd_win_unlock(uint64_t handle) { CloseHandle((HANDLE)(uintptr_t)handle); }

int32_t bd_win_erase(uint64_t handle) {
    FILE_DISPOSITION_INFO action = { TRUE };
    if (SetFileInformationByHandle((HANDLE)(uintptr_t)handle, FileDispositionInfo, &action, sizeof(action))) return 0;
    return (int32_t)GetLastError();
}

// Ask the source folder for a recycle operation with an explicit destination.
// Never substitute DeleteItem or a file disposition when recycling fails.
int32_t bd_win_recycle(const char *name, size_t len, uint64_t volume, uint64_t id, int32_t folder) {
    wchar_t *path = wide_path(name, len, NULL, 0, FALSE);
    if (!path) return ERROR_INVALID_NAME;
    HRESULT hr = CoInitializeEx(NULL, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);
    if (FAILED(hr)) { free(path); return ERROR_NOT_SUPPORTED; }
    IShellItem *item = NULL, *parent = NULL, *bin = NULL, *moved = NULL;
    ITransferSource *source = NULL;
    hr = SHCreateItemFromParsingName(path, NULL, &IID_IShellItem, (void **)&item);
    if (SUCCEEDED(hr)) hr = IShellItem_GetParent(item, &parent);
    if (SUCCEEDED(hr)) hr = IShellItem_BindToHandler(parent, NULL, &BHID_Transfer,
                                                     &IID_ITransferSource, (void **)&source);
    if (SUCCEEDED(hr)) hr = SHGetKnownFolderItem(&FOLDERID_RecycleBinFolder, KF_FLAG_DEFAULT,
                                                NULL, &IID_IShellItem, (void **)&bin);
    int32_t code = ERROR_NOT_SUPPORTED;
    if (SUCCEEDED(hr)) {
        uint64_t handle = 0;
        code = bd_win_lock(name, len, volume, id, folder, 0, &handle);
        if (!code) {
            bd_win_unlock(handle);
            hr = ITransferSource_RecycleItem(source, item, bin, TSF_NORMAL, &moved);
            if (FAILED(hr) || !moved) code = ERROR_NOT_SUPPORTED;
        }
    }
    if (moved) IShellItem_Release(moved);
    if (bin) IShellItem_Release(bin);
    if (source) ITransferSource_Release(source);
    if (parent) IShellItem_Release(parent);
    if (item) IShellItem_Release(item);
    free(path);
    CoUninitialize();
    return code;
}
