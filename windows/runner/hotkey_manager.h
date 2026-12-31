#ifndef RUNNER_HOTKEY_MANAGER_H_
#define RUNNER_HOTKEY_MANAGER_H_

#include <windows.h>

#include <functional>
#include <map>
#include <utility>
#include <vector>

// 一个热键：唯一 ID + 虚拟键码 + 修饰键位掩码
// 修饰键位与 Win32 一致：1=Alt、2=Ctrl、4=Shift、8=Win
struct HotkeySpec {
  int id = 0;
  int vk = 0;
  int mods = 0;
};

struct HotkeyRegistrationResult {
  int id = 0;
  int vk = 0;
  int mods = 0;
  bool ok = false;
};

// 基于 RegisterHotKey 的全局热键管理，使用独立 message-only 窗口接收 WM_HOTKEY
class HotkeyManager {
 public:
  HotkeyManager();
  ~HotkeyManager();

  HotkeyManager(const HotkeyManager&) = delete;
  HotkeyManager& operator=(const HotkeyManager&) = delete;

  // 注册窗口类并创建消息窗口，必须在拥有消息循环的线程（主线程）调用
  bool Initialize();
  void Shutdown();

  // 先注销全部旧热键，再按传入的组合键列表重建（支持修饰键组合）
  std::vector<HotkeyRegistrationResult> Apply(
      const std::vector<HotkeySpec>& hotkeys);

  // 注销全部热键
  void Clear();

  // 探测组合键是否已被系统或其他程序占用，返回被占用的组合键
  std::vector<HotkeySpec> Probe(const std::vector<HotkeySpec>& keys);

  void set_on_hotkey(std::function<void(int id, int vk)> callback) {
    on_hotkey_ = std::move(callback);
  }

  int registered_count() const {
    return static_cast<int>(id_to_spec_.size());
  }

 private:
  static LRESULT CALLBACK WndProc(HWND hwnd, UINT message, WPARAM wparam,
                                  LPARAM lparam);

  HWND CreateMessageWindow();
  void UnregisterAll();

  HWND hwnd_ = nullptr;
  bool class_registered_ = false;
  std::map<int, HotkeySpec> id_to_spec_;
  std::function<void(int, int)> on_hotkey_;
};

#endif  // RUNNER_HOTKEY_MANAGER_H_
