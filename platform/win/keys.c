#include "win.h"

// Canonical USB HID Keyboard/Keypad Page (0x07) usage -> Windows VK and Set-1 scan code.
static const KRWinKey kKeys[] = {
    { 4,   'A',           0x1E, false }, { 5,   'B',           0x30, false },
    { 6,   'C',           0x2E, false }, { 7,   'D',           0x20, false },
    { 8,   'E',           0x12, false }, { 9,   'F',           0x21, false },
    { 10,  'G',           0x22, false }, { 11,  'H',           0x23, false },
    { 12,  'I',           0x17, false }, { 13,  'J',           0x24, false },
    { 14,  'K',           0x25, false }, { 15,  'L',           0x26, false },
    { 16,  'M',           0x32, false }, { 17,  'N',           0x31, false },
    { 18,  'O',           0x18, false }, { 19,  'P',           0x19, false },
    { 20,  'Q',           0x10, false }, { 21,  'R',           0x13, false },
    { 22,  'S',           0x1F, false }, { 23,  'T',           0x14, false },
    { 24,  'U',           0x16, false }, { 25,  'V',           0x2F, false },
    { 26,  'W',           0x11, false }, { 27,  'X',           0x2D, false },
    { 28,  'Y',           0x15, false }, { 29,  'Z',           0x2C, false },
    { 30,  '1',           0x02, false }, { 31,  '2',           0x03, false },
    { 32,  '3',           0x04, false }, { 33,  '4',           0x05, false },
    { 34,  '5',           0x06, false }, { 35,  '6',           0x07, false },
    { 36,  '7',           0x08, false }, { 37,  '8',           0x09, false },
    { 38,  '9',           0x0A, false }, { 39,  '0',           0x0B, false },
    { 40,  VK_RETURN,     0x1C, false }, { 41,  VK_ESCAPE,     0x01, false },
    { 42,  VK_BACK,       0x0E, false }, { 43,  VK_TAB,        0x0F, false },
    { 44,  VK_SPACE,      0x39, false }, { 45,  VK_OEM_MINUS,  0x0C, false },
    { 46,  VK_OEM_PLUS,   0x0D, false }, { 47,  VK_OEM_4,      0x1A, false },
    { 48,  VK_OEM_6,      0x1B, false }, { 49,  VK_OEM_5,      0x2B, false },
    { 51,  VK_OEM_1,      0x27, false }, { 52,  VK_OEM_7,      0x28, false },
    { 53,  VK_OEM_3,      0x29, false }, { 54,  VK_OEM_COMMA,  0x33, false },
    { 55,  VK_OEM_PERIOD, 0x34, false }, { 56,  VK_OEM_2,      0x35, false },
    { 57,  VK_CAPITAL,    0x3A, false },
    { 58,  VK_F1,         0x3B, false }, { 59,  VK_F2,         0x3C, false },
    { 60,  VK_F3,         0x3D, false }, { 61,  VK_F4,         0x3E, false },
    { 62,  VK_F5,         0x3F, false }, { 63,  VK_F6,         0x40, false },
    { 64,  VK_F7,         0x41, false }, { 65,  VK_F8,         0x42, false },
    { 66,  VK_F9,         0x43, false }, { 67,  VK_F10,        0x44, false },
    { 68,  VK_F11,        0x57, false }, { 69,  VK_F12,        0x58, false },
    { 74,  VK_HOME,       0x47, true  }, { 75,  VK_PRIOR,      0x49, true  },
    { 76,  VK_DELETE,     0x53, true  }, { 77,  VK_END,        0x4F, true  },
    { 78,  VK_NEXT,       0x51, true  }, { 79,  VK_RIGHT,      0x4D, true  },
    { 80,  VK_LEFT,       0x4B, true  }, { 81,  VK_DOWN,       0x50, true  },
    { 82,  VK_UP,         0x48, true  },
    { 104, VK_F13,        0x64, false }, { 105, VK_F14,        0x65, false },
    { 106, VK_F15,        0x66, false }, { 107, VK_F16,        0x67, false },
    { 108, VK_F17,        0x68, false }, { 109, VK_F18,        0x69, false },
    { 110, VK_F19,        0x6A, false }, { 111, VK_F20,        0x6B, false },
    { 224, VK_LCONTROL,   0x1D, false }, { 225, VK_LSHIFT,     0x2A, false },
    { 226, VK_LMENU,      0x38, false }, { 227, VK_LWIN,       0x5B, true  },
    { 228, VK_RCONTROL,   0x1D, true  }, { 229, VK_RSHIFT,     0x36, false },
    { 230, VK_RMENU,      0x38, true  }, { 231, VK_RWIN,       0x5C, true  },
};

static const KRWinKey *g_by_usage[256];
static uint16_t g_by_scan[2][256];
static bool g_initialized;

static void initTables(void) {
    if (g_initialized) return;
    size_t count = sizeof(kKeys) / sizeof(kKeys[0]);
    for (size_t i = 0; i < count; i++) {
        const KRWinKey *k = &kKeys[i];
        g_by_usage[k->usage] = k;
        g_by_scan[k->extended ? 1 : 0][k->scan & 0xFFu] = k->usage;
    }
    g_initialized = true;
}

const KRWinKey *kr_win_key_from_usage(uint16_t usage) {
    initTables();
    return usage < 256 ? g_by_usage[usage] : NULL;
}

uint16_t kr_win_usage_from_ll(DWORD vk, DWORD scan, DWORD flags) {
    initTables();
    // Distinguish left/right modifiers by VK first so Right Shift works regardless of LLKHF_EXTENDED.
    switch (vk) {
        case VK_LCONTROL:
            // Ignore synthetic Left Control emitted before Right Alt on AltGr layouts (scan 0x21D).
            return (scan == 0x21Du) ? 0 : KR_USAGE_LEFT_CONTROL;
        case VK_RCONTROL: return KR_USAGE_RIGHT_CONTROL;
        case VK_LSHIFT:   return KR_USAGE_LEFT_SHIFT;
        case VK_RSHIFT:   return KR_USAGE_RIGHT_SHIFT;
        case VK_LMENU:    return KR_USAGE_LEFT_ALT;
        case VK_RMENU:    return KR_USAGE_RIGHT_ALT;
        case VK_LWIN:     return KR_USAGE_LEFT_SUPER;
        case VK_RWIN:     return KR_USAGE_RIGHT_SUPER;
        case VK_F13:      return 104;
        case VK_F14:      return 105;
        case VK_F15:      return 106;
        case VK_F16:      return 107;
        case VK_F17:      return 108;
        case VK_F18:      return 109;
        case VK_F19:      return 110;
        case VK_F20:      return 111;
        default: break;
    }
    bool extended = (flags & LLKHF_EXTENDED) != 0;
    uint16_t sc = (uint16_t)(scan & 0xFFu);
    if (sc != 0) {
        uint16_t usage = g_by_scan[extended ? 1 : 0][sc];
        if (usage != 0) return usage;
    }
    return 0;
}
