#ifndef RUNNER_PROCESS_INFO_H_
#define RUNNER_PROCESS_INFO_H_

#include <windows.h>

#include <cstdint>
#include <string>
#include <vector>

// 按进程名（如 MyDouyin.exe）查找正在运行的进程 PID，未找到返回 0
DWORD FindPidByProcessName(const std::wstring& process_name);

// 从可执行文件提取图标，输出 32 位 BGRA 像素（自上而下排列，可直接交给
// Flutter 的 PixelFormat.bgra8888 解码）。成功返回 true。
bool ExtractProcessIcon(const std::wstring& exe_path, int desired_size,
                        std::vector<uint8_t>* out_pixels, int* out_width,
                        int* out_height);

// 激活某进程的主窗口并置前（等同任务切换），成功返回 true
bool ActivateProcessWindow(const std::wstring& process_name, DWORD pid);

// 把某进程的主窗口最小化（已经最小化也算成功），成功返回 true
bool MinimizeProcessWindow(const std::wstring& process_name, DWORD pid);

#endif  // RUNNER_PROCESS_INFO_H_
