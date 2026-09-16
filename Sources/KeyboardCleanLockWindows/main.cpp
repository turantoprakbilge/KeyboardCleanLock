#define UNICODE
#define _UNICODE
#define WIN32_LEAN_AND_MEAN

#include <windows.h>
#include <shellapi.h>
#include <commctrl.h>
#include <uxtheme.h>
#include <vssym32.h>
#include "Resource.h"

#pragma comment(lib, "user32.lib")
#pragma comment(lib, "gdi32.lib")
#pragma comment(lib, "shell32.lib")
#pragma comment(lib, "comctl32.lib")
#pragma comment(lib, "uxtheme.lib")

// Global State
static const wchar_t *g_szClassName = L"KeyboardCleanLockWindow";
static const wchar_t *g_szMutexName = L"KeyboardCleanLock_SingleInstance_Mutex";

static HINSTANCE g_hInstance = NULL;
static HWND g_hMainWnd = NULL;
static HWND g_hBtnAction = NULL;
static HHOOK g_hKeyboardHook = NULL;
static bool g_bKeyboardLocked = false;
static NOTIFYICONDATAW g_nid = { 0 };

static HFONT g_hFontTitle = NULL;
static HFONT g_hFontDesc = NULL;
static HFONT g_hFontBtn = NULL;
static HFONT g_hFontNotice = NULL;
static HICON g_hAppIcon = NULL;

// Low-level Keyboard Hook Procedure
static LRESULT CALLBACK LowLevelKeyboardProc(int nCode, WPARAM wParam, LPARAM lParam) {
    if (nCode == HC_ACTION && g_bKeyboardLocked) {
        // Swallow ALL keyboard input while locked:
        // KeyDown, KeyUp, SysKeyDown, SysKeyUp
        // This blocks:
        // - Standard letters, numbers, punctuation
        // - Arrow keys (Up, Down, Left, Right), Home, End, PageUp, PageDown
        // - Function keys (F1 - F24)
        // - Windows keys (VK_LWIN, VK_RWIN) -> blocks Start Menu, Win+D, Win+S, Win+Space
        // - Task switching / System keys (Alt+Tab, Alt+Esc, Ctrl+Esc)
        // - Volume & Media keys (Volume Mute/Up/Down, Play/Pause, Next/Prev)
        // - Search, App, and Sleep keys
        //
        // Note: Mouse clicks, cursor movement, and trackpad gestures are NOT hooked,
        // so the user can freely click "Klavyenin Kilidini Aç" (Unlock).
        return 1;
    }
    return CallNextHookEx(g_hKeyboardHook, nCode, wParam, lParam);
}

static void UpdateUIState(HWND hWnd);
static void UpdateTrayIcon(HWND hWnd);

static void LockKeyboard(HWND hWnd) {
    if (g_bKeyboardLocked) return;

    g_hKeyboardHook = SetWindowsHookExW(WH_KEYBOARD_LL, LowLevelKeyboardProc, g_hInstance, 0);
    if (!g_hKeyboardHook) {
        MessageBoxW(hWnd,
            L"Klavye kilit kancası (WH_KEYBOARD_LL) başlatılamadı.\nLütfen uygulamayı yönetici olarak çalıştırmayı deneyin.",
            L"Hata - KeyboardCleanLock",
            MB_ICONERROR | MB_OK);
        return;
    }

    g_bKeyboardLocked = true;

    // Keep window on top so the unlock button is always right in front of the user
    SetWindowPos(hWnd, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);

    UpdateUIState(hWnd);
    UpdateTrayIcon(hWnd);
}

static void UnlockKeyboard(HWND hWnd) {
    if (!g_bKeyboardLocked) return;

    if (g_hKeyboardHook) {
        UnhookWindowsHookEx(g_hKeyboardHook);
        g_hKeyboardHook = NULL;
    }

    g_bKeyboardLocked = false;

    // Restore normal window Z-order
    SetWindowPos(hWnd, HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);

    UpdateUIState(hWnd);
    UpdateTrayIcon(hWnd);
}

static void ToggleLock(HWND hWnd) {
    if (g_bKeyboardLocked) {
        UnlockKeyboard(hWnd);
    } else {
        LockKeyboard(hWnd);
    }
}

static void InitTrayIcon(HWND hWnd) {
    ZeroMemory(&g_nid, sizeof(g_nid));
    g_nid.cbSize = sizeof(NOTIFYICONDATAW);
    g_nid.hWnd = hWnd;
    g_nid.uID = 1;
    g_nid.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
    g_nid.uCallbackMessage = WM_APP_TRAYMSG;
    g_nid.hIcon = g_hAppIcon ? g_hAppIcon : LoadIconW(NULL, IDI_APPLICATION);
    wcscpy_s(g_nid.szTip, L"KeyboardCleanLock — Hazır");

    Shell_NotifyIconW(NIM_ADD, &g_nid);
}

static void UpdateTrayIcon(HWND hWnd) {
    if (g_bKeyboardLocked) {
        wcscpy_s(g_nid.szTip, L"KeyboardCleanLock — Klavye Kilitli 🔒");
    } else {
        wcscpy_s(g_nid.szTip, L"KeyboardCleanLock — Hazır ✅");
    }
    Shell_NotifyIconW(NIM_MODIFY, &g_nid);
}

static void RemoveTrayIcon() {
    Shell_NotifyIconW(NIM_DELETE, &g_nid);
}

static void ShowTrayContextMenu(HWND hWnd) {
    POINT pt;
    GetCursorPos(&pt);

    HMENU hMenu = CreatePopupMenu();
    if (!hMenu) return;

    if (g_bKeyboardLocked) {
        AppendMenuW(hMenu, MF_STRING | MF_DISABLED | MF_GRAYED, IDM_TRAY_STATUS, L"Durum: Klavye Kilitli 🔒");
        AppendMenuW(hMenu, MF_SEPARATOR, 0, NULL);
        AppendMenuW(hMenu, MF_STRING, IDM_TRAY_TOGGLE_LOCK, L"Klavyenin Kilidini Aç");
    } else {
        AppendMenuW(hMenu, MF_STRING | MF_DISABLED | MF_GRAYED, IDM_TRAY_STATUS, L"Durum: Hazır ✅");
        AppendMenuW(hMenu, MF_SEPARATOR, 0, NULL);
        AppendMenuW(hMenu, MF_STRING, IDM_TRAY_TOGGLE_LOCK, L"Klavyeyi Kilitle");
    }

    AppendMenuW(hMenu, MF_STRING, IDM_TRAY_SHOW, L"Pencereyi Göster");
    AppendMenuW(hMenu, MF_SEPARATOR, 0, NULL);
    AppendMenuW(hMenu, MF_STRING, IDM_TRAY_EXIT, L"KeyboardCleanLock'tan Çık");

    SetForegroundWindow(hWnd);
    TrackPopupMenu(hMenu, TPM_RIGHTBUTTON | TPM_BOTTOMALIGN | TPM_LEFTALIGN, pt.x, pt.y, 0, hWnd, NULL);
    DestroyMenu(hMenu);
}

static void UpdateUIState(HWND hWnd) {
    if (g_hBtnAction) {
        if (g_bKeyboardLocked) {
            SetWindowTextW(g_hBtnAction, L"Klavyenin Kilidini Aç");
        } else {
            SetWindowTextW(g_hBtnAction, L"Klavyeyi Kilitle");
        }
    }
    InvalidateRect(hWnd, NULL, TRUE);
}

// Window Procedure
static LRESULT CALLBACK WndProc(HWND hWnd, UINT msg, WPARAM wParam, LPARAM lParam) {
    switch (msg) {
    case WM_CREATE: {
        g_hMainWnd = hWnd;

        // Fonts
        g_hFontTitle = CreateFontW(-24, 0, 0, 0, FW_BOLD, FALSE, FALSE, FALSE,
            DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
            DEFAULT_PITCH | FF_DONTCARE, L"Segoe UI");

        g_hFontDesc = CreateFontW(-14, 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE,
            DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
            DEFAULT_PITCH | FF_DONTCARE, L"Segoe UI");

        g_hFontBtn = CreateFontW(-16, 0, 0, 0, FW_SEMIBOLD, FALSE, FALSE, FALSE,
            DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
            DEFAULT_PITCH | FF_DONTCARE, L"Segoe UI");

        g_hFontNotice = CreateFontW(-12, 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE,
            DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
            DEFAULT_PITCH | FF_DONTCARE, L"Segoe UI");

        // Action Button
        g_hBtnAction = CreateWindowW(
            L"BUTTON",
            L"Klavyeyi Kilitle",
            WS_VISIBLE | WS_CHILD | BS_PUSHBUTTON | BS_DEFPUSHBUTTON,
            (520 - 240) / 2, 255, 240, 48,
            hWnd,
            (HMENU)IDC_ACTION_BUTTON,
            g_hInstance,
            NULL);

        if (g_hBtnAction && g_hFontBtn) {
            SendMessageW(g_hBtnAction, WM_SETFONT, (WPARAM)g_hFontBtn, TRUE);
        }

        InitTrayIcon(hWnd);
        return 0;
    }

    case WM_COMMAND: {
        int wmId = LOWORD(wParam);
        switch (wmId) {
        case IDC_ACTION_BUTTON:
            ToggleLock(hWnd);
            break;
        case IDM_TRAY_TOGGLE_LOCK:
            ToggleLock(hWnd);
            break;
        case IDM_TRAY_SHOW:
            ShowWindow(hWnd, SW_RESTORE);
            SetForegroundWindow(hWnd);
            break;
        case IDM_TRAY_EXIT:
            DestroyWindow(hWnd);
            break;
        }
        return 0;
    }

    case WM_APP_TRAYMSG: {
        if (lParam == WM_RBUTTONUP || lParam == WM_CONTEXTMENU) {
            ShowTrayContextMenu(hWnd);
        } else if (lParam == WM_LBUTTONDBLCLK || lParam == WM_LBUTTONUP) {
            ShowWindow(hWnd, SW_RESTORE);
            SetForegroundWindow(hWnd);
        }
        return 0;
    }

    case WM_PAINT: {
        PAINTSTRUCT ps;
        HDC hdc = BeginPaint(hWnd, &ps);

        RECT rcClient;
        GetClientRect(hWnd, &rcClient);

        // Double buffer to prevent flicker
        HDC hdcMem = CreateCompatibleDC(hdc);
        HBITMAP hbmMem = CreateCompatibleBitmap(hdc, rcClient.right, rcClient.bottom);
        HGDIOBJ hbmOld = SelectObject(hdcMem, hbmMem);

        // Background color
        COLORREF clrBg = g_bKeyboardLocked ? RGB(254, 242, 242) : RGB(248, 249, 250);
        HBRUSH hbrBg = CreateSolidBrush(clrBg);
        FillRect(hdcMem, &rcClient, hbrBg);
        DeleteObject(hbrBg);

        // Card Container
        RECT rcCard = { 20, 20, rcClient.right - 20, rcClient.bottom - 20 };
        HBRUSH hbrCard = CreateSolidBrush(RGB(255, 255, 255));
        HPEN hpenCard = CreatePen(PS_SOLID, 1, g_bKeyboardLocked ? RGB(252, 165, 165) : RGB(226, 232, 240));
        HGDIOBJ hOldPen = SelectObject(hdcMem, hpenCard);
        HGDIOBJ hOldBrush = SelectObject(hdcMem, hbrCard);

        RoundRect(hdcMem, rcCard.left, rcCard.top, rcCard.right, rcCard.bottom, 16, 16);

        SelectObject(hdcMem, hOldPen);
        SelectObject(hdcMem, hOldBrush);
        DeleteObject(hpenCard);
        DeleteObject(hbrCard);

        SetBkMode(hdcMem, TRANSPARENT);

        // Draw Icon
        int iconSize = 64;
        int iconX = (rcClient.right - iconSize) / 2;
        int iconY = 42;
        if (g_hAppIcon) {
            DrawIconEx(hdcMem, iconX, iconY, g_hAppIcon, iconSize, iconSize, 0, NULL, DI_NORMAL);
        }

        // Title
        SelectObject(hdcMem, g_hFontTitle);
        if (g_bKeyboardLocked) {
            SetTextColor(hdcMem, RGB(220, 38, 38)); // Red
            RECT rcTitle = { 30, 118, rcClient.right - 30, 155 };
            DrawTextW(hdcMem, L"Klavye Kilitlendi 🔒", -1, &rcTitle, DT_CENTER | DT_SINGLELINE | DT_NOPREFIX);
        } else {
            SetTextColor(hdcMem, RGB(15, 23, 42)); // Dark Slate
            RECT rcTitle = { 30, 118, rcClient.right - 30, 155 };
            DrawTextW(hdcMem, L"Temizliğe Hazır", -1, &rcTitle, DT_CENTER | DT_SINGLELINE | DT_NOPREFIX);
        }

        // Description
        SelectObject(hdcMem, g_hFontDesc);
        SetTextColor(hdcMem, RGB(71, 85, 105)); // Gray
        RECT rcDesc = { 40, 162, rcClient.right - 40, 240 };
        if (g_bKeyboardLocked) {
            const wchar_t *desc = L"Harfler, yön tuşları, ses, parlaklık ve kısayollar kilitlendi.\nKlavyenizi güvenle silebilirsiniz. Fareniz ve dokunmatik yüzey çalışmaktadır.";
            DrawTextW(hdcMem, desc, -1, &rcDesc, DT_CENTER | DT_WORDBREAK | DT_NOPREFIX);
        } else {
            const wchar_t *desc = L"Klavyenizi temizlemeden önce kilitleyin. Kilitlendiğinde ses ve arama dahil hiçbir tuş çalışmaz; fareniz çalışmaya devam eder.";
            DrawTextW(hdcMem, desc, -1, &rcDesc, DT_CENTER | DT_WORDBREAK | DT_NOPREFIX);
        }

        // Notice Label below Action Button
        SelectObject(hdcMem, g_hFontNotice);
        RECT rcNotice = { 30, 318, rcClient.right - 30, 345 };
        if (g_bKeyboardLocked) {
            SetTextColor(hdcMem, RGB(100, 116, 139));
            DrawTextW(hdcMem, L"İşiniz bittiğinde fare ile yukarıdaki butona tıklayarak kilidi açın.", -1, &rcNotice, DT_CENTER | DT_SINGLELINE | DT_NOPREFIX);
        } else {
            SetTextColor(hdcMem, RGB(22, 163, 74)); // Green
            DrawTextW(hdcMem, L"✅ Hazır. Görev çubuğu simgesinden de kontrol edebilirsiniz.", -1, &rcNotice, DT_CENTER | DT_SINGLELINE | DT_NOPREFIX);
        }

        // Copy double buffer to screen
        BitBlt(hdc, 0, 0, rcClient.right, rcClient.bottom, hdcMem, 0, 0, SRCCOPY);

        SelectObject(hdcMem, hbmOld);
        DeleteObject(hbmMem);
        DeleteDC(hdcMem);

        EndPaint(hWnd, &ps);
        return 0;
    }

    case WM_SYSCOMMAND: {
        // Minimize to system tray when minimized
        if ((wParam & 0xFFF0) == SC_MINIMIZE) {
            ShowWindow(hWnd, SW_HIDE);
            return 0;
        }
        return DefWindowProcW(hWnd, msg, wParam, lParam);
    }

    case WM_CLOSE: {
        // Closing window hides it to tray instead of quitting unexpectedly while locked
        if (g_bKeyboardLocked) {
            int ret = MessageBoxW(hWnd,
                L"Klavye şu an kilitli durumdadır.\nUygulamadan çıkmak klavyenin kilidini açacaktır. Devam etmek istiyor musunuz?",
                L"Uyarı - KeyboardCleanLock",
                MB_ICONQUESTION | MB_YESNO);
            if (ret != IDYES) {
                return 0;
            }
        }
        DestroyWindow(hWnd);
        return 0;
    }

    case WM_DESTROY: {
        UnlockKeyboard(hWnd);
        RemoveTrayIcon();

        if (g_hFontTitle) DeleteObject(g_hFontTitle);
        if (g_hFontDesc) DeleteObject(g_hFontDesc);
        if (g_hFontBtn) DeleteObject(g_hFontBtn);
        if (g_hFontNotice) DeleteObject(g_hFontNotice);

        PostQuitMessage(0);
        return 0;
    }

    default:
        return DefWindowProcW(hWnd, msg, wParam, lParam);
    }
}

int WINAPI wWinMain(HINSTANCE hInstance, HINSTANCE hPrevInstance, PWSTR pCmdLine, int nCmdShow) {
    g_hInstance = hInstance;

    // Single-instance check
    HANDLE hMutex = CreateMutexW(NULL, TRUE, g_szMutexName);
    if (GetLastError() == ERROR_ALREADY_EXISTS) {
        HWND hExisting = FindWindowW(g_szClassName, NULL);
        if (hExisting) {
            ShowWindow(hExisting, SW_RESTORE);
            SetForegroundWindow(hExisting);
        }
        if (hMutex) CloseHandle(hMutex);
        return 0;
    }

    // Initialize Common Controls
    INITCOMMONCONTROLSEX icex;
    icex.dwSize = sizeof(INITCOMMONCONTROLSEX);
    icex.dwICC = ICC_STANDARD_CLASSES;
    InitCommonControlsEx(&icex);

    // Load App Icon
    g_hAppIcon = LoadIconW(hInstance, MAKEINTRESOURCEW(IDI_APP_ICON));
    if (!g_hAppIcon) {
        g_hAppIcon = LoadIconW(NULL, IDI_APPLICATION);
    }

    // Register Window Class
    WNDCLASSEXW wcex = { 0 };
    wcex.cbSize = sizeof(WNDCLASSEXW);
    wcex.style = CS_HREDRAW | CS_VREDRAW;
    wcex.lpfnWndProc = WndProc;
    wcex.hInstance = hInstance;
    wcex.hIcon = g_hAppIcon;
    wcex.hCursor = LoadCursorW(NULL, IDC_ARROW);
    wcex.hbrBackground = (HBRUSH)(COLOR_WINDOW + 1);
    wcex.lpszClassName = g_szClassName;
    wcex.hIconSm = g_hAppIcon;

    if (!RegisterClassExW(&wcex)) {
        if (hMutex) CloseHandle(hMutex);
        return 1;
    }

    // Create Window
    int w = 520;
    int h = 400;
    int screenW = GetSystemMetrics(SM_CXSCREEN);
    int screenH = GetSystemMetrics(SM_CYSCREEN);
    int x = (screenW - w) / 2;
    int y = (screenH - h) / 2;

    DWORD style = WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU | WS_MINIMIZEBOX;
    HWND hWnd = CreateWindowW(
        g_szClassName,
        L"KeyboardCleanLock",
        style,
        x, y, w, h,
        NULL, NULL, hInstance, NULL);

    if (!hWnd) {
        if (hMutex) CloseHandle(hMutex);
        return 1;
    }

    ShowWindow(hWnd, nCmdShow);
    UpdateWindow(hWnd);

    // Message Loop
    MSG msg;
    while (GetMessageW(&msg, NULL, 0, 0)) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }

    if (hMutex) {
        ReleaseMutex(hMutex);
        CloseHandle(hMutex);
    }

    return (int)msg.wParam;
}
