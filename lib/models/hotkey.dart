import '../utils/keyboard_layout.dart';
import '../i18n/i18n.dart';

/// 一个按键组合：虚拟键码 + 修饰键位掩码
///
/// 掩码与 Win32 的 RegisterHotKey 保持一致：1=Alt、2=Ctrl、4=Shift、8=Win
class HotkeyCombo {
  static const int modAlt = 1;
  static const int modCtrl = 2;
  static const int modShift = 4;
  static const int modWin = 8;

  final int vk;
  final int mods;

  const HotkeyCombo(this.vk, {this.mods = 0});

  static const HotkeyCombo empty = HotkeyCombo(0);

  bool get isValid => vk > 0;

  bool get hasMods => mods != 0;

  /// 修饰键名称，如 Ctrl+Alt
  String get modLabel {
    final parts = <String>[];
    if (mods & modCtrl != 0) parts.add('Ctrl');
    if (mods & modAlt != 0) parts.add('Alt');
    if (mods & modShift != 0) parts.add('Shift');
    if (mods & modWin != 0) parts.add('Win');
    return parts.join('+');
  }

  /// 完整标签，如 Ctrl+【、F9
  String get label {
    if (!isValid) return t('common.notBound');
    final base = vkLabel(vk);
    return hasMods ? '$modLabel+$base' : base;
  }

  /// 键盘图上叠加的小徽标（空串表示无修饰键）
  String get badge => hasMods ? modLabel : '';

  /// 唯一标识，用于占用集合
  String get id => '$mods:$vk';

  Map<String, dynamic> toJson() => {'vk': vk, 'mods': mods};

  static HotkeyCombo? fromJson(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) {
      final vk = raw.toInt();
      return vk > 0 ? HotkeyCombo(vk) : null;
    }
    if (raw is Map) {
      final vk = (raw['vk'] as num?)?.toInt() ?? 0;
      final mods = (raw['mods'] as num?)?.toInt() ?? 0;
      if (vk <= 0) return null;
      return HotkeyCombo(vk, mods: mods);
    }
    return null;
  }

  /// 切换某个修饰键位后的新组合
  HotkeyCombo toggleMod(int flag) => HotkeyCombo(vk, mods: mods ^ flag);

  HotkeyCombo withVk(int newVk) => HotkeyCombo(newVk, mods: mods);

  @override
  bool operator ==(Object other) =>
      other is HotkeyCombo && other.vk == vk && other.mods == mods;

  @override
  int get hashCode => Object.hash(vk, mods);

  @override
  String toString() => label;
}
