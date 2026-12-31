#include "overlay_window.h"

#include <algorithm>
#include <string>
#include <vector>

namespace {

constexpr wchar_t kOverlayClass[] = L"VoxKeySwitchOverlay";
constexpr UINT_PTR kTimerHold = 0x51;
constexpr UINT_PTR kTimerFade = 0x52;
constexpr int kHoldMs = 1500;
constexpr int kFadeStepMs = 16;
constexpr int kFadeAlphaStep = 24;
constexpr BYTE kFullAlpha = 246;

// 浅色卡片配色（RGB）
constexpr COLORREF kCardBg = RGB(250, 251, 253);
constexpr COLORREF kCardBorder = RGB(219, 223, 233);
constexpr COLORREF kAccentBar = RGB(10, 132, 255);
constexpr COLORREF kTextPrimary = RGB(22, 26, 36);
constexpr COLORREF kTextSecondary = RGB(96, 103, 118);
constexpr COLORREF kTextNote = RGB(10, 132, 255);

struct OverlayState {
  HWND hwnd = nullptr;
  std::wstring primary;
  std::wstring secondary;
  std::wstring note;
  int width = 0;
  int height = 0;
  int card_width = 0;
  int card_height = 0;
  int shadow = 6;
  int pad = 18;
  int radius = 16;
  int dpi = 96;
  BYTE alpha = kFullAlpha;
  HFONT font_title = nullptr;
  HFONT font_body = nullptr;
  HFONT font_note = nullptr;
  HBRUSH brush_bg = nullptr;
  HBRUSH brush_border = nullptr;
  HBRUSH brush_accent = nullptr;
};

OverlayState g_overlay;

typedef UINT(WINAPI* GetDpiForWindowFn)(HWND);

int WindowDpi(HWND hwnd) {
  static GetDpiForWindowFn get_dpi = nullptr;
  static bool resolved = false;
  if (!resolved) {
    resolved = true;
    HMODULE user32 = ::GetModuleHandleW(L"user32.dll");
    if (user32 != nullptr) {
      get_dpi = reinterpret_cast<GetDpiForWindowFn>(
          ::GetProcAddress(user32, "GetDpiForWindow"));
    }
  }
  if (get_dpi != nullptr && hwnd != nullptr) {
    const UINT dpi = get_dpi(hwnd);
    if (dpi >= 72 && dpi <= 480) {
      return static_cast<int>(dpi);
    }
  }
  HDC dc = ::GetDC(nullptr);
  int dpi = 96;
  if (dc != nullptr) {
    dpi = ::GetDeviceCaps(dc, LOGPIXELSX);
    ::ReleaseDC(nullptr, dc);
  }
  return dpi > 0 ? dpi : 96;
}

int ScaleDpi(int value, int dpi) {
  return ::MulDiv(value, dpi, 96);
}

void DestroyFonts() {
  if (g_overlay.font_title != nullptr) {
    ::DeleteObject(g_overlay.font_title);
    g_overlay.font_title = nullptr;
  }
  if (g_overlay.font_body != nullptr) {
    ::DeleteObject(g_overlay.font_body);
    g_overlay.font_body = nullptr;
  }
  if (g_overlay.font_note != nullptr) {
    ::DeleteObject(g_overlay.font_note);
    g_overlay.font_note = nullptr;
  }
}

void EnsureFonts(int dpi) {
  if (g_overlay.font_title != nullptr && g_overlay.dpi == dpi) {
    return;
  }
  DestroyFonts();
  g_overlay.dpi = dpi;
  LOGFONTW lf = {};
  lf.lfCharSet = DEFAULT_CHARSET;
  lf.lfQuality = CLEARTYPE_QUALITY;
  lf.lfFaceName[0] = L'\0';
  ::wcscpy_s(lf.lfFaceName, LF_FACESIZE, L"Microsoft YaHei UI");

  lf.lfHeight = -ScaleDpi(16, dpi);
  lf.lfWeight = FW_SEMIBOLD;
  g_overlay.font_title = ::CreateFontIndirectW(&lf);

  lf.lfHeight = -ScaleDpi(12, dpi);
  lf.lfWeight = FW_NORMAL;
  g_overlay.font_body = ::CreateFontIndirectW(&lf);

  lf.lfHeight = -ScaleDpi(12, dpi);
  lf.lfWeight = FW_MEDIUM;
  g_overlay.font_note = ::CreateFontIndirectW(&lf);
}

void EnsureBrushes() {
  if (g_overlay.brush_bg == nullptr) {
    g_overlay.brush_bg = ::CreateSolidBrush(kCardBg);
  }
  if (g_overlay.brush_border == nullptr) {
    g_overlay.brush_border = ::CreateSolidBrush(kCardBorder);
  }
  if (g_overlay.brush_accent == nullptr) {
    g_overlay.brush_accent = ::CreateSolidBrush(kAccentBar);
  }
}

SIZE MeasureLine(HDC dc, HFONT font, const std::wstring& text) {
  SIZE size = {};
  if (text.empty()) {
    return size;
  }
  HGDIOBJ old = ::SelectObject(dc, font);
  ::GetTextExtentPoint32W(dc, text.c_str(),
                          static_cast<int>(text.size()), &size);
  ::SelectObject(dc, old);
  return size;
}

// 依据文本计算浮窗尺寸（调用后 g_overlay.width/height 可用）
void ComputeLayout() {
  const int dpi = g_overlay.dpi;
  EnsureFonts(dpi);
  g_overlay.pad = ScaleDpi(18, dpi);
  g_overlay.radius = ScaleDpi(16, dpi);

  HDC dc = ::GetDC(g_overlay.hwnd);
  int max_text_width = ScaleDpi(210, dpi);
  int total_height = 0;
  const int line_gap = ScaleDpi(5, dpi);

  int line_count = 0;
  if (!g_overlay.primary.empty()) {
    const SIZE s = MeasureLine(dc, g_overlay.font_title, g_overlay.primary);
    max_text_width = std::max<int>(max_text_width, s.cx);
    total_height += s.cy;
    line_count++;
  }
  if (!g_overlay.secondary.empty()) {
    const SIZE s = MeasureLine(dc, g_overlay.font_body, g_overlay.secondary);
    max_text_width = std::max<int>(max_text_width, s.cx);
    total_height += s.cy;
    line_count++;
  }
  if (!g_overlay.note.empty()) {
    const SIZE s = MeasureLine(dc, g_overlay.font_note, g_overlay.note);
    max_text_width = std::max<int>(max_text_width, s.cx);
    total_height += s.cy;
    line_count++;
  }
  ::ReleaseDC(g_overlay.hwnd, dc);

  if (line_count > 1) {
    total_height += line_gap * (line_count - 1);
  }

  const int accent_width = ScaleDpi(4, dpi);
  const int accent_gap = ScaleDpi(12, dpi);
  int card_width =
      max_text_width + g_overlay.pad * 2 + accent_width + accent_gap;
  card_width = std::min<int>(card_width, ScaleDpi(760, dpi));
  const int card_height = total_height + g_overlay.pad * 2;

  g_overlay.shadow = ScaleDpi(6, dpi);
  g_overlay.card_width = card_width;
  g_overlay.card_height = card_height;
  g_overlay.width = card_width + g_overlay.shadow * 2;
  g_overlay.height = card_height + g_overlay.shadow * 2;
}

void PaintOverlay(HWND hwnd) {
  PAINTSTRUCT ps = {};
  HDC dc = ::BeginPaint(hwnd, &ps);
  if (dc == nullptr) {
    return;
  }
  const int dpi = g_overlay.dpi > 0 ? g_overlay.dpi : 96;
  EnsureFonts(dpi);
  EnsureBrushes();

  RECT full = {0, 0, g_overlay.width, g_overlay.height};
  ::FillRect(dc, &full, g_overlay.brush_bg);

  const int shadow = g_overlay.shadow;
  const int ox = shadow;
  const int oy = shadow;
  const int card_right = ox + g_overlay.card_width;
  const int card_bottom = oy + g_overlay.card_height;

  // 轻微阴影：由外到内多层浅灰圆角轮廓叠加，形成柔和投影
  for (int d = 1; d <= shadow; ++d) {
    const double f = shadow <= 1 ? 1.0 : static_cast<double>(d) / shadow;
    const int shade = static_cast<int>(241 - 32 * f);
    HBRUSH sb = ::CreateSolidBrush(RGB(shade, shade + 2, shade + 7));
    HGDIOBJ ob = ::SelectObject(dc, sb);
    HGDIOBJ op = ::SelectObject(dc, ::GetStockObject(NULL_PEN));
    ::RoundRect(dc, d - 1, d - 1, g_overlay.width - (d - 1),
                g_overlay.height - (d - 1), g_overlay.radius + shadow,
                g_overlay.radius + shadow);
    ::SelectObject(dc, op);
    ::SelectObject(dc, ob);
    ::DeleteObject(sb);
  }

  // 卡片主体（浅色圆角）
  {
    HGDIOBJ ob = ::SelectObject(dc, g_overlay.brush_bg);
    HGDIOBJ op = ::SelectObject(dc, ::GetStockObject(NULL_PEN));
    ::RoundRect(dc, ox, oy, card_right, card_bottom, g_overlay.radius,
                g_overlay.radius);
    ::SelectObject(dc, op);
    ::SelectObject(dc, ob);
  }

  // 左侧强调条（圆角胶囊感）
  const int accent_width = ScaleDpi(4, dpi);
  const int accent_inset_y = ScaleDpi(14, dpi);
  RECT accent = {ox + g_overlay.pad, oy + accent_inset_y,
                 ox + g_overlay.pad + accent_width,
                 card_bottom - accent_inset_y};
  HBRUSH bar = g_overlay.brush_accent;
  ::FillRect(dc, &accent, bar);

  ::SetBkMode(dc, TRANSPARENT);

  const int text_left =
      ox + g_overlay.pad + accent_width + ScaleDpi(12, dpi);
  const int text_right = card_right - g_overlay.pad;
  const int line_gap = ScaleDpi(5, dpi);

  int top = oy + g_overlay.pad;
  const UINT flags = DT_LEFT | DT_TOP | DT_SINGLELINE | DT_NOPREFIX |
                     DT_END_ELLIPSIS;

  auto draw_line = [&](HFONT font, const std::wstring& text,
                       COLORREF color) {
    if (text.empty()) {
      return;
    }
    HGDIOBJ old_font = ::SelectObject(dc, font);
    ::SetTextColor(dc, color);
    RECT box = {text_left, top, text_right, top + ScaleDpi(26, dpi)};
    ::DrawTextW(dc, text.c_str(), static_cast<int>(text.size()), &box, flags);
    SIZE sz = {};
    ::GetTextExtentPoint32W(dc, text.c_str(), static_cast<int>(text.size()),
                            &sz);
    ::SelectObject(dc, old_font);
    top += sz.cy + line_gap;
  };

  draw_line(g_overlay.font_title, g_overlay.primary, kTextPrimary);
  draw_line(g_overlay.font_body, g_overlay.secondary, kTextSecondary);
  draw_line(g_overlay.font_note, g_overlay.note, kTextNote);

  // 细边框（贴在圆角区域内侧）
  HPEN pen = ::CreatePen(PS_SOLID, 1, kCardBorder);
  HGDIOBJ old_pen = ::SelectObject(dc, pen);
  HGDIOBJ old_brush = ::SelectObject(dc, ::GetStockObject(NULL_BRUSH));
  ::RoundRect(dc, ox, oy, card_right, card_bottom,
              g_overlay.radius, g_overlay.radius);
  ::SelectObject(dc, old_brush);
  ::SelectObject(dc, old_pen);
  ::DeleteObject(pen);

  ::EndPaint(hwnd, &ps);
}

void Reposition(HWND hwnd) {
  // 屏幕「水平居中、垂直靠下」：取主显示器工作区，纵向 72% 处
  POINT cursor = {0, 0};
  ::GetCursorPos(&cursor);
  HMONITOR monitor = ::MonitorFromPoint(cursor, MONITOR_DEFAULTTOPRIMARY);
  MONITORINFO info = {};
  info.cbSize = sizeof(info);
  if (!::GetMonitorInfoW(monitor, &info)) {
    info.rcWork = {0, 0, ::GetSystemMetrics(SM_CXSCREEN),
                   ::GetSystemMetrics(SM_CYSCREEN)};
  }
  const RECT& work = info.rcWork;
  const int work_height = work.bottom - work.top;
  const int x = work.left + ((work.right - work.left) - g_overlay.width) / 2;
  int y = work.top + static_cast<int>(work_height * 0.72) - g_overlay.height / 2;
  y = std::max<int>(work.top + ScaleDpi(8, g_overlay.dpi),
                    std::min<int>(y, work.bottom - g_overlay.height -
                                          ScaleDpi(8, g_overlay.dpi)));

  ::SetWindowPos(hwnd, HWND_TOPMOST, x, y, g_overlay.width, g_overlay.height,
                 SWP_NOACTIVATE | SWP_NOOWNERZORDER);

  HRGN region = ::CreateRoundRectRgn(
      0, 0, g_overlay.width + 1, g_overlay.height + 1,
      g_overlay.radius + g_overlay.shadow * 2,
      g_overlay.radius + g_overlay.shadow * 2);
  if (region != nullptr) {
    ::SetWindowRgn(hwnd, region, TRUE);
    // 区域所有权交给系统，无需 DeleteObject
  }
}

LRESULT CALLBACK OverlayProc(HWND hwnd, UINT message, WPARAM wparam,
                             LPARAM lparam) {
  switch (message) {
    case WM_PAINT:
      PaintOverlay(hwnd);
      return 0;
    case WM_ERASEBKGND:
      return 1;
    case WM_NCHITTEST:
      // 不拦截鼠标，点击穿透到下层窗口
      return HTTRANSPARENT;
    case WM_MOUSEACTIVATE:
      return MA_NOACTIVATE;
    case WM_TIMER:
      if (wparam == kTimerHold) {
        ::KillTimer(hwnd, kTimerHold);
        g_overlay.alpha = kFullAlpha;
        ::SetLayeredWindowAttributes(hwnd, 0, g_overlay.alpha, LWA_ALPHA);
        ::SetTimer(hwnd, kTimerFade, kFadeStepMs, nullptr);
        return 0;
      }
      if (wparam == kTimerFade) {
        const int next = static_cast<int>(g_overlay.alpha) - kFadeAlphaStep;
        if (next <= 0) {
          ::KillTimer(hwnd, kTimerFade);
          g_overlay.alpha = 0;
          ::ShowWindow(hwnd, SW_HIDE);
        } else {
          g_overlay.alpha = static_cast<BYTE>(next);
          ::SetLayeredWindowAttributes(hwnd, 0, g_overlay.alpha, LWA_ALPHA);
        }
        return 0;
      }
      break;
    case WM_DESTROY:
      ::KillTimer(hwnd, kTimerHold);
      ::KillTimer(hwnd, kTimerFade);
      g_overlay.hwnd = nullptr;
      return 0;
    default:
      break;
  }
  return ::DefWindowProcW(hwnd, message, wparam, lparam);
}

bool EnsureOverlayWindow() {
  if (g_overlay.hwnd != nullptr) {
    return true;
  }
  static bool class_ready = false;
  if (!class_ready) {
    WNDCLASSEXW wc = {};
    wc.cbSize = sizeof(wc);
    wc.style = CS_HREDRAW | CS_VREDRAW;
    wc.lpfnWndProc = OverlayProc;
    wc.hInstance = ::GetModuleHandleW(nullptr);
    wc.hCursor = ::LoadCursorW(nullptr, IDC_ARROW);
    wc.lpszClassName = kOverlayClass;
    if (::RegisterClassExW(&wc) == 0) {
      const DWORD err = ::GetLastError();
      if (err != ERROR_CLASS_ALREADY_EXISTS) {
        return false;
      }
    }
    class_ready = true;
  }

  HWND hwnd = ::CreateWindowExW(
      WS_EX_LAYERED | WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE |
          WS_EX_TRANSPARENT,
      kOverlayClass, L"", WS_POPUP, 0, 0, 10, 10, nullptr, nullptr,
      ::GetModuleHandleW(nullptr), nullptr);
  if (hwnd == nullptr) {
    return false;
  }
  g_overlay.hwnd = hwnd;
  ::SetLayeredWindowAttributes(hwnd, 0, kFullAlpha, LWA_ALPHA);
  return true;
}

}  // namespace

void ShowSwitchOverlay(HWND owner, const std::wstring& primary,
                       const std::wstring& secondary,
                       const std::wstring& note) {
  (void)owner;
  if (primary.empty() && secondary.empty() && note.empty()) {
    return;
  }
  if (!EnsureOverlayWindow()) {
    return;
  }
  g_overlay.primary = primary;
  g_overlay.secondary = secondary;
  g_overlay.note = note;

  // 尺寸依赖 DPI：窗口已创建，可拿到所在显示器 DPI
  g_overlay.dpi = WindowDpi(g_overlay.hwnd);
  ComputeLayout();
  Reposition(g_overlay.hwnd);

  ::KillTimer(g_overlay.hwnd, kTimerHold);
  ::KillTimer(g_overlay.hwnd, kTimerFade);
  g_overlay.alpha = kFullAlpha;
  ::SetLayeredWindowAttributes(g_overlay.hwnd, 0, g_overlay.alpha, LWA_ALPHA);

  ::InvalidateRect(g_overlay.hwnd, nullptr, TRUE);
  ::UpdateWindow(g_overlay.hwnd);
  ::ShowWindow(g_overlay.hwnd, SW_SHOWNOACTIVATE);
  ::SetWindowPos(g_overlay.hwnd, HWND_TOPMOST, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW);
  ::SetTimer(g_overlay.hwnd, kTimerHold, kHoldMs, nullptr);
}

void DestroySwitchOverlay() {
  if (g_overlay.hwnd != nullptr) {
    ::DestroyWindow(g_overlay.hwnd);
    g_overlay.hwnd = nullptr;
  }
  DestroyFonts();
  if (g_overlay.brush_bg != nullptr) {
    ::DeleteObject(g_overlay.brush_bg);
    g_overlay.brush_bg = nullptr;
  }
  if (g_overlay.brush_border != nullptr) {
    ::DeleteObject(g_overlay.brush_border);
    g_overlay.brush_border = nullptr;
  }
  if (g_overlay.brush_accent != nullptr) {
    ::DeleteObject(g_overlay.brush_accent);
    g_overlay.brush_accent = nullptr;
  }
}
