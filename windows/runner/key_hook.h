#ifndef RUNNER_KEY_HOOK_H_
#define RUNNER_KEY_HOOK_H_

#include <windows.h>

#include <functional>
#include <set>
#include <vector>

// One "function key + second key" combination.
// fn_vk is held down while key_vk is pressed -> the action with `id` fires.
struct FnComboSpec {
  int fn_vk = 0;
  int key_vk = 0;
  int id = 0;
};

// Low level keyboard hook used by mode 2.
// RegisterHotKey can only use real modifier keys, so "F9 + [" style groups are
// detected here: the hook keeps track of which keys are physically held and
// swallows the second key press when it belongs to a registered group.
class KeyHook {
 public:
  using Callback = std::function<void(int id, int vk)>;

  KeyHook() = default;
  ~KeyHook();

  bool Initialize();
  void Shutdown();

  void Apply(const std::vector<FnComboSpec>& combos);
  void Clear();

  void set_on_trigger(Callback callback) { on_trigger_ = std::move(callback); }

 private:
  static LRESULT CALLBACK Proc(int code, WPARAM wparam, LPARAM lparam);

  static KeyHook* instance_;

  HHOOK hook_ = nullptr;
  Callback on_trigger_;
  std::vector<FnComboSpec> combos_;
  std::set<int> held_;
  std::set<int> swallowed_;
};

#endif  // RUNNER_KEY_HOOK_H_
