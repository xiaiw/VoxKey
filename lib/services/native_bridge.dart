import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../i18n/i18n.dart';
import '../models/audio_session.dart';
import '../models/hotkey.dart';

/// 热键注册结果
class HotkeyResult {
  final int id;
  final HotkeyCombo combo;
  final bool ok;
  const HotkeyResult(this.id, this.combo, this.ok);
}

/// 模式 2 的「功能键 + 第二键」分组（由原生键盘钩子识别）
class FnCombo {
  final int fnVk;
  final int keyVk;
  final int id;
  const FnCombo(this.fnVk, this.keyVk, this.id);
}

/// 热键触发事件
class HotkeyEvent {
  final int id;
  final int vk;
  const HotkeyEvent(this.id, this.vk);
}

/// 从 exe 提取出来的图标位图（BGRA，自上而下）
class ProcessIcon {
  final int width;
  final int height;
  final Uint8List bytes;
  const ProcessIcon(this.width, this.height, this.bytes);
}

/// 系统媒体会话（SMTC）
class MediaSessionInfo {
  final String appId;
  final String title;
  final bool playing;
  const MediaSessionInfo(this.appId, this.title, this.playing);
}

/// 媒体控制动作
class MediaCommand {
  static const int pause = 0;
  static const int play = 1;
  static const int toggle = 2;
}

/// 原生层（C++）桥接：WASAPI 会话音量 + RegisterHotKey 全局热键 + 其它系统能力
class NativeBridge {
  static const MethodChannel _method = MethodChannel('voxkey/native');
  static const EventChannel _event = EventChannel('voxkey/hotkey');

  static bool get isWindows => Platform.isWindows;

  /// 枚举当前有音频会话的进程
  static Future<List<AudioSessionInfo>> listSessions() async {
    if (!isWindows) return const [];
    try {
      final raw = await _method.invokeMethod<List<dynamic>>('listSessions');
      if (raw == null) return const [];
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map(AudioSessionInfo.fromMap)
          .toList();
    } on PlatformException catch (e) {
      throw NativeException(t('err.enumSessions', {'err': e.message ?? e.code}));
    } on MissingPluginException {
      throw NativeException(t('err.nativeMissing'));
    }
  }

  /// 枚举当前有可见窗口的桌面程序（不要求正在发声）
  static Future<List<AudioSessionInfo>> listProcesses() async {
    if (!isWindows) return const [];
    try {
      final raw = await _method.invokeMethod<List<dynamic>>('listProcesses');
      if (raw == null) return const [];
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map(AudioSessionInfo.fromMap)
          .toList();
    } on PlatformException catch (e) {
      throw NativeException(t('err.enumProcesses', {'err': e.message ?? e.code}));
    } on MissingPluginException {
      throw NativeException(t('err.nativeMissing'));
    }
  }

  /// 按 PID 设置会话音量（percent 0-100）
  /// [processName] 用于 PID 失效（进程重启）时按进程名回退匹配
  static Future<bool> setVolume(
    int pid,
    double percent, {
    String? processName,
  }) async {
    if (!isWindows) return false;
    try {
      final ok = await _method.invokeMethod<bool>('setVolume', {
        'pid': pid,
        'volume': (percent.clamp(0.0, 100.0)) / 100.0,
        'processName': ?processName,
      });
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 读取某 PID 当前会话音量（percent 0-100）
  static Future<double?> getVolume(int pid) async {
    if (!isWindows) return null;
    try {
      final v = await _method.invokeMethod<double>('getVolume', {'pid': pid});
      if (v == null) return null;
      return v * 100;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// 静音/取消静音
  static Future<bool> setMute(int pid, bool muted) async {
    if (!isWindows) return false;
    try {
      final ok = await _method.invokeMethod<bool>('setMute', {
        'pid': pid,
        'muted': muted,
      });
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 把某个程序还原成「被本工具改动之前」的音量（percent 0-100）
  ///
  /// 只改音量，不动播放状态：媒体程序原来暂停就还是暂停。
  /// 返回还原后的音量；没有记录或程序已退出时返回 null。
  static Future<double?> restoreVolume(String processName) async {
    if (!isWindows) return null;
    try {
      final v = await _method.invokeMethod<double>('restoreVolume', {
        'processName': processName,
      });
      return v;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// 读出某个程序「被改动之前」的音量（percent 0-100，读后记录仍保留）
  ///
  /// 程序已经退出、会话跟着消失时用：这时候音量设不回去，
  /// 只能等它下次启动时用 [applyVolumeRestore] 补设。
  static Future<double?> originalVolume(String processName) async {
    if (!isWindows) return null;
    try {
      final v = await _method.invokeMethod<double>('originalVolume', {
        'processName': processName,
      });
      return v;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// 程序重新启动后，把被压低的音量补设成 [percent]（0-100）
  static Future<bool> applyVolumeRestore(
    String processName,
    double percent,
  ) async {
    if (!isWindows) return false;
    try {
      final ok = await _method.invokeMethod<bool>('applyVolumeRestore', {
        'processName': processName,
        'volume': (percent.clamp(0.0, 100.0)) / 100.0,
      });
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 绑定的程序还在运行吗（用来发现「程序已经被关掉了」）
  static Future<bool> isProcessRunning(
    String processName, {
    int? pid,
  }) async {
    if (!isWindows) return false;
    try {
      final alive = await _method.invokeMethod<bool>('isProcessRunning', {
        'pid': pid ?? 0,
        'processName': processName,
      });
      return alive ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 重建全部全局热键：[热键ID -> 组合键]（支持修饰键）
  static Future<List<HotkeyResult>> applyHotkeys(
      Map<int, HotkeyCombo> hotkeys) async {
    if (!isWindows) return const [];
    try {
      final list = hotkeys.entries
          .map((e) => {'id': e.key, 'vk': e.value.vk, 'mods': e.value.mods})
          .toList(growable: false);
      final raw = await _method.invokeMethod<List<dynamic>>(
        'applyHotkeys',
        {'hotkeys': list},
      );
      if (raw == null) return const [];
      return raw.whereType<Map<dynamic, dynamic>>().map((m) {
        return HotkeyResult(
          (m['id'] as num?)?.toInt() ?? 0,
          HotkeyCombo(
            (m['vk'] as num?)?.toInt() ?? 0,
            mods: (m['mods'] as num?)?.toInt() ?? 0,
          ),
          (m['ok'] as bool?) ?? false,
        );
      }).toList();
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  /// 应用模式 2 的「功能键 + 第二键」分组，返回原生层接受的分组数量
  static Future<int> applyFnCombos(List<FnCombo> combos) async {
    if (!isWindows) return 0;
    try {
      final list = combos
          .map((c) => {'fn': c.fnVk, 'key': c.keyVk, 'id': c.id})
          .toList(growable: false);
      final count = await _method.invokeMethod<int>(
        'applyFnCombos',
        {'combos': list},
      );
      return count ?? 0;
    } on PlatformException {
      return 0;
    } on MissingPluginException {
      return 0;
    }
  }

  /// 注销全部热键
  static Future<void> clearHotkeys() async {
    if (!isWindows) return;
    try {
      await _method.invokeMethod<void>('clearHotkeys');
    } on PlatformException {
      // 忽略
    } on MissingPluginException {
      // 忽略
    }
  }

  /// 探测组合键是否被系统或其他程序占用，返回被占用的组合键
  static Future<List<HotkeyCombo>> probeKeys(
      List<HotkeyCombo> keys) async {
    if (!isWindows) return const [];
    try {
      final list = keys
          .where((k) => k.isValid)
          .map((k) => {'vk': k.vk, 'mods': k.mods})
          .toList(growable: false);
      final raw = await _method.invokeMethod<List<dynamic>>(
        'probeKeys',
        {'keys': list},
      );
      if (raw == null) return const [];
      return raw.whereType<Map<dynamic, dynamic>>().map((m) {
        return HotkeyCombo(
          (m['vk'] as num?)?.toInt() ?? 0,
          mods: (m['mods'] as num?)?.toInt() ?? 0,
        );
      }).toList();
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  /// 从可执行文件提取图标，失败返回 null（由调用方用占位图标兜底）
  static Future<ProcessIcon?> processIcon(String exePath,
      {int size = 32}) async {
    if (!isWindows || exePath.isEmpty) return null;
    try {
      final raw = await _method.invokeMethod<Map<dynamic, dynamic>>(
        'processIcon',
        {'exePath': exePath, 'size': size},
      );
      if (raw == null) return null;
      final bytes = raw['bytes'];
      if (bytes is! Uint8List) return null;
      return ProcessIcon(
        (raw['width'] as num?)?.toInt() ?? 0,
        (raw['height'] as num?)?.toInt() ?? 0,
        bytes,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// 把某进程的主窗口激活并置前
  static Future<bool> activateWindow(String processName, {int? pid}) async {
    if (!isWindows) return false;
    try {
      final ok = await _method.invokeMethod<bool>('activateWindow', {
        'processName': processName,
        'pid': pid ?? 0,
      });
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 把某进程的主窗口最小化（已最小化也算成功）
  static Future<bool> minimizeProcessWindow(String processName,
      {int? pid}) async {
    if (!isWindows) return false;
    try {
      final ok = await _method.invokeMethod<bool>('minimizeWindow', {
        'processName': processName,
        'pid': pid ?? 0,
      });
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 最小化 VoxKey 主窗口（不是关闭）
  static Future<void> minimizeMainWindow() async {
    if (!isWindows) return;
    try {
      await _method.invokeMethod<void>('minimizeMainWindow');
    } on PlatformException {
      // 忽略
    } on MissingPluginException {
      // 忽略
    }
  }

  /// 在屏幕中下方弹出置顶的切换提示浮窗（1.5 秒后淡出）
  static Future<void> showSwitchOverlay({
    required String primary,
    String secondary = '',
    String note = '',
  }) async {
    if (!isWindows) return;
    try {
      await _method.invokeMethod<void>('showSwitchOverlay', {
        'primary': primary,
        'secondary': secondary,
        'note': note,
      });
    } on PlatformException {
      // 忽略
    } on MissingPluginException {
      // 忽略
    }
  }

  /// 枚举系统媒体会话（SMTC）
  static Future<List<MediaSessionInfo>> listMediaSessions() async {
    if (!isWindows) return const [];
    try {
      final raw =
          await _method.invokeMethod<List<dynamic>>('listMediaSessions');
      if (raw == null) return const [];
      return raw.whereType<Map<dynamic, dynamic>>().map((m) {
        return MediaSessionInfo(
          (m['appId'] as String?) ?? '',
          (m['title'] as String?) ?? '',
          (m['playing'] as bool?) ?? false,
        );
      }).toList();
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  /// 对指定进程的媒体会话下发播放控制命令
  static Future<bool> mediaControl(String processName, int action) async {
    if (!isWindows) return false;
    try {
      final ok = await _method.invokeMethod<bool>('mediaControl', {
        'processName': processName,
        'action': action,
      });
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 热键按下事件流
  static Stream<HotkeyEvent> hotkeyEvents() {
    if (!isWindows) return const Stream<HotkeyEvent>.empty();
    return _event
        .receiveBroadcastStream()
        .where((e) => e is Map)
        .map((e) {
          final m = e as Map;
          return HotkeyEvent(
            (m['id'] as num?)?.toInt() ?? 0,
            (m['vk'] as num?)?.toInt() ?? 0,
          );
        })
        .handleError((Object _) {});
  }

  static Future<void> setTitle(String title) async {
    if (!isWindows) return;
    try {
      await _method.invokeMethod<void>('setTitle', {'title': title});
    } on PlatformException {
      // 忽略
    } on MissingPluginException {
      // 忽略
    }
  }
  // ---------------- 开机自启（HKCU\Software\Microsoft\Windows\CurrentVersion\Run） ----------------

  /// 读取注册表真实状态：存在名为 VoxKey 的自启项且指向当前 exe 时为 true
  static Future<bool> getAutoStart() async {
    if (!isWindows) return false;
    try {
      final value = await _method.invokeMethod<bool>('getAutoStart');
      return value ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 写入 / 删除自启项，成功返回 true
  static Future<bool> setAutoStart(bool enabled) async {
    if (!isWindows) return false;
    try {
      final value = await _method.invokeMethod<bool>(
        'setAutoStart',
        {'enabled': enabled},
      );
      return value ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  // ---------------- 原生界面文案语言 ----------------

  /// 把界面语言告诉原生层（托盘菜单、托盘提示等）
  static Future<void> setUiLanguage(String code) async {
    if (!isWindows) return;
    try {
      await _method.invokeMethod<void>('setUiLanguage', {'code': code});
    } on PlatformException {
      // 忽略：仅影响托盘文案
    } on MissingPluginException {
      // 忽略
    }
  }

  /// 打开外部链接（更新发布页）
  static Future<bool> openUrl(String url) async {
    if (!isWindows) return false;
    try {
      final value =
          await _method.invokeMethod<bool>('openUrl', {'url': url});
      return value ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

class NativeException implements Exception {
  final String message;
  NativeException(this.message);
  @override
  String toString() => message;
}
