#define CINTERFACE
#define COBJMACROS
#include <windows.h>
#include <shellapi.h>
#include <roapi.h>
#include <winstring.h>
#include <windows.applicationmodel.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "win.h"

#if defined(_MSC_VER) || defined(__clang__)
#pragma comment(linker, "/SUBSYSTEM:WINDOWS /ENTRY:mainCRTStartup")
#endif

static HWND g_hwnd;
static NOTIFYICONDATAW g_nid;
static UINT g_taskbar_created;
static HICON g_icons[3];
static bool g_console_attached;

void kr_win_console_attach(void) {
    if (g_console_attached) return;
    if (AttachConsole(ATTACH_PARENT_PROCESS)) {
        FILE *fp = NULL;
        freopen_s(&fp, "CONOUT$", "w", stdout);
        freopen_s(&fp, "CONOUT$", "w", stderr);
        g_console_attached = true;
    }
}

void kr_win_error_w(const wchar_t *message) {
    MessageBoxW(g_hwnd, message, L"KeyRemap", MB_OK | MB_ICONERROR | MB_TOPMOST);
}

void kr_win_error_utf8(const char *message) {
    if (!message) return;
    int needed = MultiByteToWideChar(CP_UTF8, 0, message, -1, NULL, 0);
    if (needed <= 0) return;
    wchar_t *wide = (wchar_t *)malloc((size_t)needed * sizeof(wchar_t));
    if (!wide) return;
    MultiByteToWideChar(CP_UTF8, 0, message, -1, wide, needed);
    kr_win_error_w(wide);
    free(wide);
}

// ---- Packaged (MSIX) detection & StartupTask / Run key login management ----

typedef LONG(WINAPI *GetCurrentPackageFullNameFn)(UINT32 *, PWSTR);

static bool isPackagedApp(void) {
    static int cached = -1;
    if (cached >= 0) return cached == 1;
    HMODULE k32 = GetModuleHandleW(L"kernel32.dll");
    GetCurrentPackageFullNameFn fn = k32
        ? (GetCurrentPackageFullNameFn)(void *)GetProcAddress(k32, "GetCurrentPackageFullName")
        : NULL;
    if (!fn) {
        cached = 0;
        return false;
    }
    UINT32 len = 0;
    LONG rc = fn(&len, NULL);
    cached = (rc == ERROR_INSUFFICIENT_BUFFER || rc == ERROR_SUCCESS) ? 1 : 0;
    return cached == 1;
}

static bool waitAsyncInfo(IUnknown *op) {
    IAsyncInfo *info = NULL;
    if (FAILED(IUnknown_QueryInterface(op, &IID_IAsyncInfo, (void **)&info)) || !info) return false;
    AsyncStatus status = Started;
    for (int i = 0; i < 400; i++) {
        if (FAILED(IAsyncInfo_get_Status(info, &status))) break;
        if (status != Started) break;
        Sleep(5);
    }
    IAsyncInfo_Release(info);
    return status == Completed;
}

// Windows.ApplicationModel.IStartupTaskStatics ({ee5b60bd-a148-41a7-b26e-e8b88a1e62f8}).
static const GUID kIidStartupTaskStatics = {
    0xee5b60bd, 0xa148, 0x41a7, { 0xb2, 0x6e, 0xe8, 0xb8, 0x8a, 0x1e, 0x62, 0xf8 }
};

static bool queryStartupTask(bool modify, bool enable, bool *outEnabled) {
    if (outEnabled) *outEnabled = false;
    HRESULT initHr = RoInitialize(RO_INIT_MULTITHREADED);
    bool uninit = SUCCEEDED(initHr);
    if (FAILED(initHr) && initHr != RPC_E_CHANGED_MODE) return false;

    HSTRING_HEADER clsHdr, idHdr;
    HSTRING clsName = NULL, taskId = NULL;
    bool ok = false;
    __x_ABI_CWindows_CApplicationModel_CIStartupTaskStatics *statics = NULL;
    __FIAsyncOperation_1_Windows__CApplicationModel__CStartupTask *getOp = NULL;
    __x_ABI_CWindows_CApplicationModel_CIStartupTask *task = NULL;

    if (SUCCEEDED(WindowsCreateStringReference(
            RuntimeClass_Windows_ApplicationModel_StartupTask,
            (UINT32)wcslen(RuntimeClass_Windows_ApplicationModel_StartupTask), &clsHdr, &clsName)) &&
        SUCCEEDED(WindowsCreateStringReference(
            KR_STARTUP_ID, (UINT32)wcslen(KR_STARTUP_ID), &idHdr, &taskId)) &&
        SUCCEEDED(RoGetActivationFactory(clsName, &kIidStartupTaskStatics, (void **)&statics)) &&
        statics &&
        SUCCEEDED(__x_ABI_CWindows_CApplicationModel_CIStartupTaskStatics_GetAsync(statics, taskId, &getOp)) &&
        getOp && waitAsyncInfo((IUnknown *)getOp) &&
        SUCCEEDED(__FIAsyncOperation_1_Windows__CApplicationModel__CStartupTask_GetResults(getOp, &task)) &&
        task) {
        enum __x_ABI_CWindows_CApplicationModel_CStartupTaskState state = StartupTaskState_Disabled;
        if (SUCCEEDED(__x_ABI_CWindows_CApplicationModel_CIStartupTask_get_State(task, &state))) {
            bool isOn = (state == StartupTaskState_Enabled || state == StartupTaskState_EnabledByPolicy);
            if (!modify) {
                if (outEnabled) *outEnabled = isOn;
                ok = true;
            } else if (!enable) {
                ok = SUCCEEDED(__x_ABI_CWindows_CApplicationModel_CIStartupTask_Disable(task));
            } else if (isOn) {
                ok = true;
            } else {
                __FIAsyncOperation_1_Windows__CApplicationModel__CStartupTaskState *reqOp = NULL;
                if (SUCCEEDED(__x_ABI_CWindows_CApplicationModel_CIStartupTask_RequestEnableAsync(task, &reqOp)) &&
                    reqOp && waitAsyncInfo((IUnknown *)reqOp)) {
                    enum __x_ABI_CWindows_CApplicationModel_CStartupTaskState nextState = StartupTaskState_Disabled;
                    if (SUCCEEDED(__FIAsyncOperation_1_Windows__CApplicationModel__CStartupTaskState_GetResults(reqOp, &nextState))) {
                        ok = (nextState == StartupTaskState_Enabled || nextState == StartupTaskState_EnabledByPolicy);
                    }
                }
                if (reqOp) __FIAsyncOperation_1_Windows__CApplicationModel__CStartupTaskState_Release(reqOp);
            }
        }
    }

    if (task) __x_ABI_CWindows_CApplicationModel_CIStartupTask_Release(task);
    if (getOp) __FIAsyncOperation_1_Windows__CApplicationModel__CStartupTask_Release(getOp);
    if (statics) __x_ABI_CWindows_CApplicationModel_CIStartupTaskStatics_Release(statics);
    if (uninit) RoUninitialize();
    return ok;
}

static const wchar_t kRunKey[] = L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
static const wchar_t kRunValue[] = L"KeyRemap";

bool kr_login_enabled(void) {
    if (isPackagedApp()) {
        bool enabled = false;
        queryStartupTask(false, false, &enabled);
        return enabled;
    }
    HKEY key = NULL;
    if (RegOpenKeyExW(HKEY_CURRENT_USER, kRunKey, 0, KEY_QUERY_VALUE, &key) != ERROR_SUCCESS)
        return false;
    DWORD type = 0, size = 0;
    LONG rc = RegQueryValueExW(key, kRunValue, NULL, &type, NULL, &size);
    RegCloseKey(key);
    return rc == ERROR_SUCCESS && type == REG_SZ && size > sizeof(wchar_t);
}

uint8_t kr_login(bool enabled) {
    kr_win_console_attach();
    if (isPackagedApp()) {
        if (queryStartupTask(true, enabled, NULL)) return 0;
        fputs("Allow KeyRemap in Windows Settings > Apps > Startup.\n", stderr);
        return 1;
    }
    HKEY key = NULL;
    if (RegCreateKeyExW(HKEY_CURRENT_USER, kRunKey, 0, NULL, 0, KEY_SET_VALUE, NULL, &key, NULL) != ERROR_SUCCESS) {
        fputs("KeyRemap could not update the Windows Run registry key.\n", stderr);
        return 1;
    }
    LONG rc;
    if (enabled) {
        wchar_t exe[MAX_PATH];
        DWORD len = GetModuleFileNameW(NULL, exe, MAX_PATH);
        if (len == 0 || len >= MAX_PATH) {
            RegCloseKey(key);
            return 1;
        }
        wchar_t cmd[MAX_PATH + 4];
        _snwprintf(cmd, MAX_PATH + 4, L"\"%ls\"", exe);
        DWORD bytes = (DWORD)((wcslen(cmd) + 1) * sizeof(wchar_t));
        rc = RegSetValueExW(key, kRunValue, 0, REG_SZ, (const BYTE *)cmd, bytes);
    } else {
        rc = RegDeleteValueW(key, kRunValue);
        if (rc == ERROR_FILE_NOT_FOUND) rc = ERROR_SUCCESS;
    }
    RegCloseKey(key);
    return rc == ERROR_SUCCESS ? 0 : 1;
}

void kr_settings(bool privacy) {
    (void)privacy;
    ShellExecuteW(NULL, L"open", L"ms-settings:startupapps", NULL, NULL, SW_SHOWNORMAL);
}

uint8_t kr_signal_reload(void) {
    kr_win_console_attach();
    HWND target = FindWindowW(KR_WINDOW_CLASS, NULL);
    if (!target) {
        fputs("KeyRemap is not running.\n", stderr);
        return 1;
    }
    if (!PostMessageW(target, WM_KR_RELOAD, 0, 0)) {
        fputs("KeyRemap could not signal the running instance.\n", stderr);
        return 1;
    }
    return 0;
}

// ---- Procedural 32x32 ARGB tray icons (outline drop, ruby filled drop, warning triangle) ----

static float dropSignedDistance(float x, float y) {
    // Normalized to [0, 1] matching the drop silhouette: pointed apex at (0.5, 0.14), bulb at (0.5, 0.62).
    float dx = x - 0.5f;
    float cy = 0.62f;
    float r = 0.27f;
    if (y >= cy) {
        return sqrtf(dx * dx + (y - cy) * (y - cy)) - r;
    }
    float apexY = 0.14f;
    if (y < apexY) {
        return sqrtf(dx * dx + (y - apexY) * (y - apexY));
    }
    float t = (y - apexY) / (cy - apexY);
    // Smooth teardrop half-width from apex (0) to bulb radius (r).
    float halfW = r * powf(t, 0.72f);
    return fabsf(dx) - halfW;
}

static HICON createTrayIcon(uint8_t kind) {
    enum { SIZE = 32 };
    BITMAPV5HEADER bi;
    memset(&bi, 0, sizeof(bi));
    bi.bV5Size = sizeof(bi);
    bi.bV5Width = SIZE;
    bi.bV5Height = -SIZE;
    bi.bV5Planes = 1;
    bi.bV5BitCount = 32;
    bi.bV5Compression = BI_BITFIELDS;
    bi.bV5RedMask = 0x00FF0000u;
    bi.bV5GreenMask = 0x0000FF00u;
    bi.bV5BlueMask = 0x000000FFu;
    bi.bV5AlphaMask = 0xFF000000u;

    uint32_t *pixels = NULL;
    HDC hdc = GetDC(NULL);
    HBITMAP colorBmp = CreateDIBSection(hdc, (const BITMAPINFO *)&bi, DIB_RGB_COLORS, (void **)&pixels, NULL, 0);
    ReleaseDC(NULL, hdc);
    if (!colorBmp || !pixels) return NULL;

    for (int py = 0; py < SIZE; py++) {
        for (int px = 0; px < SIZE; px++) {
            float x = ((float)px + 0.5f) / (float)SIZE;
            float y = ((float)py + 0.5f) / (float)SIZE;
            uint32_t argb = 0;
            if (kind == KR_ICON_WARNING) {
                float dy = (y - 0.16f) / 0.68f;
                if (dy >= 0.0f && dy <= 1.0f && fabsf(x - 0.5f) <= dy * 0.40f) {
                    argb = 0xFFF5A623u;
                }
            } else {
                float d = dropSignedDistance(x, y);
                if (kind == KR_ICON_ACTIVE) {
                    if (d <= 0.0f) argb = 0xFFED0629u;
                } else {
                    if (d <= 0.0f && d >= -0.095f) argb = 0xFFE6E6E6u;
                }
            }
            pixels[py * SIZE + px] = argb;
        }
    }

    HBITMAP maskBmp = CreateBitmap(SIZE, SIZE, 1, 1, NULL);
    ICONINFO ii;
    memset(&ii, 0, sizeof(ii));
    ii.fIcon = TRUE;
    ii.hbmColor = colorBmp;
    ii.hbmMask = maskBmp;
    HICON icon = CreateIconIndirect(&ii);
    DeleteObject(colorBmp);
    DeleteObject(maskBmp);
    return icon;
}

void kr_status(uint8_t icon_kind, const char *label) {
    if (!g_hwnd) return;
    uint8_t idx = icon_kind <= KR_ICON_WARNING ? icon_kind : KR_ICON_IDLE;
    g_nid.hIcon = g_icons[idx];
    g_nid.uFlags = NIF_ICON | NIF_TIP;
    if (label) {
        MultiByteToWideChar(CP_UTF8, 0, label, -1, g_nid.szTip,
                            (int)(sizeof(g_nid.szTip) / sizeof(g_nid.szTip[0])));
        g_nid.szTip[(sizeof(g_nid.szTip) / sizeof(g_nid.szTip[0])) - 1] = L'\0';
    }
    Shell_NotifyIconW(NIM_MODIFY, &g_nid);
}

void kr_menu_clear(void *menu) {
    HMENU hmenu = (HMENU)menu;
    while (DeleteMenu(hmenu, 0, MF_BYPOSITION)) {}
}

void kr_menu_item(void *menu, const char *title, uint8_t tag, bool checked, const char *shortcut) {
    (void)shortcut;
    HMENU hmenu = (HMENU)menu;
    wchar_t wide[128];
    if (!title || MultiByteToWideChar(CP_UTF8, 0, title, -1, wide, 128) <= 0) return;
    UINT flags = MF_STRING;
    if (tag == 0) flags |= MF_GRAYED | MF_DISABLED;
    if (checked) flags |= MF_CHECKED;
    AppendMenuW(hmenu, flags, (UINT_PTR)tag, wide);
}

void kr_menu_divider(void *menu) {
    AppendMenuW((HMENU)menu, MF_SEPARATOR, 0, NULL);
}

void kr_quit(void) {
    if (g_hwnd) DestroyWindow(g_hwnd);
}

static void showTrayMenu(void) {
    HMENU hmenu = CreatePopupMenu();
    if (!hmenu) return;
    kr_refresh();
    kr_menu((void *)hmenu);
    POINT pt;
    GetCursorPos(&pt);
    SetForegroundWindow(g_hwnd);
    UINT cmd = TrackPopupMenuEx(hmenu, TPM_RIGHTALIGN | TPM_BOTTOMALIGN | TPM_RETURNCMD | TPM_NONOTIFY,
                                pt.x, pt.y, g_hwnd, NULL);
    PostMessageW(g_hwnd, WM_NULL, 0, 0);
    DestroyMenu(hmenu);
    if (cmd > 0 && cmd <= 255) kr_action((uint8_t)cmd);
}

static LRESULT CALLBACK windowProc(HWND hwnd, UINT msg, WPARAM wParam, LPARAM lParam) {
    if (msg == g_taskbar_created && g_taskbar_created != 0) {
        g_nid.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
        Shell_NotifyIconW(NIM_ADD, &g_nid);
        kr_refresh();
        return 0;
    }
    switch (msg) {
        case WM_KR_TRAY:
            if (lParam == WM_LBUTTONUP || lParam == WM_RBUTTONUP || lParam == WM_CONTEXTMENU) {
                showTrayMenu();
            }
            return 0;
        case WM_KR_RELOAD:
            kr_reload();
            kr_refresh();
            return 0;
        case WM_KR_SHOW_MENU:
            showTrayMenu();
            return 0;
        case WM_DESTROY:
            kr_stop();
            Shell_NotifyIconW(NIM_DELETE, &g_nid);
            PostQuitMessage(0);
            return 0;
        default:
            return DefWindowProcW(hwnd, msg, wParam, lParam);
    }
}

uint8_t kr_app(void) {
    HANDLE mutex = CreateMutexW(NULL, TRUE, KR_MUTEX_NAME);
    if (!mutex) return 1;
    if (GetLastError() == ERROR_ALREADY_EXISTS) {
        HWND existing = FindWindowW(KR_WINDOW_CLASS, NULL);
        if (existing) PostMessageW(existing, WM_KR_SHOW_MENU, 0, 0);
        CloseHandle(mutex);
        return 0;
    }

    HINSTANCE hInst = GetModuleHandleW(NULL);
    WNDCLASSW wc;
    memset(&wc, 0, sizeof(wc));
    wc.lpfnWndProc = windowProc;
    wc.hInstance = hInst;
    wc.lpszClassName = KR_WINDOW_CLASS;
    if (!RegisterClassW(&wc)) {
        CloseHandle(mutex);
        return 1;
    }

    g_taskbar_created = RegisterWindowMessageW(L"TaskbarCreated");
    g_hwnd = CreateWindowExW(0, KR_WINDOW_CLASS, L"KeyRemap", 0, 0, 0, 0, 0, NULL, NULL, hInst, NULL);
    if (!g_hwnd) {
        CloseHandle(mutex);
        return 1;
    }

    g_icons[KR_ICON_IDLE] = createTrayIcon(KR_ICON_IDLE);
    g_icons[KR_ICON_ACTIVE] = createTrayIcon(KR_ICON_ACTIVE);
    g_icons[KR_ICON_WARNING] = createTrayIcon(KR_ICON_WARNING);

    memset(&g_nid, 0, sizeof(g_nid));
    g_nid.cbSize = sizeof(g_nid);
    g_nid.hWnd = g_hwnd;
    g_nid.uID = 1;
    g_nid.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
    g_nid.uCallbackMessage = WM_KR_TRAY;
    g_nid.hIcon = g_icons[KR_ICON_IDLE];
    wcscpy_s(g_nid.szTip, sizeof(g_nid.szTip) / sizeof(g_nid.szTip[0]), L"KeyRemap");
    Shell_NotifyIconW(NIM_ADD, &g_nid);

    kr_win_configure();
    kr_start();
    kr_refresh();

    MSG msg;
    while (GetMessageW(&msg, NULL, 0, 0) > 0) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }

    for (int i = 0; i < 3; i++) {
        if (g_icons[i]) DestroyIcon(g_icons[i]);
    }
    CloseHandle(mutex);
    return 0;
}
