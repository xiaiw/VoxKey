#ifndef RUNNER_WINDOW_PROCESSES_H_
#define RUNNER_WINDOW_PROCESSES_H_

#include <vector>

#include "audio_sessions.h"

// 枚举当前拥有可见窗口的桌面程序进程（不管此刻有没有发声），
// 供「检测到正在运行的程序」弹窗使用。
// 系统进程、无窗口的后台服务进程与本程序自身会被过滤掉。
std::vector<AudioSessionSnapshot> EnumerateWindowProcesses();

#endif  // RUNNER_WINDOW_PROCESSES_H_
