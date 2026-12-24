#include <shlobj.h>
#include <shellapi.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "win.h"

static char *dupBytes(const char *bytes, size_t count) {
    char *copy = (char *)malloc(count + 1);
    if (!copy) return NULL;
    if (count > 0) memcpy(copy, bytes, count);
    copy[count] = '\0';
    return copy;
}

static wchar_t *utf8ToWide(const char *bytes, size_t count) {
    if (count > (size_t)INT_MAX) return NULL;
    int needed = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, bytes, (int)count, NULL, 0);
    if (needed <= 0) return NULL;
    wchar_t *wide = (wchar_t *)malloc(((size_t)needed + 1) * sizeof(wchar_t));
    if (!wide) return NULL;
    if (MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, bytes, (int)count, wide, needed) <= 0) {
        free(wide);
        return NULL;
    }
    wide[needed] = L'\0';
    return wide;
}

void kr_win_profile_free(KRWinProfile *profile) {
    if (!profile) return;
    free(profile->error);
    free(profile);
}

void kr_map(void *raw, uint16_t from_usage, uint16_t to_usage) {
    KRWinProfile *profile = (KRWinProfile *)raw;
    if (from_usage < 256 && to_usage < 256) {
        profile->direct[from_usage] = to_usage;
        profile->mapping_count++;
    }
}

void kr_tap(void *raw, uint16_t modifier_usage, uint16_t target_usage, uint64_t timeout_ns) {
    KRWinProfile *profile = (KRWinProfile *)raw;
    if (modifier_usage < 256 && target_usage < 256) {
        profile->taps[modifier_usage] = (KRWinTap){
            .timeout_ns = timeout_ns,
            .target = target_usage,
            .active = true,
        };
        profile->has_taps = true;
    }
}

void kr_reject(void *raw, const char *bytes, size_t count) {
    KRWinProfile *profile = (KRWinProfile *)raw;
    free(profile->error);
    profile->error = dupBytes(bytes, count);
}

static bool configPaths(wchar_t *dir1, size_t cap1, wchar_t *dir2, size_t cap2,
                        wchar_t *file, size_t capFile) {
    PWSTR home = NULL;
    wchar_t envBuf[MAX_PATH];
    const wchar_t *base = NULL;
    if (SUCCEEDED(SHGetKnownFolderPath(&FOLDERID_Profile, 0, NULL, &home)) && home) {
        base = home;
    } else {
        DWORD n = GetEnvironmentVariableW(L"USERPROFILE", envBuf, MAX_PATH);
        if (n > 0 && n < MAX_PATH) base = envBuf;
    }
    if (!base) {
        if (home) CoTaskMemFree(home);
        return false;
    }
    int n1 = _snwprintf(dir1, cap1, L"%ls\\.config", base);
    int n2 = _snwprintf(dir2, cap2, L"%ls\\.config\\KeyRemap", base);
    int nf = _snwprintf(file, capFile, L"%ls\\.config\\KeyRemap\\config.json", base);
    if (home) CoTaskMemFree(home);
    return n1 > 0 && (size_t)n1 < cap1 && n2 > 0 && (size_t)n2 < cap2 && nf > 0 && (size_t)nf < capFile;
}

static bool ensureDirectory(const wchar_t *path) {
    if (CreateDirectoryW(path, NULL)) return true;
    return GetLastError() == ERROR_ALREADY_EXISTS;
}

static bool ensureConfig(const wchar_t *dir1, const wchar_t *dir2, const wchar_t *file) {
    DWORD attrs = GetFileAttributesW(file);
    if (attrs != INVALID_FILE_ATTRIBUTES) return true;
    if (!ensureDirectory(dir1) || !ensureDirectory(dir2)) {
        kr_win_error_utf8("Could not create the KeyRemap configuration folder.");
        return false;
    }
    HANDLE h = CreateFileW(file, GENERIC_WRITE, 0, NULL, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, NULL);
    if (h == INVALID_HANDLE_VALUE) {
        if (GetLastError() == ERROR_FILE_EXISTS) return true;
        kr_win_error_utf8("Could not create config.json.");
        return false;
    }
    static const char empty[] = "{\n  \"mappings\": [],\n  \"taps\": []\n}\n";
    DWORD written = 0;
    BOOL ok = WriteFile(h, empty, (DWORD)(sizeof(empty) - 1), &written, NULL);
    CloseHandle(h);
    if (!ok || written != (DWORD)(sizeof(empty) - 1)) {
        kr_win_error_utf8("Could not write the default config.json.");
        return false;
    }
    return true;
}

static KRWinProfile *readProfile(const wchar_t *path, char **problem) {
    *problem = NULL;
    HANDLE h = CreateFileW(path, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE, NULL,
                           OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
    if (h == INVALID_HANDLE_VALUE) {
        *problem = dupBytes("Could not open the mappings file.", 33);
        return NULL;
    }
    BY_HANDLE_FILE_INFORMATION info;
    if (!GetFileInformationByHandle(h, &info) || (info.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0) {
        CloseHandle(h);
        *problem = dupBytes("Select a regular JSON file.", 27);
        return NULL;
    }
    uint8_t buffer[65537];
    size_t total = 0;
    while (total < sizeof(buffer)) {
        DWORD got = 0;
        if (!ReadFile(h, buffer + total, (DWORD)(sizeof(buffer) - total), &got, NULL)) {
            CloseHandle(h);
            *problem = dupBytes("Could not read the mappings file.", 33);
            return NULL;
        }
        if (got == 0) break;
        total += (size_t)got;
    }
    CloseHandle(h);
    if (total > 65536) {
        *problem = dupBytes("The mappings file exceeds 64 KiB.", 33);
        return NULL;
    }

    KRWinProfile *profile = (KRWinProfile *)calloc(1, sizeof(KRWinProfile));
    if (!profile) {
        *problem = dupBytes("Out of memory while loading config.json.", 40);
        return NULL;
    }
    kr_parse(profile, buffer, total);
    if (profile->error) {
        *problem = profile->error;
        profile->error = NULL;
        kr_win_profile_free(profile);
        return NULL;
    }
    return profile;
}

KRWinProfile *kr_win_load(bool create) {
    wchar_t dir1[MAX_PATH], dir2[MAX_PATH], file[MAX_PATH];
    if (!configPaths(dir1, MAX_PATH, dir2, MAX_PATH, file, MAX_PATH)) {
        kr_win_error_utf8("Could not locate the user profile directory.");
        return NULL;
    }
    if (create && !ensureConfig(dir1, dir2, file)) return NULL;
    char *issue = NULL;
    KRWinProfile *profile = readProfile(file, &issue);
    if (!profile) {
        char msg[1024];
        snprintf(msg, sizeof(msg), "Could not load config.json.\n\n%s", issue ? issue : "Unknown error.");
        free(issue);
        kr_win_error_utf8(msg);
        return NULL;
    }
    return profile;
}

void kr_edit(void) {
    wchar_t dir1[MAX_PATH], dir2[MAX_PATH], file[MAX_PATH];
    if (!configPaths(dir1, MAX_PATH, dir2, MAX_PATH, file, MAX_PATH)) {
        kr_win_error_utf8("Could not locate the user profile directory.");
        return;
    }
    if (!ensureConfig(dir1, dir2, file)) return;
    INT_PTR res = (INT_PTR)ShellExecuteW(NULL, L"open", file, NULL, NULL, SW_SHOWNORMAL);
    if (res <= 32) {
        wchar_t quoted[MAX_PATH + 4];
        _snwprintf(quoted, MAX_PATH + 4, L"\"%ls\"", file);
        INT_PTR fallback = (INT_PTR)ShellExecuteW(NULL, L"open", L"notepad.exe", quoted, NULL, SW_SHOWNORMAL);
        if (fallback <= 32) {
            wchar_t msg[MAX_PATH + 64];
            _snwprintf(msg, MAX_PATH + 64, L"Open %ls in a text editor.", file);
            kr_win_error_w(msg);
        }
    }
}

uint8_t kr_check(const char *path, size_t count) {
    kr_win_console_attach();
    if (!path || count == 0) return 64;
    wchar_t *wide = utf8ToWide(path, count);
    if (!wide) {
        fputs("KeyRemap: Invalid file path.\n", stderr);
        return 64;
    }
    char *issue = NULL;
    KRWinProfile *profile = readProfile(wide, &issue);
    free(wide);
    if (!profile) {
        fprintf(stderr, "KeyRemap: %s\n", issue ? issue : "Invalid mappings.");
        free(issue);
        return 1;
    }
    kr_win_profile_free(profile);
    puts("The mappings are valid.");
    return 0;
}
