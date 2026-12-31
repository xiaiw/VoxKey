#include "hotkey_manager.h"

#ifndef MOD_NOREPEAT
#define MOD_NOREPEAT 0x4000
#endif

namespace {

constexpr wchar_t kWindowClassName[] = L"VoxKeyHotkeyMessageWindow";
constexpr int kProbeIdBase = 900000;

// 只保留 RegisterHotKey 认识的修饰键位
int NormalizeMods(int mods) {
  return mods & (MOD_ALT | MOD_CONTROL | MOD_SHIFT | MOD_WIN);
}

bool SameCombo(const HotkeySpec& a, const HotkeySpec& b) {
  return a.vk == b.vk && NormalizeMods(a.mods) == NormalizeMods(b.mods);
}

}  // namespace

HotkeyManager::HotkeyManager() = default;

HotkeyManager::~HotkeyManager() {
  Shutdown();
}

bool HotkeyManager::Initialize() {
  if (hwnd_ != nullptr && ::IsWindow(hwnd_)) {
    return true;
  }

  HINSTANCE instance = ::GetModuleHandleW(nullptr);

  if (!class_registered_) {
    WNDCLASSEXW wc = {};
    wc.cbSize = sizeof(WNDCLASSEXW);
    wc.lpfnWndProc = &HotkeyManager::WndProc;
    wc.hInstance = instance;
    wc.lpszClassName = kWindowClassName;
    if (::RegisterClassExW(&wc) == 0 &&
        ::GetLastError() != ERROR_CLASS_ALREADY_EXISTS) {
      return false;
    }
    class_registered_ = true;
  }

  hwnd_ = CreateMessageWindow();
  return hwnd_ != nullptr;
}

HWND HotkeyManager::CreateMessageWindow() {
  HWND window = ::CreateWindowExW(0, kWindowClassName, L"", 0, 0, 0, 0, 0,
                                  HWND_MESSAGE, nullptr,
                                  ::GetModuleHandleW(nullptr), this);
  return window;
}

void HotkeyManager::Shutdown() {
  UnregisterAll();
  if (hwnd_ != nullptr) {
    ::DestroyWindow(hwnd_);
    hwnd_ = nullptr;
  }
  if (class_registered_) {
    ::UnregisterClassW(kWindowClassName, ::GetModuleHandleW(nullptr));
    class_registered_ = false;
  }
  on_hotkey_ = nullptr;
}

void HotkeyManager::UnregisterAll() {
  if (hwnd_ == nullptr) {
    id_to_spec_.clear();
    return;
  }
  for (const auto& entry : id_to_spec_) {
    ::UnregisterHotKey(hwnd_, entry.first);
  }
  id_to_spec_.clear();
}

void HotkeyManager::Clear() {
  UnregisterAll();
}

std::vector<HotkeyRegistrationResult> HotkeyManager::Apply(
    const std::vector<HotkeySpec>& hotkeys) {
  std::vector<HotkeyRegistrationResult> results;
  if (!Initialize()) {
    for (const auto& item : hotkeys) {
      HotkeyRegistrationResult result;
      result.id = item.id;
      result.vk = item.vk;
      result.mods = NormalizeMods(item.mods);
      result.ok = false;
      results.push_back(result);
    }
    return results;
  }

  UnregisterAll();

  for (const auto& item : hotkeys) {
    HotkeyRegistrationResult result;
    result.id = item.id;
    result.vk = item.vk;
    result.mods = NormalizeMods(item.mods);

    // 同一组合键只需要成功注册一次，重复注册会失败
    bool duplicate = false;
    for (const auto& existing : id_to_spec_) {
      if (SameCombo(existing.second, item)) {
        duplicate = true;
        break;
      }
    }

    if (duplicate || item.vk <= 0) {
      result.ok = false;
      results.push_back(result);
      continue;
    }

    const UINT mods = static_cast<UINT>(result.mods) | MOD_NOREPEAT;
    if (::RegisterHotKey(hwnd_, item.id, mods, static_cast<UINT>(item.vk))) {
      id_to_spec_[item.id] = result.mods == item.mods
                                 ? item
                                 : HotkeySpec{item.id, item.vk, result.mods};
      result.ok = true;
    } else {
      result.ok = false;
    }
    results.push_back(result);
  }

  return results;
}

std::vector<HotkeySpec> HotkeyManager::Probe(const std::vector<HotkeySpec>& keys) {
  std::vector<HotkeySpec> occupied;
  if (!Initialize()) {
    return occupied;
  }

  int index = 0;
  for (const auto& key : keys) {
    if (key.vk <= 0) {
      continue;
    }
    const UINT mods = static_cast<UINT>(NormalizeMods(key.mods)) | MOD_NOREPEAT;
    const int probe_id = kProbeIdBase + index++;
    if (::RegisterHotKey(hwnd_, probe_id, mods, static_cast<UINT>(key.vk))) {
      // 注册成功说明当前可用，立刻释放
      ::UnregisterHotKey(hwnd_, probe_id);
    } else {
      HotkeySpec spec;
      spec.id = 0;
      spec.vk = key.vk;
      spec.mods = NormalizeMods(key.mods);
      occupied.push_back(spec);
    }
  }
  return occupied;
}

LRESULT CALLBACK HotkeyManager::WndProc(HWND hwnd, UINT message,
                                        WPARAM wparam, LPARAM lparam) {
  if (message == WM_NCCREATE) {
    auto* create = reinterpret_cast<CREATESTRUCTW*>(lparam);
    ::SetWindowLongPtrW(hwnd, GWLP_USERDATA,
                        reinterpret_cast<LONG_PTR>(create->lpCreateParams));
    return ::DefWindowProcW(hwnd, message, wparam, lparam);
  }

  auto* self =
      reinterpret_cast<HotkeyManager*>(::GetWindowLongPtrW(hwnd, GWLP_USERDATA));

  if (message == WM_HOTKEY && self != nullptr) {
    int id = static_cast<int>(wparam);
    int vk = static_cast<int>(LOWORD(lparam));
    if (self->on_hotkey_) {
      self->on_hotkey_(id, vk);
    }
    return 0;
  }

  return ::DefWindowProcW(hwnd, message, wparam, lparam);
}
