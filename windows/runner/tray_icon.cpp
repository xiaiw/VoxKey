#include "tray_icon.h"

#include <dwmapi.h>
#include <shellapi.h>
#include <shobjidl.h>

#include <cwchar>
#include <string>

#include "resource.h"

namespace {

constexpr UINT kNotifyIconId = 1;
constexpr wchar_t kHostClassName[] = L"VoxKeyTrayHost";

HWND g_main_window = nullptr;
HWND g_host_window = nullptr;
HICON g_tray_icon = nullptr;
HICON g_thumb_icon = nullptr;
bool g_tray_added = false;
bool g_thumb_added = false;
UINT g_taskbar_created_message = 0;
ITaskbarList3* g_taskbar = nullptr;

// 原生界面文案语言（与 Dart 侧 I18n 保持一致）
std::wstring g_lang_code = L"zh_CN";

struct TrayTexts {
  const wchar_t* show_window;
  const wchar_t* exit_app;
  const wchar_t* tray_tip;
  const wchar_t* thumb_tip;
};

const TrayTexts& TextsFor(const std::wstring& code) {
  static const TrayTexts kZhCN = {L"显示主窗口", L"退出工具",
                                  L"VoxKey（右键退出工具）", L"退出工具"};
  static const TrayTexts kZhTW = {L"顯示主視窗", L"結束工具",
                                  L"VoxKey（右鍵結束工具）", L"結束工具"};
  static const TrayTexts kEn = {L"Show main window", L"Exit",
                                L"VoxKey (right-click to exit)", L"Exit"};
  static const TrayTexts kJa = {L"メイン画面を表示", L"ツールを終了",
                                L"VoxKey（右クリックで終了）", L"終了"};
  static const TrayTexts kKo = {L"기본 창 표시", L"도구 종료",
                                L"VoxKey (우클릭으로 종료)", L"종료"};
  if (code == L"zh_TW") return kZhTW;
  if (code == L"en") return kEn;
  if (code == L"ja") return kJa;
  if (code == L"ko") return kKo;
  return kZhCN;
}

// 直接使用 CLSID/IID 值，避免引入 initguid 造成符号重复定义
const GUID kClsidTaskbarList = {
    0x56FDF344, 0xFD6D, 0x11D0, {0x95, 0x8A, 0x00, 0x60, 0x97, 0xC9, 0xA0, 0x90}};
const GUID kIidTaskbarList3 = {
    0xEA1AFB91, 0x9E28, 0x4B86, {0x90, 0xE9, 0x9E, 0x9F, 0x8A, 0x5E, 0xEF, 0xAF}};

HICON LoadAppIcon(int size) {
  HMODULE module = ::GetModuleHandleW(nullptr);
  HICON icon = static_cast<HICON>(::LoadImageW(
      module, MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON, size, size,
      LR_DEFAULTCOLOR));
  if (icon == nullptr) {
    icon = static_cast<HICON>(
        ::LoadImageW(module, MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON, 0, 0,
                     LR_DEFAULTSIZE | LR_DEFAULTCOLOR));
  }
  return icon;
}

int SmallIconSize() {
  const int size = ::GetSystemMetrics(SM_CXSMICON);
  return size > 0 ? size : 16;
}

void AddThumbButtons() {
  if (g_taskbar == nullptr || g_thumb_added || !::IsWindow(g_main_window)) {
    return;
  }
  if (g_thumb_icon == nullptr) {
    g_thumb_icon = LoadAppIcon(32);
  }

  THUMBBUTTON button = {};
  button.dwMask = THB_ICON | THB_TOOLTIP | THB_FLAGS;
  button.iId = kThumbButtonExit;
  button.iBitmap = 0;
  button.hIcon = g_thumb_icon;
  button.dwFlags = THBF_ENABLED;
  ::wcsncpy_s(button.szTip, TextsFor(g_lang_code).thumb_tip, _TRUNCATE);

  if (SUCCEEDED(g_taskbar->ThumbBarAddButtons(g_main_window, 1, &button))) {
    g_thumb_added = true;
  }
}

void EnsureTaskbar() {
  if (g_taskbar == nullptr) {
    ITaskbarList3* taskbar = nullptr;
    HRESULT hr = ::CoCreateInstance(
        kClsidTaskbarList, nullptr, CLSCTX_INPROC_SERVER, kIidTaskbarList3,
        reinterpret_cast<void**>(&taskbar));
    if (FAILED(hr) || taskbar == nullptr) {
      return;
    }
    taskbar->HrInit();
    g_taskbar = taskbar;
  }
  AddThumbButtons();
}

void AddTrayIcon() {
  if (g_tray_added || g_host_window == nullptr) {
    return;
  }
  if (g_tray_icon == nullptr) {
    g_tray_icon = LoadAppIcon(SmallIconSize());
  }

  NOTIFYICONDATAW data = {};
  data.cbSize = sizeof(data);
  data.hWnd = g_host_window;
  data.uID = kNotifyIconId;
  data.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP | NIF_SHOWTIP;
  data.uCallbackMessage = kTrayCallbackMessage;
  data.hIcon = g_tray_icon;
  ::wcsncpy_s(data.szTip, TextsFor(g_lang_code).tray_tip, _TRUNCATE);

  if (!::Shell_NotifyIconW(NIM_ADD, &data)) {
    return;
  }
  data.uVersion = NOTIFYICON_VERSION_4;
  ::Shell_NotifyIconW(NIM_SETVERSION, &data);
  g_tray_added = true;
}

void RemoveTrayIcon() {
  if (!g_tray_added || g_host_window == nullptr) {
    return;
  }
  NOTIFYICONDATAW data = {};
  data.cbSize = sizeof(data);
  data.hWnd = g_host_window;
  data.uID = kNotifyIconId;
  ::Shell_NotifyIconW(NIM_DELETE, &data);
  g_tray_added = false;
}

// 语言切换后同步托盘提示与任务栏缩略图按钮文案
void ApplyLanguageTexts() {
  const TrayTexts& texts = TextsFor(g_lang_code);
  if (g_tray_added && g_host_window != nullptr) {
    NOTIFYICONDATAW data = {};
    data.cbSize = sizeof(data);
    data.hWnd = g_host_window;
    data.uID = kNotifyIconId;
    data.uFlags = NIF_TIP | NIF_SHOWTIP;
    ::wcsncpy_s(data.szTip, texts.tray_tip, _TRUNCATE);
    ::Shell_NotifyIconW(NIM_MODIFY, &data);
  }
  if (g_thumb_added && g_taskbar != nullptr && ::IsWindow(g_main_window)) {
    THUMBBUTTON button = {};
    button.dwMask = THB_TOOLTIP;
    button.iId = kThumbButtonExit;
    ::wcsncpy_s(button.szTip, texts.thumb_tip, _TRUNCATE);
    g_taskbar->ThumbBarUpdateButtons(g_main_window, 1, &button);
  }
}

void ShowTrayMenu() {
  HMENU menu = ::CreatePopupMenu();
  if (menu == nullptr) {
    return;
  }
  const TrayTexts& texts = TextsFor(g_lang_code);
  ::AppendMenuW(menu, MF_STRING, kCmdShowMainWindow, texts.show_window);
  ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenuW(menu, MF_STRING, kCmdExitApp, texts.exit_app);

  // 用隐藏宿主窗口做 owner，避开「SetForegroundWindow 会还原最小化窗口」
  ::SetForegroundWindow(g_host_window);
  POINT cursor = {};
  ::GetCursorPos(&cursor);
  ::TrackPopupMenu(menu, TPM_RIGHTBUTTON | TPM_BOTTOMALIGN, cursor.x, cursor.y,
                   0, g_host_window, nullptr);
  ::DestroyMenu(menu);
  // 微软文档建议：菜单关闭后投递 WM_NULL，避免菜单残留
  ::PostMessageW(g_host_window, WM_NULL, 0, 0);
}

LRESULT CALLBACK HostWndProc(HWND hwnd, UINT message, WPARAM wparam,
                             LPARAM lparam) {
  if (g_taskbar_created_message != 0 && message == g_taskbar_created_message) {
    // 资源管理器重启后托盘与缩略图按钮都会丢失，需要重新注册
    g_tray_added = false;
    AddTrayIcon();
    g_taskbar = nullptr;
    g_thumb_added = false;
    EnsureTaskbar();
    return 0;
  }

  switch (message) {
    case kTrayCallbackMessage: {
      const UINT event = LOWORD(lparam);
      if (event == WM_LBUTTONDBLCLK || event == NIN_SELECT ||
          event == NIN_KEYSELECT) {
        RestoreMainWindow();
        return 0;
      }
      if (event == WM_RBUTTONUP || event == WM_CONTEXTMENU) {
        ShowTrayMenu();
        return 0;
      }
      return 0;
    }
    case WM_COMMAND: {
      const UINT command = LOWORD(wparam);
      if (command == kCmdShowMainWindow) {
        RestoreMainWindow();
        return 0;
      }
      if (command == kCmdExitApp) {
        RequestAppExit();
        return 0;
      }
      return 0;
    }
    case WM_CLOSE:
      // 宿主窗口不参与关闭流程
      return 0;
    default:
      break;
  }
  return ::DefWindowProcW(hwnd, message, wparam, lparam);
}

bool CreateHostWindow() {
  if (::IsWindow(g_host_window)) {
    return true;
  }

  WNDCLASSEXW window_class = {};
  window_class.cbSize = sizeof(window_class);
  window_class.lpfnWndProc = HostWndProc;
  window_class.hInstance = ::GetModuleHandleW(nullptr);
  window_class.lpszClassName = kHostClassName;
  // 已注册时返回 0 且 GetLastError 为 ERROR_CLASS_ALREADY_EXISTS，忽略即可
  ::RegisterClassExW(&window_class);

  g_host_window = ::CreateWindowExW(
      WS_EX_TOOLWINDOW, kHostClassName, L"VoxKeyTrayHost", WS_POPUP, 0, 0, 0, 0,
      nullptr, nullptr, ::GetModuleHandleW(nullptr), nullptr);
  return ::IsWindow(g_host_window) != FALSE;
}

}  // namespace

void SetTrayUiLanguage(const std::wstring& code) {
  g_lang_code = code;
  ApplyLanguageTexts();
}

bool InitializeTrayIcon(HWND main_window) {
  g_main_window = main_window;
  if (g_taskbar_created_message == 0) {
    g_taskbar_created_message = ::RegisterWindowMessageW(L"TaskbarCreated");
  }
  if (!CreateHostWindow()) {
    return false;
  }
  AddTrayIcon();
  EnsureTaskbar();
  return true;
}

void DestroyTrayIcon() {
  RemoveTrayIcon();

  if (g_taskbar != nullptr && g_thumb_added && ::IsWindow(g_main_window)) {
    THUMBBUTTON button = {};
    button.dwMask = THB_FLAGS;
    button.iId = kThumbButtonExit;
    g_taskbar->ThumbBarUpdateButtons(g_main_window, 1, &button);
    g_thumb_added = false;
  }
  if (g_taskbar != nullptr) {
    g_taskbar->Release();
    g_taskbar = nullptr;
  }

  if (g_tray_icon != nullptr) {
    ::DestroyIcon(g_tray_icon);
    g_tray_icon = nullptr;
  }
  if (g_thumb_icon != nullptr) {
    ::DestroyIcon(g_thumb_icon);
    g_thumb_icon = nullptr;
  }
  if (::IsWindow(g_host_window)) {
    ::DestroyWindow(g_host_window);
  }
  g_host_window = nullptr;
  g_main_window = nullptr;
}

void RestoreMainWindow() {
  if (!::IsWindow(g_main_window)) {
    return;
  }
  if (::IsIconic(g_main_window)) {
    ::ShowWindow(g_main_window, SW_RESTORE);
  } else {
    ::ShowWindow(g_main_window, SW_SHOW);
  }
  ::SetForegroundWindow(g_main_window);
}

void RequestAppExit() {
  RemoveTrayIcon();
  if (::IsWindow(g_main_window)) {
    // 直接销毁，绕过被改写为「最小化」的 WM_CLOSE
    ::DestroyWindow(g_main_window);
  } else {
    ::PostQuitMessage(0);
  }
}
