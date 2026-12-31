import 'hotkey.dart';

/// 单个程序的音量绑定配置
class AppBinding {
  /// 绑定的进程名（如 r5apex_dx12.exe），跨启动稳定
  String processName;

  /// 展示名（默认同进程名）
  String displayName;

  /// 高音预设 0-100
  double highPreset;

  /// 低音预设 0-100
  double lowPreset;

  /// 模式 2：功能键（与减音键 / 加音键组合成实际热键）
  HotkeyCombo? fnKey;

  /// 模式 2：加音键（功能键 + 这个键 = 升一档）
  HotkeyCombo? upKey;

  /// 模式 2：减音键（功能键 + 这个键 = 降一档）
  HotkeyCombo? downKey;

  /// 当前音量 0-100（运行时由会话同步）
  double volume;

  /// 当前处于高预设（true）还是低预设（false）
  bool isHigh;

  /// 低预设为 0% 时是否自动暂停该程序的播放（媒体类程序可勾选）
  bool autoPauseOnZero;

  AppBinding({
    required this.processName,
    String? displayName,
    this.highPreset = 80,
    this.lowPreset = 30,
    this.fnKey,
    this.upKey,
    this.downKey,
    this.volume = 50,
    this.isHigh = true,
    this.autoPauseOnZero = false,
  }) : displayName = (displayName == null || displayName.isEmpty)
            ? processName
            : displayName;

  /// 当前运行的 PID（由会话同步更新，未运行为 null）
  int? pid;

  /// 进程可执行文件路径（由会话同步更新）
  String exePath = '';

  /// 是否已在系统中找到对应会话
  bool get isOnline => pid != null;

  Map<String, dynamic> toJson() => {
        'processName': processName,
        'displayName': displayName,
        'highPreset': highPreset,
        'lowPreset': lowPreset,
        'fnKey': fnKey?.toJson(),
        'upKey': upKey?.toJson(),
        'downKey': downKey?.toJson(),
        'volume': volume,
        'isHigh': isHigh,
        'autoPauseOnZero': autoPauseOnZero,
      };

  factory AppBinding.fromJson(Map<String, dynamic> json) {
    return AppBinding(
      processName: (json['processName'] as String?) ?? '',
      displayName: (json['displayName'] as String?) ?? '',
      highPreset: (json['highPreset'] as num?)?.toDouble() ?? 80,
      lowPreset: (json['lowPreset'] as num?)?.toDouble() ?? 30,
      fnKey: HotkeyCombo.fromJson(json['fnKey']),
      upKey: HotkeyCombo.fromJson(json['upKey']),
      downKey: HotkeyCombo.fromJson(json['downKey']),
      volume: (json['volume'] as num?)?.toDouble() ?? 50,
      isHigh: (json['isHigh'] as bool?) ?? true,
      autoPauseOnZero: (json['autoPauseOnZero'] as bool?) ?? false,
    );
  }

  /// 模式 2 下三个键是否都配好
  bool get hasFnGroup =>
      fnKey != null && fnKey!.isValid && mode2KeyCount == 2;

  /// 该程序配置好的「功能键 + 第二键」组合数量（最多 2 个）
  int get mode2KeyCount {
    final fn = fnKey;
    if (fn == null || !fn.isValid) return 0;
    var count = 0;
    if (upKey != null && upKey!.isValid) count++;
    if (downKey != null && downKey!.isValid) count++;
    return count;
  }

  /// 模式 1 的按键属于「按键分组」，不在单个绑定上统计
  int keyCount(int mode) => mode == 1 ? 0 : mode2KeyCount;
}
