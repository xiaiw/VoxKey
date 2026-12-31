#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "audio_sessions.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // 显式声明每显示器 DPI 感知。
  // 否则创建窗口时读到的 DPI 是 96，而 Flutter 引擎按 144 计算设备像素比，
  // 会让渲染表面比窗口大 1.5 倍，界面右侧与底部被裁掉。
  ::SetProcessDpiAwarenessContext(
      DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);

  // 初始窗口大小按工作区计算，保证高 DPI 下逻辑尺寸足够
  RECT work_area{};
  ::SystemParametersInfo(SPI_GETWORKAREA, 0, &work_area, 0);
  int work_w = work_area.right - work_area.left;
  int work_h = work_area.bottom - work_area.top;
  if (work_w <= 0) work_w = 1600;
  if (work_h <= 0) work_h = 900;
  int target_w = static_cast<int>(work_w * 0.94);
  int target_h = static_cast<int>(work_h * 0.94);
  if (target_w < 1240 && work_w >= 1240) target_w = 1240;
  if (target_h < 780 && work_h >= 780) target_h = 780;

  HMONITOR monitor = ::MonitorFromPoint(
      {work_area.left, work_area.top}, MONITOR_DEFAULTTONEAREST);
  UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
  double scale = dpi > 0 ? dpi / 96.0 : 1.0;

  Win32Window::Point origin(static_cast<unsigned int>(work_area.left + 12),
                            static_cast<unsigned int>(work_area.top + 8));
  Win32Window::Size size(static_cast<unsigned int>(target_w / scale),
                         static_cast<unsigned int>(target_h / scale));
  if (!window.Create(L"VoxKey", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  // 正常退出（关窗 / 托盘退出）时，把本工具调过音量的程序恢复为 100%
  RestoreManagedVolumes();

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
