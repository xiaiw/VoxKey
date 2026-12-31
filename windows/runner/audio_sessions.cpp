#include "audio_sessions.h"

#include <audiopolicy.h>
#include <endpointvolume.h>
#include <mmdeviceapi.h>
#include <wrl/client.h>

#include <functional>
#include <mutex>
#include <set>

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
    if (SUCCEEDED(audio_volume->SetMasterVolume(volume, nullptr))) {
      applied = true;
      // 记下真正被改过音量的进程，退出时好恢复 100%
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
  for (const auto& name : names) {
    if (SetSessionVolume(0, name, 1.0f)) {
      ++restored;
    }
    // 恢复过程本身不应再往管理列表里写
    std::lock_guard<std::mutex> guard(ManagedMutex());
    ManagedNames().erase(name);
  }
  return restored;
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
