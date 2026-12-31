#include "audio_sessions.h"

#include <audiopolicy.h>
#include <endpointvolume.h>
#include <mmdeviceapi.h>
#include <wrl/client.h>

#include <functional>
#include <map>
#include <mutex>
#include <set>

#include <tlhelp32.h>

namespace {

using Microsoft::WRL::ComPtr;

// 本工具改过音量的进程名（小写），退出时统一恢复 100%
std::mutex& ManagedMutex() {
  static std::mutex mutex;
  return mutex;
}

std::set<std::wstring>& ManagedNames() {
  static std::set<std::wstring> names;
  return names;
}

// 第一次介入某个程序音量之前，它当时的音量值（小写进程名 -> 0~1）
// 退出工具或程序退出时按这个值还原，而不是一律拉满到 100%
std::map<std::wstring, float>& OriginalVolumes() {
  static std::map<std::wstring, float> volumes;
  return volumes;
}

// 还原过程中不要再记录新的「原值」，否则会把还原后的音量当成原值存下来
bool& Restoring() {
  static bool restoring = false;
  return restoring;
}

std::wstring LowerOf(const std::wstring& name) {
  std::wstring lower = name;
  if (!lower.empty()) {
    ::CharLowerBuffW(lower.data(), static_cast<DWORD>(lower.size()));
  }
  return lower;
}

// 记下这个程序在「被本工具改动之前」的音量，只记第一次
void RememberOriginalVolume(const std::wstring& process_name,
                            ISimpleAudioVolume* audio_volume) {
  if (process_name.empty() || audio_volume == nullptr || Restoring()) {
    return;
  }
  const std::wstring lower = LowerOf(process_name);
  {
    std::lock_guard<std::mutex> guard(ManagedMutex());
    if (OriginalVolumes().find(lower) != OriginalVolumes().end()) {
      return;
    }
  }
  float current = 1.0f;
  if (FAILED(audio_volume->GetMasterVolume(&current))) {
    current = 1.0f;
  }
  std::lock_guard<std::mutex> guard(ManagedMutex());
  OriginalVolumes()[lower] = current;
}

// 每个线程调用 COM 前初始化一次，析构时成对释放
class ScopedCom {
 public:
  ScopedCom() {
    HRESULT hr = ::CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    if (hr == RPC_E_CHANGED_MODE) {
      // 该线程已以其它套间模型初始化过 COM，可直接使用
      ok_ = true;
      need_uninit_ = false;
    } else {
      ok_ = SUCCEEDED(hr);
      need_uninit_ = SUCCEEDED(hr);
    }
  }

  ~ScopedCom() {
    if (need_uninit_) {
      ::CoUninitialize();
    }
  }

  ScopedCom(const ScopedCom&) = delete;
  ScopedCom& operator=(const ScopedCom&) = delete;

  bool ok() const { return ok_; }

 private:
  bool ok_ = false;
  bool need_uninit_ = false;
};

std::wstring TakeCoString(LPWSTR value) {
  if (value == nullptr) {
    return std::wstring();
  }
  std::wstring result(value);
  ::CoTaskMemFree(value);
  return result;
}

bool IEquals(const std::wstring& a, const std::wstring& b) {
  if (a.size() != b.size()) {
    return false;
  }
  return ::_wcsicmp(a.c_str(), b.c_str()) == 0;
}

// 遍历默认播放设备上的会话。返回 false 表示 COM 链路建立失败。
bool WalkSessions(
    const std::function<void(DWORD pid, IAudioSessionControl2* control,
                             ISimpleAudioVolume* volume)>& visitor) {
  ScopedCom com;
  if (!com.ok()) {
    return false;
  }

  ComPtr<IMMDeviceEnumerator> enumerator;
  HRESULT hr = ::CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr,
                                  CLSCTX_ALL, IID_PPV_ARGS(&enumerator));
  if (FAILED(hr)) {
    return false;
  }

  ComPtr<IMMDevice> device;
  hr = enumerator->GetDefaultAudioEndpoint(eRender, eConsole, &device);
  if (FAILED(hr)) {
    return false;
  }

  ComPtr<IAudioSessionManager2> manager;
  hr = device->Activate(__uuidof(IAudioSessionManager2), CLSCTX_ALL, nullptr,
                        reinterpret_cast<void**>(manager.GetAddressOf()));
  if (FAILED(hr)) {
    return false;
  }

  ComPtr<IAudioSessionEnumerator> sessions;
  hr = manager->GetSessionEnumerator(&sessions);
  if (FAILED(hr)) {
    return false;
  }

  int count = 0;
  if (FAILED(sessions->GetCount(&count))) {
    return false;
  }

  for (int i = 0; i < count; ++i) {
    ComPtr<IAudioSessionControl> control;
    if (FAILED(sessions->GetSession(i, &control)) || !control) {
      continue;
    }

    ComPtr<IAudioSessionControl2> control2;
    control.As(&control2);

    DWORD pid = 0;
    if (control2) {
      control2->GetProcessId(&pid);
    }

    ComPtr<ISimpleAudioVolume> volume;
    control.As(&volume);

    visitor(pid, control2.Get(), volume.Get());
  }

  return true;
}

// 判断会话是否命中目标（PID 优先，进程名回退）
bool Matches(DWORD session_pid, IAudioSessionControl2* control2, DWORD pid,
             const std::wstring& process_name) {
  if (pid != 0 && session_pid == pid) {
    return true;
  }
  if (process_name.empty() || session_pid == 0) {
    return false;
  }
  std::wstring name = FileNameOf(ProcessImagePath(session_pid));
  return IEquals(name, process_name);
}

}  // namespace

std::wstring ProcessImagePath(DWORD pid) {
  if (pid == 0) {
    return std::wstring();
  }

  HANDLE process = ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
  if (process == nullptr) {
    return std::wstring();
  }

  wchar_t buffer[MAX_PATH * 2] = {0};
  DWORD size = static_cast<DWORD>(sizeof(buffer) / sizeof(wchar_t));
  std::wstring result;
  if (::QueryFullProcessImageNameW(process, 0, buffer, &size)) {
    result.assign(buffer, size);
  }
  ::CloseHandle(process);
  return result;
}

std::wstring FileNameOf(const std::wstring& path) {
  if (path.empty()) {
    return std::wstring();
  }
  size_t pos = path.find_last_of(L"\\/");
  if (pos == std::wstring::npos) {
    return path;
  }
  return path.substr(pos + 1);
}

std::vector<AudioSessionSnapshot> EnumerateAudioSessions() {
  std::vector<AudioSessionSnapshot> result;

  WalkSessions([&result](DWORD pid, IAudioSessionControl2* control,
                         ISimpleAudioVolume* volume) {
    AudioSessionSnapshot snapshot;
    snapshot.pid = pid;
    snapshot.system_sounds = (pid == 0);

    if (control != nullptr) {
      LPWSTR display = nullptr;
      if (SUCCEEDED(control->GetDisplayName(&display))) {
        snapshot.display_name = TakeCoString(display);
      }
    }

    if (pid != 0) {
      snapshot.exe_path = ProcessImagePath(pid);
      snapshot.process_name = FileNameOf(snapshot.exe_path);
    }

    if (volume != nullptr) {
      float level = 1.0f;
      if (SUCCEEDED(volume->GetMasterVolume(&level))) {
        snapshot.volume = level;
      }
      BOOL muted = FALSE;
      if (SUCCEEDED(volume->GetMute(&muted))) {
        snapshot.muted = (muted != FALSE);
      }
    }

    // 同一进程可能挂多个会话，按 PID 聚合，音量取第一个
    for (const auto& existing : result) {
      if (existing.pid == snapshot.pid) {
        return;
      }
    }

    if (snapshot.process_name.empty() && !snapshot.system_sounds) {
      return;
    }

    result.push_back(snapshot);
  });

  return result;
}

bool SetSessionVolume(DWORD pid, const std::wstring& process_name,
                      float volume) {
  if (volume < 0.0f) {
    volume = 0.0f;
  }
  if (volume > 1.0f) {
    volume = 1.0f;
  }

  bool applied = false;
  WalkSessions([&](DWORD session_pid, IAudioSessionControl2* control,
                   ISimpleAudioVolume* audio_volume) {
    if (audio_volume == nullptr) {
      return;
    }
    if (!Matches(session_pid, control, pid, process_name)) {
      return;
    }
    // 动它之前先把原始音量记下来，之后要能还原成这个值
    std::wstring effective = process_name;
    if (effective.empty() && session_pid != 0) {
      effective = FileNameOf(ProcessImagePath(session_pid));
    }
    RememberOriginalVolume(effective, audio_volume);
    if (SUCCEEDED(audio_volume->SetMasterVolume(volume, nullptr))) {
      applied = true;
      // 记下真正被改过音量的进程，退出时好恢复
      if (!process_name.empty()) {
        RememberManagedProcess(process_name);
      } else if (session_pid != 0) {
        std::wstring name = FileNameOf(ProcessImagePath(session_pid));
        if (!name.empty()) {
          RememberManagedProcess(name);
        }
      }
    }
  });
  return applied;
}

void RememberManagedProcess(const std::wstring& process_name) {
  if (process_name.empty()) {
    return;
  }
  std::wstring lower = process_name;
  ::CharLowerBuffW(lower.data(), static_cast<DWORD>(lower.size()));
  std::lock_guard<std::mutex> guard(ManagedMutex());
  ManagedNames().insert(lower);
}

int RestoreManagedVolumes() {
  std::set<std::wstring> names;
  {
    std::lock_guard<std::mutex> guard(ManagedMutex());
    if (ManagedNames().empty()) {
      return 0;
    }
    names.swap(ManagedNames());
  }

  int restored = 0;
  Restoring() = true;
  for (const auto& name : names) {
    float target = 1.0f;
    {
      std::lock_guard<std::mutex> guard(ManagedMutex());
      auto it = OriginalVolumes().find(name);
      if (it != OriginalVolumes().end()) {
        target = it->second;
        OriginalVolumes().erase(it);
      }
    }
    if (SetSessionVolume(0, name, target)) {
      ++restored;
    }
    // 恢复过程本身不应再往管理列表里写
    std::lock_guard<std::mutex> guard(ManagedMutex());
    ManagedNames().erase(name);
  }
  Restoring() = false;
  return restored;
}

// 单个程序还原成「被本工具改动之前」的音量（程序退出、解除绑定时用）
//
// 只调音量，不碰播放状态：媒体程序原来暂停就还是暂停，
// 不会因为这次还原就把声音放出来。
bool RestoreOriginalVolume(const std::wstring& process_name,
                           float* out_volume) {
  if (process_name.empty()) {
    return false;
  }
  const std::wstring lower = LowerOf(process_name);
  float target = 1.0f;
  bool has_record = false;
  {
    std::lock_guard<std::mutex> guard(ManagedMutex());
    auto it = OriginalVolumes().find(lower);
    if (it != OriginalVolumes().end()) {
      target = it->second;
      has_record = true;
      OriginalVolumes().erase(it);
    }
    ManagedNames().erase(lower);
  }
  if (!has_record) {
    return false;
  }
  Restoring() = true;
  const bool ok = SetSessionVolume(0, process_name, target);
  Restoring() = false;
  if (ok) {
    std::lock_guard<std::mutex> guard(ManagedMutex());
    ManagedNames().erase(lower);
    if (out_volume != nullptr) {
      *out_volume = target;
    }
  }
  return ok;
}

// 读出某个程序「被改动之前」的音量记录，但保留这个记录
//
// 程序已经退出、音频会话跟着消失时才需要：这时候音量已经设不回去了，
// 只能拿这个值等它下次启动再补设，否则 Windows 会把压低的音量当成它的记忆值。
bool PeekOriginalVolume(const std::wstring& process_name,
                        float* out_volume) {
  if (process_name.empty()) {
    return false;
  }
  const std::wstring lower = LowerOf(process_name);
  std::lock_guard<std::mutex> guard(ManagedMutex());
  auto it = OriginalVolumes().find(lower);
  if (it == OriginalVolumes().end()) {
    return false;
  }
  if (out_volume != nullptr) {
    *out_volume = it->second;
  }
  return true;
}

// 程序重新启动后，把它的音量补设成 target（0-1）
//
// 设上之后把这个值记成「被改动之前的音量」：后面再被选进来绑定，
// 原值就是对的，不会把上次压低的音量当成原值。
bool ApplyVolumeRestore(const std::wstring& process_name, float target) {
  if (process_name.empty()) {
    return false;
  }
  const std::wstring lower = LowerOf(process_name);
  Restoring() = true;
  const bool ok = SetSessionVolume(0, process_name, target);
  Restoring() = false;
  if (!ok) {
    return false;
  }
  std::lock_guard<std::mutex> guard(ManagedMutex());
  OriginalVolumes()[lower] = target;
  ManagedNames().erase(lower);
  return true;
}

bool SetSessionMute(DWORD pid, const std::wstring& process_name, bool muted) {
  bool applied = false;
  WalkSessions([&](DWORD session_pid, IAudioSessionControl2* control,
                   ISimpleAudioVolume* audio_volume) {
    if (audio_volume == nullptr) {
      return;
    }
    if (!Matches(session_pid, control, pid, process_name)) {
      return;
    }
    if (SUCCEEDED(audio_volume->SetMute(muted ? TRUE : FALSE, nullptr))) {
      applied = true;
    }
  });
  return applied;
}

bool GetSessionVolume(DWORD pid, const std::wstring& process_name,
                      float* out_volume, bool* out_muted) {
  bool found = false;
  WalkSessions([&](DWORD session_pid, IAudioSessionControl2* control,
                   ISimpleAudioVolume* audio_volume) {
    if (found || audio_volume == nullptr) {
      return;
    }
    if (!Matches(session_pid, control, pid, process_name)) {
      return;
    }
    float level = 0.0f;
    if (FAILED(audio_volume->GetMasterVolume(&level))) {
      return;
    }
    BOOL muted = FALSE;
    audio_volume->GetMute(&muted);
    if (out_volume != nullptr) {
      *out_volume = level;
    }
    if (out_muted != nullptr) {
      *out_muted = (muted != FALSE);
    }
    found = true;
  });
  return found;
}

// 这个程序还在跑吗？优先按 PID 精确判断，PID 失效时退化成按进程名扫描
// （程序重启会换 PID，只认 PID 会把重开的程序误判成「已经退出了」）
bool IsProcessRunning(DWORD pid, const std::wstring& process_name) {
  if (pid != 0) {
    HANDLE handle =
        ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    if (handle != nullptr) {
      DWORD code = 0;
      const bool alive =
          ::GetExitCodeProcess(handle, &code) && code == STILL_ACTIVE;
      ::CloseHandle(handle);
      if (alive) {
        if (process_name.empty()) {
          return true;
        }
        const std::wstring actual = FileNameOf(ProcessImagePath(pid));
        if (actual.empty() || IEquals(actual, process_name)) {
          return true;
        }
      }
    }
  }
  if (process_name.empty()) {
    return false;
  }

  HANDLE snapshot = ::CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
  if (snapshot == INVALID_HANDLE_VALUE) {
    return false;
  }
  PROCESSENTRY32W entry;
  entry.dwSize = sizeof(entry);
  bool matched = false;
  if (::Process32FirstW(snapshot, &entry)) {
    do {
      const std::wstring name = entry.szExeFile;
      if (IEquals(name, process_name)) {
        matched = true;
        break;
      }
      // 兼容「带 .exe」与「不带 .exe」两种写法
      if (name.size() > 4 &&
          IEquals(name.substr(0, name.size() - 4), process_name)) {
        matched = true;
        break;
      }
    } while (::Process32NextW(snapshot, &entry));
  }
  ::CloseHandle(snapshot);
  return matched;
}
