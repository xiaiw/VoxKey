#ifndef RUNNER_TRAY_ICON_H_
#define RUNNER_TRAY_ICON_H_

#include <windows.h>

#include <string>

// 托盘图标（通知区域）回调消息，发到内部隐藏宿主窗口
constexpr UINT kTrayCallbackMessage = WM_APP + 0x51;

// 菜单 / 按钮命令 ID
constexpr UINT kCmdShowMainWindow = 0x8A01;
constexpr UINT kCmdExitApp = 0x8A02;
constexpr UINT kThumbButtonExit = 0x8B01;

// THBN_CLICKED（避免额外包含 shobjidl）
constexpr WORD kThumbButtonClicked = 0x1800;

// 创建隐藏宿主窗口 + 托盘图标 + 任务栏缩略图「退出」按钮
bool InitializeTrayIcon(HWND main_window);

// 移除托盘图标、缩略图按钮并销毁宿主窗口
void DestroyTrayIcon();

// 恢复并前置主窗口
void RestoreMainWindow();

// 切换托盘菜单 / 提示文案的语言（zh_CN / zh_TW / en / ja / ko）
void SetTrayUiLanguage(const std::wstring& code);

// 走正常退出路径：销毁主窗口 -> WM_DESTROY -> PostQuitMessage
// 消息循环结束后 main.cpp 会执行 RestoreManagedVolumes()
void RequestAppExit();

#endif  // RUNNER_TRAY_ICON_H_
