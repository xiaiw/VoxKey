#include "process_info.h"

#include <shellapi.h>
#include <tlhelp32.h>

#include <algorithm>
#include <cwctype>
#include <string>
#include <vector>

namespace {

std::wstring ToLower(const std::wstring& value) {
  std::wstring result = value;
  std::transform(result.begin(), result.end(), result.begin(),
                 [](wchar_t c) { return static_cast<wchar_t>(::towlower(c)); });
  return result;
}

// 从 1bpp 掩码推导 alpha 通道：掩码位为 1 表示透明
void ApplyMaskAlpha(HBITMAP mask, int width, int height,
                    std::vector<uint8_t>* pixels) {
  if (mask == nullptr || pixels == nullptr || width <= 0 || height <= 0) {
    return;
  }
  const size_t stride = ((static_cast<size_t>(width) + 31) / 32) * 4;
  std::vector<uint8_t> bits(stride * static_cast<size_t>(height), 0);

  BITMAPINFO info = {};
  info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  info.bmiHeader.biWidth = width;
  info.bmiHeader.biHeight = -height;
  info.bmiHeader.biPlanes = 1;
  info.bmiHeader.biBitCount = 1;
  info.bmiHeader.biCompression = BI_RGB;

  HDC dc = ::GetDC(nullptr);
  const int copied = ::GetDIBits(dc, mask, 0, static_cast<UINT>(height),
                                 bits.data(), &info, DIB_RGB_COLORS);
  ::ReleaseDC(nullptr, dc);
  if (copied != height) {
    return;
  }

  for (int y = 0; y < height; ++y) {
    for (int x = 0; x < width; ++x) {
      const size_t byte_index = static_cast<size_t>(y) * stride +
                                static_cast<size_t>(x) / 8;
      const int bit = (bits[byte_index] >> (7 - (x % 8))) & 1;
      const size_t offset =
          (static_cast<size_t>(y) * static_cast<size_t>(width) +
           static_cast<size_t>(x)) *
          4;
      if (offset + 3 >= pixels->size()) {
        continue;
      }
      (*pixels)[offset + 3] = (bit != 0) ? 0 : 255;
    }
  }
}

bool IconToBgra(HICON icon, std::vector<uint8_t>* out_pixels, int* out_width,
                int* out_height) {
  if (icon == nullptr || out_pixels == nullptr) {
    return false;
  }

  ICONINFO icon_info = {};
  if (!::GetIconInfo(icon, &icon_info)) {
    return false;
  }

  bool ok = false;
  BITMAP bitmap = {};
  if (icon_info.hbmColor != nullptr &&
      ::GetObjectW(icon_info.hbmColor, sizeof(bitmap), &bitmap) ==
          static_cast<int>(sizeof(bitmap))) {
    const int width = static_cast<int>(bitmap.bmWidth);
    const int height = static_cast<int>(bitmap.bmHeight);
    if (width > 0 && height > 0 && width <= 512 && height <= 512) {
      BITMAPINFO info = {};
      info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
      info.bmiHeader.biWidth = width;
      info.bmiHeader.biHeight = -height;  // 负值表示自上而下
      info.bmiHeader.biPlanes = 1;
      info.bmiHeader.biBitCount = 32;
      info.bmiHeader.biCompression = BI_RGB;

      std::vector<uint8_t> pixels(
          static_cast<size_t>(width) * static_cast<size_t>(height) * 4, 0);
      HDC dc = ::GetDC(nullptr);
      const int copied = ::GetDIBits(dc, icon_info.hbmColor, 0,
                                     static_cast<UINT>(height), pixels.data(),
                                     &info, DIB_RGB_COLORS);
      ::ReleaseDC(nullptr, dc);

      if (copied == height) {
        bool has_alpha = false;
        for (size_t i = 3; i < pixels.size(); i += 4) {
          if (pixels[i] != 0) {
            has_alpha = true;
            break;
          }
        }
        if (!has_alpha) {
          ApplyMaskAlpha(icon_info.hbmMask, width, height, &pixels);
        }
        out_pixels->swap(pixels);
        if (out_width != nullptr) {
          *out_width = width;
        }
        if (out_height != nullptr) {
          *out_height = height;
        }
        ok = true;
      }
    }
  }

  if (icon_info.hbmColor != nullptr) {
    ::DeleteObject(icon_info.hbmColor);
  }
  if (icon_info.hbmMask != nullptr) {
    ::DeleteObject(icon_info.hbmMask);
  }
  return ok;
}

// 取进程的可执行文件名（小写比较用，不含路径）
std::wstring ProcessBaseName(DWORD pid) {
  if (pid == 0) {
    return std::wstring();
  }
  std::wstring path(MAX_PATH, L'\0');
  HANDLE handle = ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
  if (handle == nullptr) {
    return std::wstring();
  }
  DWORD size = static_cast<DWORD>(path.size());
  if (!::QueryFullProcessImageNameW(handle, 0, &path[0], &size)) {
    size = 0;
  }
  ::CloseHandle(handle);
  path.resize(size);
  const size_t slash = path.find_last_of(L"\\/");
  if (slash != std::wstring::npos) {
    path = path.substr(slash + 1);
  }
  return path;
}

struct WindowSearch {
  DWORD pid = 0;
  std::wstring process_name;  // 小写，不含路径
  HWND found = nullptr;
  int best_score = 0;
  long long best_area = -1;
};

// 挑选「程序主窗口」：优先同 pid，其次同名 exe（浏览器/Electron 的窗口常在别的子进程里），
// 再按窗口面积取最大，避免选中隐藏的辅助窗口。
BOOL CALLBACK EnumWindowsForPid(HWND hwnd, LPARAM lparam) {
  auto* search = reinterpret_cast<WindowSearch*>(lparam);
  if (!::IsWindowVisible(hwnd)) {
    return TRUE;
  }
  if (::GetWindow(hwnd, GW_OWNER) != nullptr) {
    return TRUE;  // 跳过被拥有的辅助窗口
  }
  const LONG ex_style = ::GetWindowLongW(hwnd, GWL_EXSTYLE);
  if ((ex_style & WS_EX_TOOLWINDOW) != 0) {
    return TRUE;  // 工具窗不是切换目标
  }
  wchar_t title[256] = {0};
  if (::GetWindowTextW(hwnd, title, 256) <= 0) {
    return TRUE;  // 无标题的窗口不作为切换目标
  }

  DWORD pid = 0;
  ::GetWindowThreadProcessId(hwnd, &pid);
  int score = 0;
  if (search->pid != 0 && pid == search->pid) {
    score = 2;
  } else if (!search->process_name.empty() &&
             ToLower(ProcessBaseName(pid)) == search->process_name) {
    score = 1;
  }
  if (score == 0) {
    return TRUE;
  }

  long long area = 0;
  RECT rect = {};
  if (::GetWindowRect(hwnd, &rect)) {
    area = static_cast<long long>(rect.right - rect.left) *
           static_cast<long long>(rect.bottom - rect.top);
  }
  if (score > search->best_score ||
      (score == search->best_score && area > search->best_area)) {
    search->best_score = score;
    search->best_area = area;
    search->found = hwnd;
  }
  return TRUE;
}

// 用「挂到前台线程 + SetForegroundWindow」的常规组合把窗口顶到前台
bool ForceForeground(HWND target) {
  if (target == nullptr) {
    return false;
  }
  const HWND foreground = ::GetForegroundWindow();
  if (foreground == target) {
    return true;
  }

  const DWORD current_thread = ::GetCurrentThreadId();
  const DWORD foreground_thread =
      (foreground != nullptr) ? ::GetWindowThreadProcessId(foreground, nullptr)
                              : 0;
  const DWORD target_thread = ::GetWindowThreadProcessId(target, nullptr);

  if (foreground_thread != 0 && foreground_thread != current_thread) {
    ::AttachThreadInput(current_thread, foreground_thread, TRUE);
  }
  if (target_thread != 0 && target_thread != current_thread) {
    ::AttachThreadInput(current_thread, target_thread, TRUE);
  }

  ::SetForegroundWindow(target);
  ::BringWindowToTop(target);
  ::SetActiveWindow(target);
  ::SetWindowPos(target, HWND_TOP, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);

  if (target_thread != 0 && target_thread != current_thread) {
    ::AttachThreadInput(current_thread, target_thread, FALSE);
  }
  if (foreground_thread != 0 && foreground_thread != current_thread) {
    ::AttachThreadInput(current_thread, foreground_thread, FALSE);
  }
  return ::GetForegroundWindow() == target;
}

// 抬一下 Alt 键，解除系统的前台锁定
void AltNudge() {
  ::keybd_event(VK_MENU, 0, 0, 0);
  ::keybd_event(VK_MENU, 0, KEYEVENTF_KEYUP, 0);
}

// SwitchToThisWindow 不在头文件里，动态取地址，作为最后一道兜底
void SwitchToWindow(HWND target) {
  using SwitchFn = void(WINAPI*)(HWND, BOOL);
  HMODULE user32 = ::GetModuleHandleW(L"user32.dll");
  if (user32 == nullptr) {
    return;
  }
  auto fn = reinterpret_cast<SwitchFn>(
      reinterpret_cast<void*>(::GetProcAddress(user32, "SwitchToThisWindow")));
  if (fn != nullptr) {
    fn(target, TRUE);
  }
}


}  // namespace

DWORD FindPidByProcessName(const std::wstring& process_name) {
  if (process_name.empty()) {
    return 0;
  }
  const std::wstring target = ToLower(process_name);
  const HANDLE snapshot = ::CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
  if (snapshot == INVALID_HANDLE_VALUE) {
    return 0;
  }
  DWORD result = 0;
  PROCESSENTRY32W entry = {};
  entry.dwSize = sizeof(entry);
  if (::Process32FirstW(snapshot, &entry)) {
    do {
      if (ToLower(entry.szExeFile) == target) {
        result = entry.th32ProcessID;
        break;
      }
    } while (::Process32NextW(snapshot, &entry));
  }
  ::CloseHandle(snapshot);
  return result;
}

bool ExtractProcessIcon(const std::wstring& exe_path, int desired_size,
                        std::vector<uint8_t>* out_pixels, int* out_width,
                        int* out_height) {
  if (exe_path.empty() || out_pixels == nullptr) {
    return false;
  }

  int size = desired_size;
  if (size <= 0) {
    size = 32;
  }
  if (size < 16) {
    size = 16;
  }
  if (size > 256) {
    size = 256;
  }

  HICON icon = nullptr;
  UINT icon_id = 0;
  const UINT loaded = ::PrivateExtractIconsW(
      exe_path.c_str(), 0, size, size, &icon, &icon_id, 1, 0);
  if (loaded == 0 || icon == nullptr) {
    icon = nullptr;
    SHFILEINFOW info = {};
    const DWORD_PTR ok =
        ::SHGetFileInfoW(exe_path.c_str(), 0, &info, sizeof(info),
                         SHGFI_ICON | SHGFI_LARGEICON);
    if (ok != 0) {
      icon = info.hIcon;
    }
  }

  if (icon == nullptr) {
    return false;
  }

  const bool ok = IconToBgra(icon, out_pixels, out_width, out_height);
  ::DestroyIcon(icon);
  return ok;
}

bool ActivateProcessWindow(const std::wstring& process_name, DWORD pid) {
  std::wstring lower_name = ToLower(process_name);
  DWORD target_pid = pid;
  if (target_pid == 0 && !lower_name.empty()) {
    target_pid = FindPidByProcessName(process_name);
  }
  if (lower_name.empty() && target_pid != 0) {
    lower_name = ToLower(ProcessBaseName(target_pid));
  }
  if (target_pid == 0 && lower_name.empty()) {
    return false;
  }

  WindowSearch search;
  search.pid = target_pid;
  search.process_name = lower_name;
  ::EnumWindows(&EnumWindowsForPid, reinterpret_cast<LPARAM>(&search));
  const HWND target = search.found;
  if (target == nullptr) {
    return false;
  }

  if (::IsIconic(target)) {
    ::ShowWindow(target, SW_RESTORE);
  } else {
    ::ShowWindow(target, SW_SHOW);
  }

  if (::GetForegroundWindow() == target) {
    return true;
  }

  // 收到热键的进程本来就有前台权限，这里再放宽一次，避免被系统拦住
  ::AllowSetForegroundWindow(ASFW_ANY);

  for (int attempt = 0; attempt < 3; ++attempt) {
    AltNudge();
    if (ForceForeground(target)) {
      return true;
    }
    SwitchToWindow(target);
    if (::GetForegroundWindow() == target) {
      return true;
    }
    ::Sleep(60);
  }

  return ::GetForegroundWindow() == target;
}


bool MinimizeProcessWindow(const std::wstring& process_name, DWORD pid) {
  std::wstring lower_name = ToLower(process_name);
  DWORD target_pid = pid;
  if (target_pid == 0 && !lower_name.empty()) {
    target_pid = FindPidByProcessName(process_name);
  }
  if (lower_name.empty() && target_pid != 0) {
    lower_name = ToLower(ProcessBaseName(target_pid));
  }
  if (target_pid == 0 && lower_name.empty()) {
    return false;
  }

  WindowSearch search;
  search.pid = target_pid;
  search.process_name = lower_name;
  ::EnumWindows(&EnumWindowsForPid, reinterpret_cast<LPARAM>(&search));
  const HWND target = search.found;
  if (target == nullptr) {
    return false;
  }
  if (::IsIconic(target)) {
    return true;
  }
  ::ShowWindow(target, SW_MINIMIZE);
  if (::IsIconic(target)) {
    return true;
  }
  ::ShowWindow(target, SW_FORCEMINIMIZE);
  return ::IsIconic(target) != FALSE;
}
