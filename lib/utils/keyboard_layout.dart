/// 全键盘布局定义（用于键盘图可视化与热键绑定）
///
/// 设计尺寸：键宽/键高 = 1 单位，主键区 15 单位宽，右侧编辑簇 3 单位、小键盘 4 单位。
library;

class KeyDef {
  /// 虚拟键码（Win32 VK_*）；gap 为 -1
  final int vk;
  final String label;

  /// 第二行小字（宽键用）
  final String? sub;

  /// 宽度（单位）
  final double w;

  /// 是否允许绑定（false = 占位符或与其它键共用 VK 的别名键）
  final bool bindable;

  const KeyDef(
    this.vk,
    this.label, {
    this.w = 1,
    this.sub,
    this.bindable = true,
  });

  static const KeyDef gap = KeyDef(-1, '', w: 0.5, bindable: false);
  static const KeyDef gap1 = KeyDef(-1, '', w: 1, bindable: false);
}

// ---------------------------------------------------------------- 主键区

const List<List<KeyDef>> kMainRows = [
  // F 行
  [
    KeyDef(0x1B, 'Esc', w: 1.25),
    KeyDef.gap,
    KeyDef(0x70, 'F1'),
    KeyDef(0x71, 'F2'),
    KeyDef(0x72, 'F3'),
    KeyDef(0x73, 'F4'),
    KeyDef.gap,
    KeyDef(0x74, 'F5'),
    KeyDef(0x75, 'F6'),
    KeyDef(0x76, 'F7'),
    KeyDef(0x77, 'F8'),
    KeyDef.gap,
    KeyDef(0x78, 'F9'),
    KeyDef(0x79, 'F10'),
    KeyDef(0x7A, 'F11'),
    KeyDef(0x7B, 'F12'),
  ],
  // 数字行
  [
    KeyDef(0xC0, '`', sub: '~'),
    KeyDef(0x31, '1', sub: '!'),
    KeyDef(0x32, '2', sub: '@'),
    KeyDef(0x33, '3', sub: '#'),
    KeyDef(0x34, '4', sub: '\$'),
    KeyDef(0x35, '5', sub: '%'),
    KeyDef(0x36, '6', sub: '^'),
    KeyDef(0x37, '7', sub: '&'),
    KeyDef(0x38, '8', sub: '*'),
    KeyDef(0x39, '9', sub: '('),
    KeyDef(0x30, '0', sub: ')'),
    KeyDef(0xBD, '-', sub: '_'),
    KeyDef(0xBB, '=', sub: '+'),
    KeyDef(0x08, 'Back', w: 2),
  ],
  // QWERTY 行
  [
    KeyDef(0x09, 'Tab', w: 1.5),
    KeyDef(0x51, 'Q'),
    KeyDef(0x57, 'W'),
    KeyDef(0x45, 'E'),
    KeyDef(0x52, 'R'),
    KeyDef(0x54, 'T'),
    KeyDef(0x59, 'Y'),
    KeyDef(0x55, 'U'),
    KeyDef(0x49, 'I'),
    KeyDef(0x4F, 'O'),
    KeyDef(0x50, 'P'),
    KeyDef(0xDB, '【', sub: '{'),
    KeyDef(0xDD, '】', sub: '}'),
    KeyDef(0xDC, '\\', sub: '|', w: 1.5),
  ],
  // ASDF 行
  [
    KeyDef(0x14, 'Caps', w: 1.75),
    KeyDef(0x41, 'A'),
    KeyDef(0x53, 'S'),
    KeyDef(0x44, 'D'),
    KeyDef(0x46, 'F'),
    KeyDef(0x47, 'G'),
    KeyDef(0x48, 'H'),
    KeyDef(0x4A, 'J'),
    KeyDef(0x4B, 'K'),
    KeyDef(0x4C, 'L'),
    KeyDef(0xBA, ';', sub: ':'),
    KeyDef(0xDE, "'", sub: '"'),
    KeyDef(0x0D, 'Enter', w: 2.25),
  ],
  // ZXCV 行
  [
    KeyDef(0x10, 'Shift', w: 2.25),
    KeyDef(0x5A, 'Z'),
    KeyDef(0x58, 'X'),
    KeyDef(0x43, 'C'),
    KeyDef(0x56, 'V'),
    KeyDef(0x42, 'B'),
    KeyDef(0x4E, 'N'),
    KeyDef(0x4D, 'M'),
    KeyDef(0xBC, ',', sub: '<'),
    KeyDef(0xBE, '.', sub: '>'),
    KeyDef(0xBF, '/', sub: '?'),
    KeyDef(0x10, 'Shift', w: 2.75, bindable: false),
  ],
  // 底行
  [
    KeyDef(0x11, 'Ctrl', w: 1.25),
    KeyDef(0x5B, 'Win', w: 1.25),
    KeyDef(0x12, 'Alt', w: 1.25),
    KeyDef(0x20, 'Space', w: 6.25),
    KeyDef(0x12, 'Alt', w: 1.25, bindable: false),
    KeyDef(0x5C, 'Win', w: 1.25, bindable: false),
    KeyDef(0x5D, 'Menu', w: 1.25),
    KeyDef(0x11, 'Ctrl', w: 1.25, bindable: false),
  ],
];

// ---------------------------------------------------------------- 编辑簇

const List<List<KeyDef>> kEditRows = [
  [
    KeyDef(0x2D, 'Ins'),
    KeyDef(0x24, 'Home'),
    KeyDef(0x21, 'PgUp'),
  ],
  [
    KeyDef(0x2E, 'Del'),
    KeyDef(0x23, 'End'),
    KeyDef(0x22, 'PgDn'),
  ],
  [KeyDef.gap1, KeyDef.gap1, KeyDef.gap1],
  [KeyDef.gap1, KeyDef(0x26, '↑'), KeyDef.gap1],
  [
    KeyDef(0x25, '←'),
    KeyDef(0x28, '↓'),
    KeyDef(0x27, '→'),
  ],
];

// ---------------------------------------------------------------- 小键盘

const List<List<KeyDef>> kNumpadRows = [
  [
    KeyDef(0x90, 'Num'),
    KeyDef(0x6F, '/'),
    KeyDef(0x6A, '*'),
    KeyDef(0x6D, '-'),
  ],
  [
    KeyDef(0x67, '7'),
    KeyDef(0x68, '8'),
    KeyDef(0x69, '9'),
    KeyDef(0x6B, '+'),
  ],
  [
    KeyDef(0x64, '4'),
    KeyDef(0x65, '5'),
    KeyDef(0x66, '6'),
    KeyDef(0x6B, '+', bindable: false),
  ],
  [
    KeyDef(0x61, '1'),
    KeyDef(0x62, '2'),
    KeyDef(0x63, '3'),
    KeyDef(0x0D, 'Ent', bindable: false),
  ],
  [
    KeyDef(0x60, '0', w: 2),
    KeyDef(0x6E, '.'),
    KeyDef(0x65, '5', bindable: false),
  ],
];

/// 所有可绑定的 VK（供占用探测使用，去重排序）
List<int> allBindableVks() {
  final set = <int>{};
  for (final rows in [kMainRows, kEditRows, kNumpadRows]) {
    for (final row in rows) {
      for (final k in row) {
        if (k.bindable && k.vk > 0) set.add(k.vk);
      }
    }
  }
  final list = set.toList()..sort();
  return list;
}

/// VK -> 显示名
const Map<int, String> _vkNames = {
  0x08: 'Backspace',
  0x09: 'Tab',
  0x0D: 'Enter',
  0x10: 'Shift',
  0x11: 'Ctrl',
  0x12: 'Alt',
  0x13: 'Pause',
  0x14: 'CapsLock',
  0x1B: 'Esc',
  0x20: 'Space',
  0x21: 'PageUp',
  0x22: 'PageDown',
  0x23: 'End',
  0x24: 'Home',
  0x25: '←',
  0x26: '↑',
  0x27: '→',
  0x28: '↓',
  0x2C: 'PrintScreen',
  0x2D: 'Insert',
  0x2E: 'Delete',
  0x5B: 'Win',
  0x5C: 'Win',
  0x5D: 'Menu',
  0x6A: '*',
  0x6B: '+',
  0x6D: '-',
  0x6E: '.',
  0x6F: '/',
  0x90: 'NumLock',
  0x91: 'ScrollLock',
  0xBA: ';',
  0xBB: '=',
  0xBC: ',',
  0xBD: '-',
  0xBE: '.',
  0xBF: '/',
  0xC0: '`',
  0xDB: '【',
  0xDC: '\\',
  0xDD: '】',
  0xDE: "'",
};

String vkLabel(int vk) {
  final named = _vkNames[vk];
  if (named != null) return named;
  if (vk >= 0x30 && vk <= 0x39) return String.fromCharCode(vk);
  if (vk >= 0x41 && vk <= 0x5A) return String.fromCharCode(vk);
  if (vk >= 0x60 && vk <= 0x69) return 'Num${vk - 0x60}';
  if (vk >= 0x70 && vk <= 0x7B) return 'F${vk - 0x6F}';
  return 'VK_0x${vk.toRadixString(16).toUpperCase()}';
}
