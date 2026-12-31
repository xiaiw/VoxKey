#include "media_control.h"

#include <winrt/base.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.Control.h>

#include <algorithm>
#include <cwctype>
#include <string>
#include <thread>
#include <utility>
#include <vector>

namespace {

namespace wmc = winrt::Windows::Media::Control;

std::wstring ToLower(const std::wstring& value) {
  std::wstring result = value;
  std::transform(result.begin(), result.end(), result.begin(),
                 [](wchar_t c) { return static_cast<wchar_t>(::towlower(c)); });
  return result;
}

// 去掉 .exe 之类后缀
std::wstring Stem(const std::wstring& value) {
  const size_t dot = value.rfind(L'.');
  if (dot == std::wstring::npos || dot == 0) {
    return value;
  }
  return value.substr(0, dot);
}

bool MatchesProcess(const std::wstring& app_id, const std::wstring& process_name) {
  if (app_id.empty() || process_name.empty()) {
    return false;
  }
  const std::wstring app = ToLower(app_id);
  const std::wstring raw = ToLower(process_name);
  if (app == raw) {
    return true;
  }
  const std::wstring app_stem = Stem(app);
  const std::wstring raw_stem = Stem(raw);
  if (!raw_stem.empty() && app_stem == raw_stem) {
    return true;
  }
  // AUMID 可能形如 PackageFamily!App 或带路径，退化为包含匹配
  if (!raw_stem.empty() && app.find(raw_stem) != std::wstring::npos) {
    return true;
  }
  return false;
}

// 在线程内同步完成一次 WinRT 调用，避免阻塞平台线程的消息循环
template <typename Body>
void RunOnWorker(Body&& body) {
  std::thread worker([&body]() {
    try {
      winrt::init_apartment(winrt::apartment_type::multi_threaded);
      body();
    } catch (...) {
      // WinRT 不可用时静默失败，由调用方回退
    }
  });
  worker.join();
}

wmc::GlobalSystemMediaTransportControlsSessionManager RequestManager() {
  try {
    return wmc::GlobalSystemMediaTransportControlsSessionManager::RequestAsync()
        .get();
  } catch (...) {
    return nullptr;
  }
}

}  // namespace

std::vector<MediaSessionSnapshot> ListMediaSessions() {
  std::vector<MediaSessionSnapshot> result;
  RunOnWorker([&result]() {
    auto manager = RequestManager();
    if (!manager) {
      return;
    }
    for (auto const& session : manager.GetSessions()) {
      MediaSessionSnapshot snapshot;
      snapshot.app_id = std::wstring(session.SourceAppUserModelId().c_str());
      try {
        const auto playback = session.GetPlaybackInfo();
        if (playback) {
          snapshot.playing =
              playback.PlaybackStatus() ==
              wmc::GlobalSystemMediaTransportControlsSessionPlaybackStatus::
                  Playing;
        }
      } catch (...) {
      }
      result.push_back(std::move(snapshot));
    }
  });
  return result;
}

bool SendMediaCommand(const std::wstring& process_name, MediaAction action) {
  bool applied = false;
  RunOnWorker([&applied, &process_name, action]() {
    auto manager = RequestManager();
    if (!manager) {
      return;
    }
    wmc::GlobalSystemMediaTransportControlsSession target = nullptr;
    for (auto const& session : manager.GetSessions()) {
      const std::wstring app_id(session.SourceAppUserModelId().c_str());
      if (MatchesProcess(app_id, process_name)) {
        target = session;
        break;
      }
    }
    if (!target) {
      return;
    }
    try {
      if (action == kMediaPause) {
        applied = target.TryPauseAsync().get();
      } else if (action == kMediaPlay) {
        applied = target.TryPlayAsync().get();
      } else {
        applied = target.TryTogglePlayPauseAsync().get();
      }
    } catch (...) {
      applied = false;
    }
  });
  return applied;
}
