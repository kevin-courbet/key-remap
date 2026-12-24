#pragma once
#include <windows.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include "kr.h"

typedef struct {
    uint16_t usage;
    uint16_t vk;
    uint16_t scan;
    bool extended;
} KRWinKey;

typedef struct {
    uint64_t timeout_ns;
    uint16_t target;
    bool active;
} KRWinTap;

typedef struct {
    uint16_t direct[256];
    uint32_t mapping_count;
    KRWinTap taps[256];
    bool has_taps;
    char *error;
} KRWinProfile;

#define WM_KR_TRAY      (WM_APP + 1)
#define WM_KR_RELOAD    (WM_APP + 2)
#define WM_KR_SHOW_MENU (WM_APP + 3)

#define KR_WINDOW_CLASS L"KeyRemapWindowClass"
#define KR_MUTEX_NAME   L"Local\\io.github.kevin-courbet.KeyRemap"
#define KR_STARTUP_ID   L"KeyRemapStartup"

const KRWinKey *kr_win_key_from_usage(uint16_t usage);
uint16_t kr_win_usage_from_ll(DWORD vk, DWORD scan, DWORD flags);

KRWinProfile *kr_win_load(bool create);
void kr_win_profile_free(KRWinProfile *profile);
void kr_win_configure(void);

void kr_win_error_utf8(const char *message);
void kr_win_error_w(const wchar_t *message);
void kr_win_console_attach(void);
