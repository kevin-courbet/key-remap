#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

// Canonical USB HID Keyboard/Keypad Page (0x07) usage IDs (4..231).
enum {
    KR_USAGE_MIN = 4,
    KR_USAGE_MAX = 231,
    KR_USAGE_CAPS_LOCK = 57,
    KR_USAGE_LEFT_CONTROL = 224,
    KR_USAGE_LEFT_SHIFT = 225,
    KR_USAGE_LEFT_ALT = 226,
    KR_USAGE_LEFT_SUPER = 227,
    KR_USAGE_RIGHT_CONTROL = 228,
    KR_USAGE_RIGHT_SHIFT = 229,
    KR_USAGE_RIGHT_ALT = 230,
    KR_USAGE_RIGHT_SUPER = 231,
};

// Input event kinds passed to kr_decide.
enum {
    KR_EVENT_MODIFIER_DOWN = 1,
    KR_EVENT_MODIFIER_UP = 2,
    KR_EVENT_OTHER_DOWN = 3,
    KR_EVENT_OTHER_UP = 4,
};

// Tap decision actions returned by kr_decide.
enum {
    KR_DECIDE_PASS = 0,
    KR_DECIDE_DELAY = 1,
    KR_DECIDE_CHORD = 2,
    KR_DECIDE_SEND = 3,
    KR_DECIDE_DISCARD = 4,
};

// Status icon states passed to kr_status.
enum {
    KR_ICON_IDLE = 0,
    KR_ICON_ACTIVE = 1,
    KR_ICON_WARNING = 2,
};

// Exported by Blood.
extern void kr_parse(void *profile, const uint8_t *bytes, size_t count);
extern uint8_t kr_decide(uint8_t event_kind, uint64_t now_ns,
                         bool has_pending, uint64_t pending_ns, uint64_t timeout_ns);
extern void kr_refresh(void);
extern void kr_menu(void *menu);
extern void kr_action(uint8_t tag);

// Implemented by each platform adapter.
uint8_t kr_app(void);
uint8_t kr_check(const char *path, size_t count);
uint8_t kr_signal_reload(void);
uint8_t kr_authorize(void);
bool kr_login_enabled(void);
uint8_t kr_login(bool enabled);

void kr_map(void *profile, uint16_t from_usage, uint16_t to_usage);
void kr_tap(void *profile, uint16_t modifier_usage, uint16_t target_usage, uint64_t timeout_ns);
void kr_reject(void *profile, const char *bytes, size_t count);

void kr_status(uint8_t icon_kind, const char *label);
void kr_menu_clear(void *menu);
void kr_menu_item(void *menu, const char *title, uint8_t tag, bool checked, const char *shortcut);
void kr_menu_divider(void *menu);

bool kr_empty(void);
bool kr_active(void);
bool kr_authorized(void);
void kr_start(void);
void kr_stop(void);
void kr_edit(void);
void kr_reload(void);
void kr_settings(bool privacy);
void kr_quit(void);
