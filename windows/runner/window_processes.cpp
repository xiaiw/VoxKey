#include "window_processes.h"

#include <dwmapi.h>
#include <windows.h>

#include <algorithm>
#include <string>
#include <utility>
#include <vector>

#include "process_info.h"

namespace {

// 不属于「用户软件」的进程：系统宿主、外壳与后台服务
const wchar_t* kExcludedProcesses[] = {
    L"audiodg.exe",
    L"svchost.exe",
    L"dllhost.exe",
    L"backgroundtaskhost.exe",
    L"runtimebroker.exe",
    L"conhost.exe",
    L"sihost.exe",
    L"taskhostw.exe",
    L"systemsettings.exe",
    L"startmenuexperiencehost.exe",
    L"searchhost.exe",
    L"textinputhost.exe",
    L"widgetservice.exe",
    L"widgetboard.exe",
    L"applicationframehost.exe",
    L"lockapp.exe",
    L"shellexperiencehost.exe",
    L"explorer.exe",
    L"csrss.exe",
    L"winlogon.exe",
    L"fontdrvhost.exe",
    L"dwm.exe",
    L"wmiprvse.exe",
    L"voxkey.exe",
};

// 命中的顶层窗口：进程 PID 与窗口标题
struct WindowEntry {
  DWORD pid;
  std::wstring title;
};

bool IsExcludedName(const std::wstring& name) {
  for (const auto* item : kExcludedProcesses) {
    if (::_wcsicmp(name.c_str(), item) == 0) {
      return true;
    }
  }
  return false;
}

BOOL CALLBACK EnumWindowProc(HWND hwnd, LPARAM lparam) {
  auto* out = reinterpret_cast<std::vector<WindowEntry>*>(lparam);

  if (!::IsWindowVisible(hwnd)) {
    return TRUE;
  }
  // 弹出/附属窗口不算主界面
  if (::GetWindow(hwnd, GW_OWNER) != nullptr) {
    return TRUE;
  }
  const LONG_PTR ex_style = ::GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
  if ((ex_style & WS_EX_TOOLWINDOW) != 0) {
    return TRUE;
  }
  const int length = ::GetWindowTextLengthW(hwnd);
  if (length <= 0) {
    return TRUE;
  }
  // UWP 应用挂起的隐藏窗口会被 DWM 标记为 cloaked
  BOOL cloaked = FALSE;
  if (SUCCEEDED(::DwmGetWindowAttribute(hwnd, DWMWA_CLOAKED, &cloaked,
                                       sizeof(cloaked))) &&
      cloaked != FALSE) {
    return TRUE;
  }

  DWORD pid = 0;
  ::GetWindowThreadProcessId(hwnd, &pid);
  if (pid == 0 || pid == ::GetCurrentProcessId()) {
    return TRUE;
  }

  wchar_t title[512] = {0};
  ::GetWindowTextW(hwnd, title, 512);
  out->push_back(WindowEntry{pid, std::wstring(title)});
  return TRUE;
}

}  // namespace

std::vector<AudioSessionSnapshot> EnumerateWindowProcesses() {
  std::vector<WindowEntry> windows;
  ::EnumWindows(EnumWindowProc, reinterpret_cast<LPARAM>(&windows));

  // 一次遍历音频会话，按 PID 建立音量索引，避免逐个进程重复初始化 COM
  std::vector<std::pair<DWORD, std::pair<float, bool>>> volumes;
  for (const auto& session : EnumerateAudioSessions()) {
    volumes.emplace_back(
        session.pid, std::make_pair(session.volume, session.muted));
  }

  std::vector<AudioSessionSnapshot> result;
  for (const auto& entry : windows) {
    const bool duplicated =
        std::any_of(result.begin(), result.end(),
                    [&entry](const AudioSessionSnapshot& item) {
                      return item.pid == entry.pid;
                    });
    if (duplicated) {
      continue;
    }

    const std::wstring exe_path = ProcessImagePath(entry.pid);
    if (exe_path.empty()) {
      continue;  // 权限不足或进程已退出
    }
    const std::wstring name = FileNameOf(exe_path);
    if (name.empty() || IsExcludedName(name)) {
      continue;
    }

    AudioSessionSnapshot snapshot;
    snapshot.pid = entry.pid;
    snapshot.process_name = name;
    snapshot.exe_path = exe_path;
    snapshot.display_name = entry.title;
    snapshot.system_sounds = false;

    for (const auto& item : volumes) {
      if (item.first == entry.pid) {
        snapshot.volume = item.second.first;
        snapshot.muted = item.second.second;
        break;
      }
    }

    result.push_back(snapshot);
  }

  return result;
}
