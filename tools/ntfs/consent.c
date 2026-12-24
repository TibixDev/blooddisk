// Exercise the real picker probe on the runner's NTFS system drive. Simulate
// volume access errors and consent without ever displaying UAC in CI.
#define _WIN32_WINNT 0x0A00
#define COBJMACROS
#include <windows.h>
#include <shlobj.h>
#include <shobjidl.h>
#include <winioctl.h>
#include <assert.h>
#include <stdio.h>
#include <wchar.h>

static DWORD volume_error, elevated;
static HANDLE test_open(LPCWSTR path, DWORD access, DWORD share, LPSECURITY_ATTRIBUTES attrs,
                        DWORD disposition, DWORD flags, HANDLE template_file) {
    if (volume_error && !wcscmp(path, L"\\\\.\\C:")) {
        assert(access == GENERIC_READ);
        SetLastError(volume_error);
        return INVALID_HANDLE_VALUE;
    }
    return CreateFileW(path, access, share, attrs, disposition, flags, template_file);
}

static BOOL test_token(HANDLE token, TOKEN_INFORMATION_CLASS type, LPVOID result, DWORD size, DWORD *got) {
    assert(token && type == TokenElevation && size == sizeof(TOKEN_ELEVATION));
    ((TOKEN_ELEVATION *)result)->TokenIsElevated = elevated;
    *got = size;
    return TRUE;
}

#define CreateFileW test_open
#define GetTokenInformation test_token
#include "../../app/mft.c"
#undef GetTokenInformation
#undef CreateFileW

static HWND owner;
static const wchar_t *expected_args;
static int launches;
static BOOL consent;
static BOOL test_launch(SHELLEXECUTEINFOW *info) {
    wchar_t exe[32768];
    assert(GetModuleFileNameW(NULL, exe, ARRAYSIZE(exe)));
    assert(info->hwnd == owner && !wcscmp(info->lpFile, exe));
    assert(!wcscmp(info->lpVerb, L"runas") && !wcscmp(info->lpParameters, expected_args));
    ++launches;
    if (!consent) SetLastError(ERROR_CANCELLED);
    return consent;
}

#define ShellExecuteExW test_launch
#include "../../app/win32.c"
#undef ShellExecuteExW

int main(void) {
    assert(bd_win_mft_mode("C:\\Windows", 10) == DIRECTORY_SCAN);
    assert(bd_win_mft_mode("\\\\host\\share", 12) == DIRECTORY_SCAN);
    assert(bd_win_mft_mode("1:\\", 3) == DIRECTORY_SCAN);
    assert(bd_win_mft_mode("C:\\", 3) == MFT_DIRECT);
    volume_error = ERROR_ACCESS_DENIED;
    assert(bd_win_mft_mode("C:\\", 3) == MFT_ASK);
    assert(SetEnvironmentVariableW(L"BLOODDISK_MFT", L"0"));
    assert(bd_win_mft_mode("C:\\", 3) == DIRECTORY_SCAN);
    assert(SetEnvironmentVariableW(L"BLOODDISK_MFT", NULL));
    elevated = 1;
    assert(bd_win_mft_mode("C:\\", 3) == DIRECTORY_SCAN);
    elevated = 0;
    volume_error = ERROR_NOT_READY;
    assert(bd_win_mft_mode("C:\\", 3) == DIRECTORY_SCAN);

    WNDCLASSW cls = { .lpfnWndProc = DefWindowProcW, .hInstance = GetModuleHandleW(NULL),
                      .lpszClassName = L"BloodUiWindowClass" };
    assert(RegisterClassW(&cls));
    owner = CreateWindowW(cls.lpszClassName, L"Test", 0, 0, 0, 1, 1, NULL, NULL, cls.hInstance, NULL);
    assert(owner && !bd_win_elevate('/', 0) && launches == 0);
    expected_args = L"--icon=orbit C:\\";
    assert(!bd_win_elevate('C', 1) && launches == 1);
    consent = TRUE;
    expected_args = L"--icon=tiles D:\\";
    assert(bd_win_elevate('D', 2) && launches == 2);
    expected_args = L"--icon=stack C:\\";
    assert(bd_win_elevate('C', 0) && launches == 3);
    DestroyWindow(owner);
    assert(!bd_win_elevate('C', 0) && launches == 3);
    puts("NTFS access probe and elevation requests passed");
    return 0;
}
