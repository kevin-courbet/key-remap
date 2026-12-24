#include <stdio.h>
#include <string.h>
#include "win.h"

#define KR_EXTRA_INFO ((ULONG_PTR)0x4B524D50u)

static KRWinProfile *g_profile;
static HHOOK g_kbd_hook;
static HHOOK g_mouse_hook;
static bool g_paused_by_user;

static bool g_has_pending;
static uint16_t g_pending_usage;
static uint64_t g_pending_ns;

// Tracks active direct mapping per physical key so key-up releases the matching destination key.
static uint16_t g_active_map[256];
static LARGE_INTEGER g_qpc_freq;

static uint64_t nowNs(void) {
    if (g_qpc_freq.QuadPart == 0) QueryPerformanceFrequency(&g_qpc_freq);
    LARGE_INTEGER counter;
    QueryPerformanceCounter(&counter);
    uint64_t ticks = (uint64_t)counter.QuadPart;
    uint64_t freq = (uint64_t)g_qpc_freq.QuadPart;
    if (freq == 0) return 0;
    return (ticks / freq) * 1000000000ULL + ((ticks % freq) * 1000000000ULL) / freq;
}

static void sendKey(uint16_t usage, bool down) {
    const KRWinKey *key = kr_win_key_from_usage(usage);
    if (!key) return;

    UINT vk = key->vk;
    // Map physical letter/digit/punctuation scan codes through the active keyboard layout.
    if (usage >= 4 && usage <= 56 && usage != 40 && usage != 41 && usage != 42 && usage != 43 && usage != 44) {
        UINT mapped = MapVirtualKeyW(key->scan, MAPVK_VSC_TO_VK_EX);
        if (mapped != 0) vk = mapped;
    }

    INPUT input;
    memset(&input, 0, sizeof(input));
    input.type = INPUT_KEYBOARD;
    input.ki.wVk = (WORD)vk;
    input.ki.wScan = key->scan;
    input.ki.dwFlags = (key->extended ? KEYEVENTF_EXTENDEDKEY : 0u) | (down ? 0u : KEYEVENTF_KEYUP);
    input.ki.dwExtraInfo = KR_EXTRA_INFO;
    SendInput(1, &input, sizeof(input));
}

static void clearPending(void) {
    g_has_pending = false;
    g_pending_usage = 0;
    g_pending_ns = 0;
}

static void releaseHeldMappings(void) {
    for (int i = 0; i < 256; i++) {
        if (g_active_map[i] != 0) {
            uint16_t dst = g_active_map[i];
            g_active_map[i] = 0;
            sendKey(dst, false);
        }
    }
}

static LRESULT CALLBACK keyboardHookProc(int nCode, WPARAM wParam, LPARAM lParam) {
    if (nCode != HC_ACTION || !g_profile) return CallNextHookEx(g_kbd_hook, nCode, wParam, lParam);

    const KBDLLHOOKSTRUCT *info = (const KBDLLHOOKSTRUCT *)lParam;
    if ((info->flags & LLKHF_INJECTED) != 0 || info->dwExtraInfo == KR_EXTRA_INFO)
        return CallNextHookEx(g_kbd_hook, nCode, wParam, lParam);

    bool isDown = (wParam == WM_KEYDOWN || wParam == WM_SYSKEYDOWN);
    bool isUp = (wParam == WM_KEYUP || wParam == WM_SYSKEYUP);
    if (!isDown && !isUp) return CallNextHookEx(g_kbd_hook, nCode, wParam, lParam);

    uint16_t physUsage = kr_win_usage_from_ll(info->vkCode, info->scanCode, info->flags);
    uint16_t mapped = 0;
    if (physUsage != 0) {
        if (isDown) {
            mapped = g_profile->direct[physUsage];
            g_active_map[physUsage] = mapped;
        } else {
            mapped = g_active_map[physUsage];
            g_active_map[physUsage] = 0;
        }
    }
    uint16_t logicalUsage = mapped ? mapped : physUsage;
    bool isDirectRemapped = (mapped != 0);

    uint16_t heldUsage = g_has_pending ? g_pending_usage : logicalUsage;
    const KRWinTap *rule = (heldUsage < 256 && g_profile->taps[heldUsage].active)
        ? &g_profile->taps[heldUsage] : NULL;

    if (rule) {
        // Windows emits repeated key-down events while a modifier is held; never reset pending_ns.
        if (g_has_pending && logicalUsage == g_pending_usage && isDown) return 1;

        uint64_t now = nowNs();
        uint8_t kind = (logicalUsage == heldUsage)
            ? (isDown ? KR_EVENT_MODIFIER_DOWN : KR_EVENT_MODIFIER_UP)
            : (isDown ? KR_EVENT_OTHER_DOWN : KR_EVENT_OTHER_UP);
        uint8_t action = kr_decide(kind, now, g_has_pending, g_pending_ns, rule->timeout_ns);

        switch (action) {
            case KR_DECIDE_PASS:
                clearPending();
                break;
            case KR_DECIDE_DELAY:
                g_has_pending = true;
                g_pending_usage = heldUsage;
                g_pending_ns = now;
                return 1;
            case KR_DECIDE_CHORD: {
                uint16_t replay = g_pending_usage;
                clearPending();
                sendKey(replay, true);
                break;
            }
            case KR_DECIDE_SEND:
                clearPending();
                sendKey(rule->target, true);
                sendKey(rule->target, false);
                return 1;
            case KR_DECIDE_DISCARD:
                clearPending();
                return 1;
            default:
                clearPending();
                break;
        }
    }

    if (isDirectRemapped) {
        sendKey(logicalUsage, isDown);
        return 1;
    }
    return CallNextHookEx(g_kbd_hook, nCode, wParam, lParam);
}

static LRESULT CALLBACK mouseHookProc(int nCode, WPARAM wParam, LPARAM lParam) {
    if (nCode == HC_ACTION && g_profile && g_has_pending) {
        switch (wParam) {
            case WM_LBUTTONDOWN:
            case WM_RBUTTONDOWN:
            case WM_MBUTTONDOWN:
            case WM_XBUTTONDOWN:
            case WM_MOUSEWHEEL:
            case WM_MOUSEHWHEEL: {
                const KRWinTap *rule = &g_profile->taps[g_pending_usage];
                uint8_t action = kr_decide(KR_EVENT_OTHER_DOWN, nowNs(), true, g_pending_ns, rule->timeout_ns);
                if (action == KR_DECIDE_CHORD) {
                    uint16_t replay = g_pending_usage;
                    clearPending();
                    sendKey(replay, true);
                }
                break;
            }
            default:
                break;
        }
    }
    return CallNextHookEx(g_mouse_hook, nCode, wParam, lParam);
}

static void unhookAll(void) {
    if (g_mouse_hook) {
        UnhookWindowsHookEx(g_mouse_hook);
        g_mouse_hook = NULL;
    }
    if (g_kbd_hook) {
        UnhookWindowsHookEx(g_kbd_hook);
        g_kbd_hook = NULL;
    }
    clearPending();
    releaseHeldMappings();
}

static bool installHooks(const KRWinProfile *next) {
    bool needKbd = (next->mapping_count > 0 || next->has_taps);
    bool needMouse = next->has_taps;

    if (needKbd && !g_kbd_hook) {
        g_kbd_hook = SetWindowsHookExW(WH_KEYBOARD_LL, keyboardHookProc, GetModuleHandleW(NULL), 0);
        if (!g_kbd_hook) {
            kr_win_error_utf8("Windows could not install the keyboard hook.");
            return false;
        }
    }
    if (needMouse && !g_mouse_hook) {
        g_mouse_hook = SetWindowsHookExW(WH_MOUSE_LL, mouseHookProc, GetModuleHandleW(NULL), 0);
        if (!g_mouse_hook) {
            kr_win_error_utf8("Windows could not install the mouse hook.");
            if (!g_profile) unhookAll();
            return false;
        }
    }
    if (!needMouse && g_mouse_hook) {
        UnhookWindowsHookEx(g_mouse_hook);
        g_mouse_hook = NULL;
    }
    if (!needKbd && g_kbd_hook) {
        UnhookWindowsHookEx(g_kbd_hook);
        g_kbd_hook = NULL;
    }
    return true;
}

void kr_win_configure(void) {
    KRWinProfile *loaded = kr_win_load(true);
    if (loaded) {
        kr_win_profile_free(g_profile);
        g_profile = loaded;
    }
}

bool kr_empty(void) {
    return !g_profile || (g_profile->mapping_count == 0 && !g_profile->has_taps);
}

bool kr_authorized(void) {
    return true;
}

bool kr_active(void) {
    if (kr_empty()) return false;
    return g_kbd_hook != NULL && (!g_profile->has_taps || g_mouse_hook != NULL);
}

uint8_t kr_authorize(void) {
    kr_win_console_attach();
    puts("KeyRemap has keyboard access.");
    return 0;
}

void kr_start(void) {
    g_paused_by_user = false;
    if (kr_empty() || kr_active()) return;
    installHooks(g_profile);
}

void kr_stop(void) {
    unhookAll();
    g_paused_by_user = !kr_empty();
}

void kr_reload(void) {
    KRWinProfile *next = kr_win_load(false);
    if (!next) return;
    bool wasActive = kr_active();
    bool paused = g_paused_by_user;
    if (wasActive) {
        clearPending();
        releaseHeldMappings();
        if (!installHooks(next)) {
            kr_win_profile_free(next);
            return;
        }
        kr_win_profile_free(g_profile);
        g_profile = next;
    } else {
        unhookAll();
        kr_win_profile_free(g_profile);
        g_profile = next;
        g_paused_by_user = paused && !kr_empty();
        if (!g_paused_by_user) kr_start();
    }
}
