import 'hotkey.dart';
import '../i18n/i18n.dart';

/// 模式 1：一个按键绑定两个程序，每按一次在两个状态之间循环互换
///
/// 语义：A 处于高预设时 B 处于低预设；按下一次键两者互换，
/// 再按一次又换回去，如此往复。程序各自使用自己的高/低预设值。
class KeyPair {
  /// 触发键（为空表示尚未绑定按键）
  HotkeyCombo? key;

  /// 程序 A 的进程名
  String? a;

  /// 程序 B 的进程名
  String? b;

  /// 程序 A 当前是否处于高预设（B 恒为相反状态）
  ///
  /// 初始为 true：第一次按键会切换成「A 低、B 高」，与用户示例一致。
  bool aHigh;

  KeyPair({
    this.key,
    this.a,
    this.b,
    this.aHigh = true,
  });

  /// 是否已选满两个不同程序
  bool get hasTwo =>
      a != null &&
      b != null &&
      a!.isNotEmpty &&
      b!.isNotEmpty &&
      a!.toLowerCase() != b!.toLowerCase();

  /// 有可用按键且两个程序都选好时才算可用
  bool get isBound => key != null && key!.isValid && hasTwo;

  String get keyLabel => key == null ? t('common.notBound') : key!.label;

  /// 去掉 .exe 的短名
  static String shortName(String processName) {
    final lower = processName.toLowerCase();
    if (lower.endsWith('.exe')) {
      return processName.substring(0, processName.length - 4);
    }
    return processName;
  }

  /// 形如「MyDouyin ⇄ steam」
  String get summary {
    if (!hasTwo) return t('common.noTwo');
    return '${shortName(a!)} ⇄ ${shortName(b!)}';
  }

  /// 该程序是否在本按键对里
  bool contains(String processName) {
    final lower = processName.toLowerCase();
    return (a != null && a!.toLowerCase() == lower) ||
        (b != null && b!.toLowerCase() == lower);
  }

  /// 把已不存在的程序从槽位里移除
  void dropProcess(String processName) {
    final lower = processName.toLowerCase();
    if (a != null && a!.toLowerCase() == lower) a = null;
    if (b != null && b!.toLowerCase() == lower) b = null;
  }

  Map<String, dynamic> toJson() => {
        'key': key?.toJson(),
        'a': a,
        'b': b,
        'aHigh': aHigh,
      };

  static KeyPair? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final a = (raw['a'] as String?)?.trim();
    final b = (raw['b'] as String?)?.trim();
    if ((a == null || a.isEmpty) && (b == null || b.isEmpty)) return null;
    return KeyPair(
      key: HotkeyCombo.fromJson(raw['key']),
      a: (a == null || a.isEmpty) ? null : a,
      b: (b == null || b.isEmpty) ? null : b,
      aHigh: (raw['aHigh'] as bool?) ?? true,
    );
  }
}
