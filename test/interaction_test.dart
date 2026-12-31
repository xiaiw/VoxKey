import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxkey/models/audio_session.dart';
import 'package:voxkey/models/hotkey.dart';
import 'package:voxkey/services/native_bridge.dart';
import 'package:voxkey/state/app_state.dart';

/// 绑定链路与预设语义测试
///
/// 注意：配置写入到环境变量 APPDATA 指向的目录（测试时指向临时目录），
/// 不会碰到用户真实的 %APPDATA%\VoxKey\config.json。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('voxkey/native');

  /// 记录被激活的窗口，用于验证模式 1 是否真的切了前台窗口
  final activated = <String>[];

  /// 记录最后一次下发的功能键分组
  List<dynamic> lastFnCombos = <dynamic>[];

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'listSessions':
        case 'listProcesses':
        case 'listMediaSessions':
        case 'probeKeys':
          return <dynamic>[];
        case 'applyHotkeys':
          return <dynamic>[];
        case 'applyFnCombos':
          final args = call.arguments as Map<dynamic, dynamic>?;
          lastFnCombos =
              (args == null ? null : args['combos']) as List<dynamic>? ??
                  <dynamic>[];
          return lastFnCombos.length;
        case 'setVolume':
          return true;
        case 'activateWindow':
          final args = call.arguments as Map<dynamic, dynamic>?;
          activated.add('${args == null ? '' : args['processName']}');
          return true;
        default:
          return null;
      }
    });
  });

  setUp(() {
    activated.clear();
    lastFnCombos = <dynamic>[];
  });

  AudioSessionInfo session(String name, int pid, double volume) {
    return AudioSessionInfo(
      pid: pid,
      processName: name,
      exePath: 'C:/apps/$name',
      displayName: name,
      volume: volume,
      muted: false,
      isSystemSounds: false,
    );
  }

  group('模式 1 一键循环（切窗口 + 高低音互换）', () {
    test('按键直接绑给两个程序，并出现在键盘图徽标里', () async {
      final state = AppState();
      await state.addSessions([
        session('MyDouyin.exe', 101, 64),
        session('steam.exe', 102, 80),
      ]);
      expect(state.bindings.length, 2);

      await state.assignPair(
        const HotkeyCombo(0x78), // F9
        'MyDouyin.exe',
        'steam.exe',
      );

      expect(state.pairs.length, 1);
      final pair = state.pairs.first;
      expect(pair.keyLabel, 'F9');
      expect(pair.summary, 'MyDouyin ⇄ steam');
      expect(pair.isBound, isTrue);
      expect(state.plannedKeyCount, 1);
      expect(state.boundVks.contains(0x78), isTrue);
      expect(state.comboBadges[0x78], 'M|S');
      expect(state.pairForVk(0x78), same(pair));
    });

    test('按一下切到另一个程序：目标高预设、另一个低预设，再按一次换回', () async {
      final state = AppState();
      await state.addSessions([
        session('MyDouyin.exe', 101, 64),
        session('steam.exe', 102, 80),
      ]);
      final a = state.bindings[0];
      final b = state.bindings[1];
      await state.setPreset(a, high: true, value: 64);
      await state.setPreset(a, high: false, value: 30);
      await state.setPreset(b, high: true, value: 80);
      await state.setPreset(b, high: false, value: 20);

      await state.assignPair(
          const HotkeyCombo(0x78), 'MyDouyin.exe', 'steam.exe');
      final pair = state.pairs.first;

      // 第一次按：切到 B（steam）并置前，B 高 80 / A 低 30
      await state.applyPair(pair);
      expect(activated.last.toLowerCase(), 'steam.exe');
      expect(b.volume, 80);
      expect(b.isHigh, isTrue);
      expect(a.volume, 30);
      expect(a.isHigh, isFalse);

      // 第二次按：切回 A，A 高 64 / B 低 20
      await state.applyPair(pair);
      expect(activated.last.toLowerCase(), 'mydouyin.exe');
      expect(a.volume, 64);
      expect(a.isHigh, isTrue);
      expect(b.volume, 20);
      expect(b.isHigh, isFalse);

      // 预设值本身不被按键改动
      expect(a.highPreset, 64);
      expect(a.lowPreset, 30);
      expect(b.highPreset, 80);
      expect(b.lowPreset, 20);
    });

    test('按键被解除后不再参与热键注册', () async {
      final state = AppState();
      await state.addSessions([
        session('MyDouyin.exe', 101, 64),
        session('steam.exe', 102, 80),
      ]);
      await state.assignPair(
          const HotkeyCombo(0x78), 'MyDouyin.exe', 'steam.exe');
      expect(state.plannedKeyCount, 1);

      await state.clearVkEverywhere(0x78);
      expect(state.pairs, isEmpty);
      expect(state.plannedKeyCount, 0);
      expect(state.pairForVk(0x78), isNull);
    });
  });

  group('程序数量上限', () {
    test('第三个程序被拒绝，列表保持 2 个并给出提示', () async {
      final state = AppState();
      await state.addSessions([
        session('a.exe', 1, 50),
        session('b.exe', 2, 50),
      ]);
      expect(state.bindings.length, 2);

      await state.addSessions([session('c.exe', 3, 50)]);
      expect(state.bindings.length, 2);
      expect(state.toast, contains('最多只能选择两个程序'));
    });

    test('一次多选时只接受剩余名额', () async {
      final state = AppState();
      await state.addSessions([session('a.exe', 1, 50)]);
      await state.addSessions([
        session('b.exe', 2, 50),
        session('c.exe', 3, 50),
      ]);
      expect(state.bindings.length, 2);
      expect(state.bindings.map((b) => b.processName), contains('b.exe'));
      expect(state.bindings.map((b) => b.processName), isNot(contains('c.exe')));
    });
  });

  group('模式 2：功能键 + 减音键 / 加音键', () {
    test('三个键组成两条 FnCombo：功能键+减 = 减一档，功能键+加 = 加一档', () async {
      final state = AppState();
      await state.setMode(2);
      await state.addSessions([
        session('steam.exe', 102, 80),
        session('Folia.exe', 103, 100),
      ]);
      final steam = state.bindings[0];
      final folia = state.bindings[1];
      await state.clearProgramKeys(steam);
      await state.clearProgramKeys(folia);

      await state.bindFnKey(steam, const HotkeyCombo(0x41)); // A
      await state.bindKey(steam, 2, const HotkeyCombo(0xDB)); // 【 减
      await state.bindKey(steam, 1, const HotkeyCombo(0xDD)); // 】 加

      expect(steam.hasFnGroup, isTrue);
      expect(steam.mode2KeyCount, 2);
      expect(state.boundVks.contains(0x41), isTrue);
      expect(state.comboBadges[0x41], 'FN');
      expect(state.comboBadges[0xDB], '\u2212');
      expect(state.comboBadges[0xDD], '+');

      // 键盘配色：三个键都属于第 0 个程序
      expect(state.keyProgramIndex[0x41], 0);
      expect(state.keyProgramIndex[0xDB], 0);
      expect(state.keyProgramIndex[0xDD], 0);

      // 触发生成：A+【 是减（slot 2），A+】 是加（slot 1）
      await state.applyHotkeys(silent: true);
      final pairsByFn = <String, int>{};
      for (final c in lastFnCombos) {
        final m = c as Map<dynamic, dynamic>;
        pairsByFn['${m['fn']}-${m['key']}'] = m['id'] as int;
      }
      expect(pairsByFn.containsKey('65-219'), isTrue); // A + 【
      expect(pairsByFn.containsKey('65-221'), isTrue); // A + 】
      // id 尾数：1 = 加，2 = 减
      expect(pairsByFn['65-219']! % 10, 2);
      expect(pairsByFn['65-221']! % 10, 1);
    });

    test('键组冲突能被识别，清除功能键后不再成组', () async {
      final state = AppState();
      await state.setMode(2);
      await state.addSessions([
        session('steam.exe', 102, 80),
        session('Folia.exe', 103, 100),
      ]);
      final steam = state.bindings[0];
      final folia = state.bindings[1];
      await state.clearProgramKeys(steam);
      await state.clearProgramKeys(folia);

      await state.bindFnKey(steam, const HotkeyCombo(0x41));
      expect(state.vkOwner(0x41), contains('功能键'));
      expect(state.vkOwner(0x41, except: steam), isNull);

      await state.clearFnKey(steam);
      expect(state.vkOwner(0x41), isNull);
      expect(steam.hasFnGroup, isFalse);
    });

    test('模式 1 下不下发功能键分组', () async {
      final state = AppState();
      await state.addSessions([
        session('a.exe', 1, 50),
        session('b.exe', 2, 50),
      ]);
      await state.assignPair(const HotkeyCombo(0x78), 'a.exe', 'b.exe');
      expect(lastFnCombos, isEmpty);
    });
  });

  group('预设滑块语义与新程序默认值', () {
    test('新添加的程序默认高 100% / 低 0%', () async {
      final state = AppState();
      await state.addSessions([session('newapp.exe', 201, 37)]);
      final binding = state.bindings.first;
      expect(binding.highPreset, 100);
      expect(binding.lowPreset, 0);
      expect(binding.isHigh, isTrue);
    });

    test('松开高音预设 → 停在高音；松开低音预设 → 停在低音', () async {
      final state = AppState();
      await state.addSessions([session('player.exe', 301, 100)]);
      final binding = state.bindings.first;

      await state.setPreset(binding, high: true, value: 80);
      expect(binding.highPreset, 80);
      expect(binding.isHigh, isTrue);
      expect(binding.volume, 80);
      expect(state.toast, contains('高音预设'));

      await state.setPreset(binding, high: false, value: 30);
      expect(binding.lowPreset, 30);
      expect(binding.isHigh, isFalse);
      expect(binding.volume, 30);
      expect(state.toast, contains('低音预设'));
    });

    test('拖动过程中的预览只改实际音量，不写预设', () async {
      final state = AppState();
      await state.addSessions([session('player.exe', 301, 100)]);
      final binding = state.bindings.first;

      await state.previewVolume(binding, 45);
      expect(binding.volume, 45);
      expect(binding.highPreset, 100);
      expect(binding.lowPreset, 0);
    });
  });

  group('原生桥：功能键分组参数', () {
    test('applyFnCombos 传下去的是 fn / key / id 三个字段', () async {
      final accepted = await NativeBridge.applyFnCombos(
        const [FnCombo(0x41, 0xDB, 1002)],
      );
      expect(accepted, 1);
      final m = lastFnCombos.first as Map<dynamic, dynamic>;
      expect(m['fn'], 0x41);
      expect(m['key'], 0xDB);
      expect(m['id'], 1002);
    });
  });
}
