#ifndef RUNNER_MEDIA_CONTROL_H_
#define RUNNER_MEDIA_CONTROL_H_

#include <string>
#include <vector>

// 系统媒体会话（SMTC）快照
struct MediaSessionSnapshot {
  std::wstring app_id;  // AUMID，Win32 程序通常就是 exe 文件名
  std::wstring title;
  bool playing = false;
};

enum MediaAction {
  kMediaPause = 0,
  kMediaPlay = 1,
  kMediaToggle = 2,
};

// 枚举系统媒体会话（GSMTC）。工作在线程内完成，失败返回空列表。
std::vector<MediaSessionSnapshot> ListMediaSessions();

// 对指定进程的媒体会话下发播放控制命令
bool SendMediaCommand(const std::wstring& process_name, MediaAction action);

#endif  // RUNNER_MEDIA_CONTROL_H_
