#ifndef RUNNER_OVERLAY_WINDOW_H_
#define RUNNER_OVERLAY_WINDOW_H_

#include <windows.h>

#include <string>

// 在屏幕「水平居中、垂直靠下（约 72% 处）」弹出一个置顶提示浮窗。
//
// 该窗口是独立的系统级置顶窗口（WS_EX_TOPMOST / WS_EX_TOOLWINDOW /
// WS_EX_NOACTIVATE），即使主窗口已最小化也能显示，1.5 秒后自动淡出。
//   primary   —— 高亮行，例如「Folia.exe 已置前 · 音量 100%」
//   secondary —— 次要行，例如「r5apex_dx12.exe 已最小化 · 音量 0%」
//   note      —— 可选补充行，例如「（已暂停播放 r5apex_dx12.exe）」
void ShowSwitchOverlay(HWND owner, const std::wstring& primary,
                       const std::wstring& secondary, const std::wstring& note);

// 关闭并销毁浮窗（进程退出前调用，避免残留窗口）
void DestroySwitchOverlay();

#endif  // RUNNER_OVERLAY_WINDOW_H_
