import '../i18n/i18n.dart';
/// 系统自带、不属于「用户软件」的进程名（不参与绑定）
const Set<String> kSystemProcessNames = {
  'audiodg.exe',
  'svchost.exe',
  'dllhost.exe',
  'backgroundtaskhost.exe',
  'runtimebroker.exe',
  'conhost.exe',
  'sihost.exe',
  'taskhostw.exe',
  'systemsettings.exe',
  'startmenuexperiencehost.exe',
  'searchhost.exe',
  'textinputhost.exe',
  'widgetservice.exe',
  'widgetboard.exe',
  'applicationframehost.exe',
  'lockapp.exe',
  'shellexperiencehost.exe',
};

/// 系统当前存在音频会话的进程信息
class AudioSessionInfo {
  final int pid;

  /// 进程名，例如 r5apex_dx12.exe
  final String processName;

  /// 完整可执行文件路径（可能为空）
  final String exePath;

  /// 音频会话显示名
  final String displayName;

  /// 当前会话音量 0-100
  final double volume;

  final bool muted;

  /// 是否为系统声音（PID = 0 的会话）
  final bool isSystemSounds;

  const AudioSessionInfo({
    required this.pid,
    required this.processName,
    required this.exePath,
    required this.displayName,
    required this.volume,
    required this.muted,
    required this.isSystemSounds,
  });

  factory AudioSessionInfo.fromMap(Map<dynamic, dynamic> map) {
    return AudioSessionInfo(
      pid: (map['pid'] as num?)?.toInt() ?? 0,
      processName: (map['processName'] as String?) ?? '',
      exePath: (map['exePath'] as String?) ?? '',
      displayName: (map['displayName'] as String?) ?? '',
      volume: ((map['volume'] as num?)?.toDouble() ?? 0) * 100,
      muted: (map['muted'] as bool?) ?? false,
      isSystemSounds: (map['isSystemSounds'] as bool?) ?? false,
    );
  }

  /// 是否属于「真正的用户软件」——系统声音、dll 资源会话、系统进程都排除
  bool get isUserProgram {
    if (isSystemSounds || pid <= 0) return false;
    final name = processName.toLowerCase();
    if (name.isEmpty || !name.endsWith('.exe')) return false;
    final path = exePath.toLowerCase();
    if (path.isEmpty || !path.endsWith('.exe')) return false;
    if (kSystemProcessNames.contains(name)) return false;
    // 形如 %SystemRoot%\System32\AudioSrv.Dll,-202 的系统资源会话
    if (displayName.toLowerCase().contains('.dll')) return false;
    return true;
  }

  String get title {
    if (isSystemSounds) return t('audio.system');
    return processName.isNotEmpty ? processName : 'PID $pid';
  }

  String get subtitle {
    final parts = <String>[];
    if (!isSystemSounds) parts.add('PID $pid');
    if (displayName.isNotEmpty && displayName != processName) {
      parts.add(displayName);
    }
    if (muted) parts.add(t('audio.muted'));
    return parts.join('  ·  ');
  }
}
