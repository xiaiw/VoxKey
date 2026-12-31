#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <flutter_windows.h>

#include <cstdint>
#include <cwctype>
#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "audio_sessions.h"
#include "flutter/generated_plugin_registrant.h"
#include "media_control.h"
#include "overlay_window.h"
#include "process_info.h"
#include "tray_icon.h"
#include "window_processes.h"

namespace {

// 后台驻留优化：最小化后降低内存优先级并回收工作集
constexpr UINT_PTR kTrimTimerId = 0x91;
constexpr ULONG kMemoryPriorityLow = 2;     // MEMORY_PRIORITY_LOW
constexpr ULONG kMemoryPriorityNormal = 5;  // MEMORY_PRIORITY_NORMAL

struct MemoryPriorityInfo {
  ULONG memory_priority;
};

void SetMemoryPriority(ULONG priority) {
  using SetProcessInformationFn = BOOL(WINAPI*)(HANDLE, int, LPVOID, DWORD);
  static SetProcessInformationFn set_info =
      reinterpret_cast<SetProcessInformationFn>(::GetProcAddress(
          ::GetModuleHandleW(L"kernel32.dll"), "SetProcessInformation"));
  if (set_info == nullptr) {
    return;
  }
  MemoryPriorityInfo info{priority};
  set_info(::GetCurrentProcess(), 0 /* ProcessMemoryPriority */, &info,
           sizeof(info));
}

// 把本进程的物理页尽量交还系统；提交量不变，窗口恢复时按需换回
void TrimWorkingSet() {
  ::SetProcessWorkingSetSize(::GetCurrentProcess(), static_cast<SIZE_T>(-1),
                             static_cast<SIZE_T>(-1));
}

// ---------------- 开机自启：HKCU\Software\Microsoft\Windows\CurrentVersion\Run ----------------

constexpr wchar_t kRunKeyPath[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
constexpr wchar_t kRunValueName[] = L"VoxKey";

// 当前 exe 的绝对路径（带引号，兼容含空格的路径）
std::wstring CurrentExeCommand() {
  wchar_t buffer[MAX_PATH * 2] = {0};
  const DWORD len =
      ::GetModuleFileNameW(nullptr, buffer, static_cast<DWORD>(sizeof(buffer) / sizeof(wchar_t)));
  if (len == 0) {
    return std::wstring();
  }
  std::wstring path(buffer, len);
  return L"\"" + path + L"\"";
}

std::wstring ExePathOnly() {
  wchar_t buffer[MAX_PATH * 2] = {0};
  const DWORD len =
      ::GetModuleFileNameW(nullptr, buffer, static_cast<DWORD>(sizeof(buffer) / sizeof(wchar_t)));
  if (len == 0) {
    return std::wstring();
  }
  return std::wstring(buffer, len);
}

bool ReadAutoStartValue(std::wstring* out) {
  HKEY key = nullptr;
  if (::RegOpenKeyExW(HKEY_CURRENT_USER, kRunKeyPath, 0, KEY_QUERY_VALUE,
                      &key) != ERROR_SUCCESS) {
    return false;
  }
  wchar_t buffer[2048] = {0};
  DWORD size = sizeof(buffer) - sizeof(wchar_t);
  DWORD type = 0;
  const LONG result =
      ::RegQueryValueExW(key, kRunValueName, nullptr, &type,
                         reinterpret_cast<LPBYTE>(buffer), &size);
  ::RegCloseKey(key);
  if (result != ERROR_SUCCESS || (type != REG_SZ && type != REG_EXPAND_SZ)) {
    return false;
  }
  if (out != nullptr) {
    *out = buffer;
  }
  return true;
}

// 仅在自启项存在且指向当前 exe 时视为已开启
bool IsAutoStartEnabled() {
  std::wstring value;
  if (!ReadAutoStartValue(&value)) {
    return false;
  }
  std::wstring normalized;
  for (wchar_t ch : value) {
    if (ch != L'"' && ch != L' ') {
      normalized.push_back(static_cast<wchar_t>(::towlower(ch)));
    }
  }
  std::wstring exe = ExePathOnly();
  std::wstring target;
  for (wchar_t ch : exe) {
    if (ch != L'"' && ch != L' ') {
      target.push_back(static_cast<wchar_t>(::towlower(ch)));
    }
  }
  if (target.empty()) {
    return false;
  }
  return normalized.rfind(target, 0) == 0;
}

bool WriteAutoStart(bool enabled) {
  HKEY key = nullptr;
  if (::RegCreateKeyExW(HKEY_CURRENT_USER, kRunKeyPath, 0, nullptr,
                        REG_OPTION_NON_VOLATILE, KEY_SET_VALUE, nullptr, &key,
                        nullptr) != ERROR_SUCCESS) {
    return false;
  }
  bool ok = false;
  if (enabled) {
    const std::wstring command = CurrentExeCommand();
    if (!command.empty()) {
      ok = ::RegSetValueExW(
               key, kRunValueName, 0, REG_SZ,
               reinterpret_cast<const BYTE*>(command.c_str()),
               static_cast<DWORD>((command.size() + 1) * sizeof(wchar_t))) ==
           ERROR_SUCCESS;
    }
  } else {
    const LONG result = ::RegDeleteValueW(key, kRunValueName);
    ok = (result == ERROR_SUCCESS || result == ERROR_FILE_NOT_FOUND);
  }
  ::RegCloseKey(key);
  return ok;
}

std::string WideToUtf8(const std::wstring& value) {
  if (value.empty()) {
    return std::string();
  }
  int size = ::WideCharToMultiByte(CP_UTF8, 0, value.c_str(),
                                   static_cast<int>(value.size()), nullptr, 0,
                                   nullptr, nullptr);
  if (size <= 0) {
    return std::string();
  }
  std::string result(static_cast<size_t>(size), '\0');
  ::WideCharToMultiByte(CP_UTF8, 0, value.c_str(),
                        static_cast<int>(value.size()), &result[0], size,
                        nullptr, nullptr);
  return result;
}

std::wstring Utf8ToWide(const std::string& value) {
  if (value.empty()) {
    return std::wstring();
  }
  int size = ::MultiByteToWideChar(CP_UTF8, 0, value.c_str(),
                                   static_cast<int>(value.size()), nullptr, 0);
  if (size <= 0) {
    return std::wstring();
  }
  std::wstring result(static_cast<size_t>(size), L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, value.c_str(),
                        static_cast<int>(value.size()), &result[0], size);
  return result;
}

const flutter::EncodableValue* FindValue(const flutter::EncodableMap& map,
                                         const char* key) {
  auto it = map.find(flutter::EncodableValue(std::string(key)));
  if (it == map.end()) {
    return nullptr;
  }
  return &it->second;
}

int ReadInt(const flutter::EncodableMap& map, const char* key,
            int fallback = 0) {
  const flutter::EncodableValue* value = FindValue(map, key);
  if (value == nullptr) {
    return fallback;
  }
  if (const auto* v = std::get_if<int32_t>(value)) {
    return static_cast<int>(*v);
  }
  if (const auto* v = std::get_if<int64_t>(value)) {
    return static_cast<int>(*v);
  }
  if (const auto* v = std::get_if<double>(value)) {
    return static_cast<int>(*v);
  }
  return fallback;
}

double ReadDouble(const flutter::EncodableMap& map, const char* key,
                  double fallback = 0.0) {
  const flutter::EncodableValue* value = FindValue(map, key);
  if (value == nullptr) {
    return fallback;
  }
  if (const auto* v = std::get_if<double>(value)) {
    return *v;
  }
  if (const auto* v = std::get_if<int32_t>(value)) {
    return static_cast<double>(*v);
  }
  if (const auto* v = std::get_if<int64_t>(value)) {
    return static_cast<double>(*v);
  }
  return fallback;
}

std::wstring ReadWideString(const flutter::EncodableMap& map, const char* key) {
  const flutter::EncodableValue* value = FindValue(map, key);
  if (value == nullptr) {
    return std::wstring();
  }
  if (const auto* v = std::get_if<std::string>(value)) {
    return Utf8ToWide(*v);
  }
  return std::wstring();
}

bool ReadBool(const flutter::EncodableMap& map, const char* key,
              bool fallback = false) {
  const flutter::EncodableValue* value = FindValue(map, key);
  if (value == nullptr) {
    return fallback;
  }
  if (const auto* v = std::get_if<bool>(value)) {
    return *v;
  }
  return fallback;
}

const flutter::EncodableMap* ReadMap(const flutter::EncodableValue* value) {
  if (value == nullptr) {
    return nullptr;
  }
  return std::get_if<flutter::EncodableMap>(value);
}

flutter::EncodableValue SessionToValue(const AudioSessionSnapshot& session) {
  flutter::EncodableMap map;
  map[flutter::EncodableValue("pid")] =
      flutter::EncodableValue(static_cast<int32_t>(session.pid));
  map[flutter::EncodableValue("processName")] =
      flutter::EncodableValue(WideToUtf8(session.process_name));
  map[flutter::EncodableValue("exePath")] =
      flutter::EncodableValue(WideToUtf8(session.exe_path));
  map[flutter::EncodableValue("displayName")] =
      flutter::EncodableValue(WideToUtf8(session.display_name));
  map[flutter::EncodableValue("volume")] =
      flutter::EncodableValue(static_cast<double>(session.volume));
  map[flutter::EncodableValue("muted")] =
      flutter::EncodableValue(session.muted);
  map[flutter::EncodableValue("isSystemSounds")] =
      flutter::EncodableValue(session.system_sounds);
  return flutter::EncodableValue(map);
}

}  // namespace

// EventChannel 的 StreamHandler：热键事件通过保存的 sink 推给 Dart
class HotkeyStreamHandler
    : public flutter::StreamHandler<flutter::EncodableValue> {
 public:
  explicit HotkeyStreamHandler(FlutterWindow* window) : window_(window) {}

 protected:
  std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>>
  OnListenInternal(
      const flutter::EncodableValue* arguments,
      std::unique_ptr<flutter::EventSink<flutter::EncodableValue>>&& events)
      override {
    window_->SetEventSink(std::move(events));
    return nullptr;
  }

  std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>>
  OnCancelInternal(const flutter::EncodableValue* arguments) override {
    window_->ClearEventSink();
    return nullptr;
  }

 private:
  FlutterWindow* window_;
};

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  // 视图尺寸按逻辑像素传入：引擎会自行乘以设备像素比，
  // 直接传物理像素会让渲染表面大于窗口，导致界面右侧/底部被裁掉。
  const UINT view_dpi = ::FlutterDesktopGetDpiForHWND(GetHandle());
  const double view_scale = view_dpi > 0 ? view_dpi / 96.0 : 1.0;
  const int view_width =
      static_cast<int>((frame.right - frame.left) / view_scale + 0.5);
  const int view_height =
      static_cast<int>((frame.bottom - frame.top) / view_scale + 0.5);

  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      view_width, view_height, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  RegisterChannels();
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  // 托盘图标（右键退出工具）+ 任务栏缩略图「退出」按钮
  InitializeTrayIcon(GetHandle());

  return true;
}

void FlutterWindow::RegisterChannels() {
  auto* messenger = flutter_controller_->engine()->messenger();

  method_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, "voxkey/native",
          &flutter::StandardMethodCodec::GetInstance());
  method_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });

  event_channel_ =
      std::make_unique<flutter::EventChannel<flutter::EncodableValue>>(
          messenger, "voxkey/hotkey",
          &flutter::StandardMethodCodec::GetInstance());
  event_channel_->SetStreamHandler(
      std::make_unique<HotkeyStreamHandler>(this));

  hotkey_manager_.set_on_hotkey(
      [this](int id, int vk) { PushHotkeyEvent(id, vk); });
  hotkey_manager_.Initialize();

  // Mode 2 groups (function key + second key) are detected by a low level hook
  key_hook_.set_on_trigger(
      [this](int id, int vk) { PushHotkeyEvent(id, vk); });
  key_hook_.Initialize();
}

void FlutterWindow::SetEventSink(
    std::unique_ptr<flutter::EventSink<flutter::EncodableValue>> sink) {
  event_sink_ = std::move(sink);
}

void FlutterWindow::ClearEventSink() {
  event_sink_ = nullptr;
}

void FlutterWindow::PushHotkeyEvent(int id, int vk) {
  if (!event_sink_) {
    return;
  }
  flutter::EncodableMap payload;
  payload[flutter::EncodableValue("id")] =
      flutter::EncodableValue(static_cast<int32_t>(id));
  payload[flutter::EncodableValue("vk")] =
      flutter::EncodableValue(static_cast<int32_t>(vk));
  event_sink_->Success(flutter::EncodableValue(payload));
}

void FlutterWindow::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());

  if (method == "listSessions") {
    flutter::EncodableList list;
    for (const auto& session : EnumerateAudioSessions()) {
      list.push_back(SessionToValue(session));
    }
    result->Success(flutter::EncodableValue(list));
    return;
  }

  // 检测弹窗用：有可见窗口的桌面程序（不要求正在发声）
  if (method == "listProcesses") {
    flutter::EncodableList list;
    for (const auto& item : EnumerateWindowProcesses()) {
      list.push_back(SessionToValue(item));
    }
    result->Success(flutter::EncodableValue(list));
    return;
  }

  if (method == "setVolume" || method == "setMute" || method == "getVolume") {
    if (args == nullptr) {
      result->Error("bad_args", "缺少参数");
      return;
    }
    const int pid = ReadInt(*args, "pid");
    const std::wstring name = ReadWideString(*args, "processName");

    if (method == "setVolume") {
      const double volume = ReadDouble(*args, "volume", 1.0);
      const bool ok = SetSessionVolume(static_cast<DWORD>(pid), name,
                                       static_cast<float>(volume));
      result->Success(flutter::EncodableValue(ok));
      return;
    }

    if (method == "setMute") {
      const bool muted = ReadBool(*args, "muted", false);
      const bool ok =
          SetSessionMute(static_cast<DWORD>(pid), name, muted);
      result->Success(flutter::EncodableValue(ok));
      return;
    }

    float volume = 0.0f;
    bool muted = false;
    if (GetSessionVolume(static_cast<DWORD>(pid), name, &volume, &muted)) {
      result->Success(flutter::EncodableValue(static_cast<double>(volume)));
    } else {
      result->Success();
    }
    return;
  }

  // 把某个程序还原成「被本工具改动之前」的音量：只改音量，不动播放状态
  if (method == "restoreVolume") {
    if (args == nullptr) {
      result->Error("bad_args", "缺少参数");
      return;
    }
    const std::wstring name = ReadWideString(*args, "processName");
    float restored = 0.0f;
    if (RestoreOriginalVolume(name, &restored)) {
      result->Success(
          flutter::EncodableValue(static_cast<double>(restored) * 100.0));
    } else {
      result->Success();
    }
    return;
  }

  // 读出「被改动之前」的音量记录（读后仍保留），程序已退出时靠它决定下次补设多少
  if (method == "originalVolume") {
    if (args == nullptr) {
      result->Error("bad_args", "缺少参数");
      return;
    }
    const std::wstring name = ReadWideString(*args, "processName");
    float original = 0.0f;
    if (PeekOriginalVolume(name, &original)) {
      result->Success(
          flutter::EncodableValue(static_cast<double>(original) * 100.0));
    } else {
      result->Success();
    }
    return;
  }

  // 程序被关掉又重开之后，把它被压低的音量补设回来
  if (method == "applyVolumeRestore") {
    if (args == nullptr) {
      result->Error("bad_args", "缺少参数");
      return;
    }
    const std::wstring name = ReadWideString(*args, "processName");
    const double volume = ReadDouble(*args, "volume", 1.0);
    const bool ok = ApplyVolumeRestore(name, static_cast<float>(volume));
    result->Success(flutter::EncodableValue(ok));
    return;
  }

  // 绑定的程序还在不在（用于自动发现「程序已经被关掉」）
  if (method == "isProcessRunning") {
    if (args == nullptr) {
      result->Error("bad_args", "缺少参数");
      return;
    }
    const int pid = ReadInt(*args, "pid");
    const std::wstring name = ReadWideString(*args, "processName");
    const bool alive = IsProcessRunning(static_cast<DWORD>(pid), name);
    result->Success(flutter::EncodableValue(alive));
    return;
  }

  if (method == "applyHotkeys") {
    std::vector<HotkeySpec> hotkeys;
    const flutter::EncodableValue* raw =
        args != nullptr ? FindValue(*args, "hotkeys") : nullptr;
    if (raw != nullptr) {
      if (const auto* list = std::get_if<flutter::EncodableList>(raw)) {
        for (const auto& item : *list) {
          const auto* entry = std::get_if<flutter::EncodableMap>(&item);
          if (entry == nullptr) {
            continue;
          }
          HotkeySpec spec;
          spec.id = ReadInt(*entry, "id");
          spec.vk = ReadInt(*entry, "vk");
          spec.mods = ReadInt(*entry, "mods");
          hotkeys.push_back(spec);
        }
      }
    }

    flutter::EncodableList results;
    for (const auto& item : hotkey_manager_.Apply(hotkeys)) {
      flutter::EncodableMap map;
      map[flutter::EncodableValue("id")] =
          flutter::EncodableValue(static_cast<int32_t>(item.id));
      map[flutter::EncodableValue("vk")] =
          flutter::EncodableValue(static_cast<int32_t>(item.vk));
      map[flutter::EncodableValue("mods")] =
          flutter::EncodableValue(static_cast<int32_t>(item.mods));
      map[flutter::EncodableValue("ok")] = flutter::EncodableValue(item.ok);
      results.push_back(flutter::EncodableValue(map));
    }
    result->Success(flutter::EncodableValue(results));
    return;
  }

  if (method == "applyFnCombos") {
    std::vector<FnComboSpec> combos;
    const flutter::EncodableValue* raw =
        args != nullptr ? FindValue(*args, "combos") : nullptr;
    if (raw != nullptr) {
      if (const auto* list = std::get_if<flutter::EncodableList>(raw)) {
        for (const auto& item : *list) {
          const auto* entry = std::get_if<flutter::EncodableMap>(&item);
          if (entry == nullptr) {
            continue;
          }
          FnComboSpec spec;
          spec.fn_vk = ReadInt(*entry, "fn");
          spec.key_vk = ReadInt(*entry, "key");
          spec.id = ReadInt(*entry, "id");
          combos.push_back(spec);
        }
      }
    }
    key_hook_.Apply(combos);
    result->Success(flutter::EncodableValue(static_cast<int32_t>(combos.size())));
    return;
  }

  if (method == "clearHotkeys") {
    hotkey_manager_.Clear();
    result->Success();
    return;
  }

  if (method == "probeKeys") {
    std::vector<HotkeySpec> keys;
    const flutter::EncodableValue* raw =
        args != nullptr ? FindValue(*args, "keys") : nullptr;
    if (raw != nullptr) {
      if (const auto* list = std::get_if<flutter::EncodableList>(raw)) {
        for (const auto& item : *list) {
          // 兼容旧协议：纯整数 VK
          if (const auto* v = std::get_if<int32_t>(&item)) {
            keys.push_back(HotkeySpec{0, *v, 0});
            continue;
          }
          if (const auto* v64 = std::get_if<int64_t>(&item)) {
            keys.push_back(HotkeySpec{0, static_cast<int>(*v64), 0});
            continue;
          }
          const auto* entry = std::get_if<flutter::EncodableMap>(&item);
          if (entry == nullptr) {
            continue;
          }
          HotkeySpec spec;
          spec.id = 0;
          spec.vk = ReadInt(*entry, "vk");
          spec.mods = ReadInt(*entry, "mods");
          keys.push_back(spec);
        }
      }
    }

    flutter::EncodableList occupied;
    for (const auto& spec : hotkey_manager_.Probe(keys)) {
      flutter::EncodableMap map;
      map[flutter::EncodableValue("vk")] =
          flutter::EncodableValue(static_cast<int32_t>(spec.vk));
      map[flutter::EncodableValue("mods")] =
          flutter::EncodableValue(static_cast<int32_t>(spec.mods));
      occupied.push_back(flutter::EncodableValue(map));
    }
    result->Success(flutter::EncodableValue(occupied));
    return;
  }

  if (method == "processIcon") {
    if (args == nullptr) {
      result->Error("bad_args", "缺少参数");
      return;
    }
    const std::wstring exe_path = ReadWideString(*args, "exePath");
    const int size = ReadInt(*args, "size", 32);
    std::vector<uint8_t> pixels;
    int width = 0;
    int height = 0;
    if (ExtractProcessIcon(exe_path, size, &pixels, &width, &height)) {
      flutter::EncodableMap map;
      map[flutter::EncodableValue("width")] =
          flutter::EncodableValue(static_cast<int32_t>(width));
      map[flutter::EncodableValue("height")] =
          flutter::EncodableValue(static_cast<int32_t>(height));
      map[flutter::EncodableValue("bytes")] =
          flutter::EncodableValue(pixels);
      result->Success(flutter::EncodableValue(map));
    } else {
      // 返回 null，由 Dart 侧用占位图标兜底
      result->Success();
    }
    return;
  }

  if (method == "activateWindow") {
    if (args == nullptr) {
      result->Error("bad_args", "缺少参数");
      return;
    }
    const std::wstring name = ReadWideString(*args, "processName");
    const int pid = ReadInt(*args, "pid");
    const bool ok = ActivateProcessWindow(name, static_cast<DWORD>(pid));
    result->Success(flutter::EncodableValue(ok));
    return;
  }

  if (method == "minimizeWindow") {
    if (args == nullptr) {
      result->Error("bad_args", "缺少参数");
      return;
    }
    const std::wstring name = ReadWideString(*args, "processName");
    const int pid = ReadInt(*args, "pid");
    const bool ok = MinimizeProcessWindow(name, static_cast<DWORD>(pid));
    result->Success(flutter::EncodableValue(ok));
    return;
  }

  if (method == "minimizeMainWindow") {
    const HWND handle = GetHandle();
    if (handle != nullptr) {
      ::ShowWindow(handle, SW_MINIMIZE);
    }
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "showSwitchOverlay") {
    if (args == nullptr) {
      result->Error("bad_args", "缺少参数");
      return;
    }
    const std::wstring primary = ReadWideString(*args, "primary");
    const std::wstring secondary = ReadWideString(*args, "secondary");
    const std::wstring note = ReadWideString(*args, "note");
    ShowSwitchOverlay(GetHandle(), primary, secondary, note);
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "listMediaSessions") {
    flutter::EncodableList list;
    for (const auto& media : ListMediaSessions()) {
      flutter::EncodableMap map;
      map[flutter::EncodableValue("appId")] =
          flutter::EncodableValue(WideToUtf8(media.app_id));
      map[flutter::EncodableValue("title")] =
          flutter::EncodableValue(WideToUtf8(media.title));
      map[flutter::EncodableValue("playing")] =
          flutter::EncodableValue(media.playing);
      list.push_back(flutter::EncodableValue(map));
    }
    result->Success(flutter::EncodableValue(list));
    return;
  }

  if (method == "mediaControl") {
    if (args == nullptr) {
      result->Error("bad_args", "缺少参数");
      return;
    }
    const std::wstring name = ReadWideString(*args, "processName");
    const int action = ReadInt(*args, "action", 2);
    MediaAction media_action = kMediaToggle;
    if (action == kMediaPause) {
      media_action = kMediaPause;
    } else if (action == kMediaPlay) {
      media_action = kMediaPlay;
    }
    const bool ok = SendMediaCommand(name, media_action);
    result->Success(flutter::EncodableValue(ok));
    return;
  }

  if (method == "setTitle") {
    if (args != nullptr) {
      const std::wstring title = ReadWideString(*args, "title");
      if (!title.empty()) {
        ::SetWindowTextW(GetHandle(), title.c_str());
      }
    }
    result->Success();
    return;
  }

  if (method == "getAutoStart") {
    result->Success(flutter::EncodableValue(IsAutoStartEnabled()));
    return;
  }

  if (method == "setAutoStart") {
    bool enabled = false;
    if (args != nullptr) {
      const auto it = args->find(flutter::EncodableValue("enabled"));
      if (it != args->end()) {
        if (const auto* value = std::get_if<bool>(&it->second)) {
          enabled = *value;
        }
      }
    }
    const bool ok = WriteAutoStart(enabled);
    result->Success(flutter::EncodableValue(ok));
    return;
  }

  if (method == "setUiLanguage") {
    if (args != nullptr) {
      const std::wstring code = ReadWideString(*args, "code");
      if (!code.empty()) {
        SetTrayUiLanguage(code);
      }
    }
    result->Success();
    return;
  }

  if (method == "openUrl") {
    if (args == nullptr) {
      result->Error("bad_args", "缺少参数");
      return;
    }
    const std::wstring url = ReadWideString(*args, "url");
    if (url.empty()) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    const HINSTANCE handle =
        ::ShellExecuteW(nullptr, L"open", url.c_str(), nullptr, nullptr,
                        SW_SHOWNORMAL);
    result->Success(flutter::EncodableValue(
        reinterpret_cast<INT_PTR>(handle) > 32));
    return;
  }

  result->NotImplemented();
}

void FlutterWindow::OnDestroy() {
  DestroyTrayIcon();
  hotkey_manager_.Shutdown();
  key_hook_.Shutdown();
  DestroySwitchOverlay();
  event_sink_ = nullptr;
  event_channel_ = nullptr;
  method_channel_ = nullptr;

  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // 标题栏 X / 任务栏「关闭窗口」一律最小化到任务栏：不退出、不动被管理程序音量。
  // 退出只走托盘菜单或任务栏缩略图「退出工具」按钮。
  if (message == WM_CLOSE) {
    ::ShowWindow(hwnd, SW_MINIMIZE);
    return 0;
  }

  // 最小化到任务栏后：把内存优先级降到 LOW，并在 0.9 秒后回收工作集，
  // 让后台驻留的物理内存明显下降；恢复窗口时把优先级还原。
  if (message == WM_SIZE) {
    if (wparam == SIZE_MINIMIZED) {
      SetMemoryPriority(kMemoryPriorityLow);
      ::SetTimer(hwnd, kTrimTimerId, 900, nullptr);
    } else if (wparam == SIZE_RESTORED || wparam == SIZE_MAXIMIZED) {
      ::KillTimer(hwnd, kTrimTimerId);
      SetMemoryPriority(kMemoryPriorityNormal);
    }
  } else if (message == WM_TIMER && wparam == kTrimTimerId) {
    ::KillTimer(hwnd, kTrimTimerId);
    TrimWorkingSet();
    return 0;
  }

  // 任务栏缩略图工具栏按钮
  if (message == WM_COMMAND && HIWORD(wparam) == kThumbButtonClicked) {
    if (LOWORD(wparam) == kThumbButtonExit) {
      RequestAppExit();
      return 0;
    }
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
