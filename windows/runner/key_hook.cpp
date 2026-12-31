#include "key_hook.h"

KeyHook* KeyHook::instance_ = nullptr;

KeyHook::~KeyHook() { Shutdown(); }

bool KeyHook::Initialize() {
  if (hook_ != nullptr) {
    return true;
  }
  instance_ = this;
  hook_ = ::SetWindowsHookExW(WH_KEYBOARD_LL, &KeyHook::Proc,
                              ::GetModuleHandleW(nullptr), 0);
  if (hook_ == nullptr) {
    instance_ = nullptr;
    return false;
  }
  return true;
}

void KeyHook::Shutdown() {
  if (hook_ != nullptr) {
    ::UnhookWindowsHookEx(hook_);
    hook_ = nullptr;
  }
  combos_.clear();
  held_.clear();
  swallowed_.clear();
  on_trigger_ = nullptr;
  if (instance_ == this) {
    instance_ = nullptr;
  }
}

void KeyHook::Apply(const std::vector<FnComboSpec>& combos) {
  combos_.clear();
  for (const auto& item : combos) {
    if (item.fn_vk <= 0 || item.key_vk <= 0 || item.fn_vk == item.key_vk) {
      continue;
    }
    combos_.push_back(item);
  }
}

void KeyHook::Clear() { combos_.clear(); }

LRESULT CALLBACK KeyHook::Proc(int code, WPARAM wparam, LPARAM lparam) {
  KeyHook* self = instance_;
  if (code != HC_ACTION || self == nullptr) {
    return ::CallNextHookEx(nullptr, code, wparam, lparam);
  }

  auto* info = reinterpret_cast<KBDLLHOOKSTRUCT*>(lparam);
  const int vk = static_cast<int>(info->vkCode);
  const bool is_down = (wparam == WM_KEYDOWN || wparam == WM_SYSKEYDOWN);
  const bool is_up = (wparam == WM_KEYUP || wparam == WM_SYSKEYUP);

  if (is_down) {
    // A second key pressed while its group's function key is held.
    for (const auto& combo : self->combos_) {
      if (combo.key_vk != vk) continue;
      if (self->held_.find(combo.fn_vk) == self->held_.end()) continue;
      self->swallowed_.insert(vk);
      if (self->on_trigger_) {
        self->on_trigger_(combo.id, vk);
      }
      return 1;  // swallow: the target program should not see this key
    }
    self->held_.insert(vk);
    // Safety valve: a missed key-up should not keep keys "held" forever.
    if (self->held_.size() > 6) self->held_.clear();
  } else if (is_up) {
    if (self->swallowed_.find(vk) != self->swallowed_.end()) {
      self->swallowed_.erase(vk);
      return 1;
    }
    self->held_.erase(vk);
  }

  return ::CallNextHookEx(self->hook_, code, wparam, lparam);
}
