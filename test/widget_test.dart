import 'package:flutter_test/flutter_test.dart';
import 'package:voxkey/models/action.dart';
import 'package:voxkey/models/binding.dart';
import 'package:voxkey/models/hotkey.dart';
import 'package:voxkey/models/key_pair.dart';
import 'package:voxkey/services/config_store.dart';
import 'package:voxkey/utils/keyboard_layout.dart';

void main() {
  group('键盘布局', () {
    test('可绑定键位列表非空且包含字母 A', () {
      final vks = allBindableVks();
      expect(vks.isNotEmpty, isTrue);
      expect(vks.contains(0x41), isTrue);
      expect(vks.toSet().length, vks.length, reason: '键位不应重复');
    });

    test('vkLabel 对已知键位返回非空标签', () {
      expect(vkLabel(0x41), 'A');
      expect(vkLabel(0x20).isNotEmpty, isTrue);
    });

    test('符号键使用中文方括号标签', () {
      expect(vkLabel(0xDB), '【');
      expect(vkLabel(0xDD), '】');
    });
  });

  group('组合键模型', () {
    test('标签与徽标正确反映修饰键', () {
      const plain = HotkeyCombo(0xDB);
      expect(plain.label, '【');
      expect(plain.hasMods, isFalse);

      const alt = HotkeyCombo(0xDB, mods: HotkeyCombo.modAlt);
      expect(alt.label, 'Alt+【');
      expect(alt.badge, 'Alt');
      expect(alt.hasMods, isTrue);

      const both = HotkeyCombo(0xDD,
          mods: HotkeyCombo.modCtrl | HotkeyCombo.modAlt);
      expect(both.label, 'Ctrl+Alt+】');
    });

    test('序列化往返保持 vk 与修饰键', () {
      const combo = HotkeyCombo(0xDD, mods: HotkeyCombo.modCtrl);
      final restored = HotkeyCombo.fromJson(combo.toJson());
      expect(restored, combo);
      expect(restored.hashCode, combo.hashCode);
    });
  });

  group('绑定模型', () {
    test('序列化往返保持组合键与预设', () {
      final binding = AppBinding(
        processName: 'r5apex_dx12.exe',
        displayName: 'Apex',
        highPreset: 100,
        lowPreset: 20,
        upKey: const HotkeyCombo(0xDD, mods: HotkeyCombo.modAlt),
        downKey: const HotkeyCombo(0xDB, mods: HotkeyCombo.modAlt),
        autoPauseOnZero: true,
      );
      final restored = AppBinding.fromJson(binding.toJson());
      expect(restored.processName, binding.processName);
      expect(restored.highPreset, binding.highPreset);
      expect(restored.lowPreset, binding.lowPreset);
      expect(restored.upKey, binding.upKey);
      expect(restored.downKey, binding.downKey);
      expect(restored.autoPauseOnZero, isTrue);
    });

    test('热键数量按模式区分：模式 2 要有功能键才算成组', () {
      final withFn = AppBinding(
        processName: 'a.exe',
        displayName: 'A',
        fnKey: const HotkeyCombo(0x41),
        upKey: const HotkeyCombo(0xDD),
        downKey: const HotkeyCombo(0xDB),
      );
      expect(withFn.hasFnGroup, isTrue);
      expect(withFn.keyCount(1), 0);
      expect(withFn.keyCount(2), 2);

      final withoutFn = AppBinding(
        processName: 'b.exe',
        displayName: 'B',
        upKey: const HotkeyCombo(0xDD),
        downKey: const HotkeyCombo(0xDB),
      );
      expect(withoutFn.hasFnGroup, isFalse);
      expect(withoutFn.keyCount(2), 0);
    });
  });

  group('动作序列', () {
    test('步骤与序列可序列化往返', () {
      final seq = ActionSequence(
        key: const HotkeyCombo(0x78),
        steps: [
          ActionStep(kind: ActionKind.setLow, processName: 'B.exe'),
          ActionStep(kind: ActionKind.activate, processName: 'A.exe'),
          ActionStep(
            kind: ActionKind.setPercent,
            processName: 'A.exe',
            percent: 55,
          ),
        ],
      );
      final restored = ActionSequence.fromJson(seq.toJson());
      expect(restored.key, seq.key);
      expect(restored.steps.length, 3);
      expect(restored.steps[0].kind, ActionKind.setLow);
      expect(restored.steps[2].percent, 55);
    });
  });


  group('按键对', () {
    test('序列化往返与摘要文本', () {
      final pair = KeyPair(
        key: const HotkeyCombo(0x78),
        a: 'MyDouyin.exe',
        b: 'steam.exe',
      );
      expect(pair.hasTwo, isTrue);
      expect(pair.isBound, isTrue);
      expect(pair.summary, 'MyDouyin ⇄ steam');
      final restored = KeyPair.fromJson(pair.toJson())!;
      expect(restored.key, pair.key);
      expect(restored.summary, pair.summary);
      expect(restored.aHigh, isTrue);
      expect(restored.contains('STEAM.EXE'), isTrue);
    });

    test('两个槽位是同一个程序时不算有效按键对', () {
      final pair = KeyPair(a: 'a.exe', b: 'A.EXE');
      expect(pair.hasTwo, isFalse);
      expect(pair.isBound, isFalse);
    });

    test('状态在两个方向间循环互换', () {
      final pair = KeyPair(a: 'MyDouyin.exe', b: 'steam.exe');
      // 初始 A 高；按一次 → A 低、B 高
      pair.aHigh = !pair.aHigh;
      expect(pair.aHigh, isFalse);
      // 再按一次 → A 高、B 低
      pair.aHigh = !pair.aHigh;
      expect(pair.aHigh, isTrue);
    });

    test('旧版 v3 按键分组迁移为按键对', () {
      final legacy = <String, dynamic>{
        'version': 3,
        'mode': 1,
        'step': 10.0,
        'bindings': [
          {
            'processName': 'MyDouyin.exe',
            'highPreset': 64.0,
            'lowPreset': 30.0,
          },
          {
            'processName': 'steam.exe',
            'highPreset': 80.0,
            'lowPreset': 30.0,
          },
        ],
        'groups': [
          {
            'key': {'vk': 0x78, 'mods': 0},
            'targets': [
              {'processName': 'MyDouyin.exe', 'high': false},
              {'processName': 'steam.exe', 'high': true},
            ],
          },
        ],
      };
      final config = AppConfig.fromJson(legacy);
      expect(config.pairs.length, 1);
      final pair = config.pairs.single;
      expect(pair.key?.vk, 0x78);
      expect(pair.a, 'MyDouyin.exe');
      expect(pair.b, 'steam.exe');
      expect(pair.aHigh, isFalse);
      expect(config.bindings.length, 2);
      expect(config.bindings.first.highPreset, 64.0);
      expect(config.toJson().containsKey('pairs'), isTrue);
      expect(config.toJson()['version'], AppConfig.currentVersion);
    });

    test('旧版每程序一键配置迁移为按键对', () {
      final legacy = <String, dynamic>{
        'version': 2,
        'mode': 1,
        'step': 10.0,
        'bindings': [
          {
            'processName': 'MyDouyin.exe',
            'toggleKey': 0x78,
            'upKey': 0xDD,
            'downKey': 0xDB,
          },
          {
            'processName': 'steam.exe',
            'toggleKey': 0x78,
            'upKey': 0xDD,
            'downKey': 0xDB,
          },
          {
            'processName': 'other.exe',
            'toggleKey': 0x79,
            'upKey': 0xDD,
            'downKey': 0xDB,
          },
        ],
      };
      final config = AppConfig.fromJson(legacy);
      // 同键的两个程序组成一对，落单的程序无法配对
      expect(config.pairs.length, 1);
      expect(config.pairs.single.a, 'MyDouyin.exe');
      expect(config.pairs.single.b, 'steam.exe');
      expect(config.bindings.length, 3);
      expect(config.bindings.first.toJson().containsKey('toggleKey'), isFalse);
    });
  });

  group('配置迁移', () {
    test('旧版 mode1Key 迁移为单步动作序列', () {
      final legacy = <String, dynamic>{
        'version': 1,
        'mode': 1,
        'step': 10.0,
        'bindings': [
          {
            'processName': 'r5apex_dx12.exe',
            'displayName': 'Apex',
            'highPreset': 100.0,
            'lowPreset': 20.0,
            'mode1Key': 0x71,
            'upKey': 0x72,
            'downKey': 0x73,
          }
        ],
      };
      final config = AppConfig.fromJson(legacy);
      expect(config.bindings.length, 1);
      // 旧版单键 upKey 迁移为无修饰键的组合键
      expect(config.bindings.first.upKey, const HotkeyCombo(0x72));
      expect(config.bindings.first.upKey!.hasMods, isFalse);
      expect(config.sequences.length, 1);
      expect(config.sequences.first.key?.vk, 0x71);
      expect(config.sequences.first.steps.first.kind, ActionKind.togglePreset);
      expect(config.sequences.first.steps.first.processName, 'r5apex_dx12.exe');
    });
  });
}
