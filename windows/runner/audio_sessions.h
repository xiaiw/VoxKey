#ifndef RUNNER_AUDIO_SESSIONS_H_
#define RUNNER_AUDIO_SESSIONS_H_

#include <windows.h>

#include <string>
#include <vector>

// 一次 WASAPI 音频会话快照
struct AudioSessionSnapshot {
  DWORD pid = 0;
  std::wstring process_name;  // 例如 r5apex_dx12.exe
  std::wstring exe_path;      // 完整路径，可能为空
  std::wstring display_name;  // 会话显示名，可能为空
  float volume = 1.0f;        // 0.0 - 1.0
  bool muted = false;
  bool system_sounds = false;  // PID == 0 的系统声音会话
};

// 枚举默认播放设备上的全部音频会话
std::vector<AudioSessionSnapshot> EnumerateAudioSessions();

// 按 PID（优先）或进程名（回退）设置会话音量；volume 取值 0.0 - 1.0
bool SetSessionVolume(DWORD pid, const std::wstring& process_name, float volume);

// 本工具调过音量的进程名（退出时用来恢复默认音量）
void RememberManagedProcess(const std::wstring& process_name);

// 把本工具管理过的所有程序音量还原成「被改动之前」的值，返回恢复成功的进程数
int RestoreManagedVolumes();

// 把单个程序还原成被改动之前的音量；成功时 out_volume 带出还原后的值（0-1）
// 只改音量，不碰播放状态：媒体程序该暂停还暂停
bool RestoreOriginalVolume(const std::wstring& process_name, float* out_volume);

// 读出某个程序「被改动之前」的音量记录但不消费它（0-1）；没有记录返回 false
bool PeekOriginalVolume(const std::wstring& process_name, float* out_volume);

// 程序退出、会话消失后，等它重新启动时把音量补设成 target（0-1）
// 补设过程不会被记成新的「原值」，也不会把它加进退出时需要恢复的名单
bool ApplyVolumeRestore(const std::wstring& process_name, float target);

// 这个程序是否还在运行（优先按 PID，PID 对不上时按进程名扫描）
bool IsProcessRunning(DWORD pid, const std::wstring& process_name);

// 按 PID（优先）或进程名（回退）设置会话静音
bool SetSessionMute(DWORD pid, const std::wstring& process_name, bool muted);

// 读取会话当前音量与静音状态
bool GetSessionVolume(DWORD pid, const std::wstring& process_name, float* out_volume,
                      bool* out_muted);

// 查询 PID 对应的可执行文件全路径（失败返回空串）
std::wstring ProcessImagePath(DWORD pid);

// 从全路径中提取文件名
std::wstring FileNameOf(const std::wstring& path);

#endif  // RUNNER_AUDIO_SESSIONS_H_
