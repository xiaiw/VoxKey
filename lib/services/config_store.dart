import 'dart:convert';
import 'dart:io';

import '../models/action.dart';
import '../models/binding.dart';
import '../models/hotkey.dart';
import '../models/key_pair.dart';

/// 持久化配置
class AppConfig {
  /// 配置版本：5 起模式 2 改为「功能键 + 减音键 / 加音键」三键分组
  ///
  /// 4：模式 1 = 一个按键绑定两个程序、按下互换状态
  static const int currentVersion = 5;

  int mode; // 1 = 单键双程序互换, 2 = 双键升降档
  double step; // 模式 2 的步长百分比
  List<AppBinding> bindings;

  /// 模式 1 的按键动作序列（旧数据，保留以兼容读取）
  List<ActionSequence> sequences;

  /// 模式 1：按键对（一个键 → 两个程序，按下互换高低预设）
  List<KeyPair> pairs;

  /// 界面语言代码：zh_CN / zh_TW / en / ja / ko
  String language;

  /// 程序被关掉后没来得及还原的音量：进程名（小写）→ 0-100
  ///
  /// 程序退出时它的音频会话跟着消失，音量已经设不回去；
  /// 先记在这里，等它下次启动再补设，否则 Windows 会记住压低的音量。
  Map<String, double> pendingVolumeRestore;

  AppConfig({
    this.mode = 1,
    this.step = 10,
    this.language = 'zh_CN',
    List<AppBinding>? bindings,
    List<ActionSequence>? sequences,
    List<KeyPair>? pairs,
    Map<String, double>? pendingVolumeRestore,
  })  : bindings = bindings ?? <AppBinding>[],
        sequences = sequences ?? <ActionSequence>[],
        pairs = pairs ?? <KeyPair>[],
        pendingVolumeRestore = pendingVolumeRestore ?? <String, double>{};

  Map<String, dynamic> toJson() => {
        'version': currentVersion,
        'mode': mode,
        'step': step,
        'language': language,
        'bindings': bindings.map((b) => b.toJson()).toList(),
        'sequences': sequences.map((s) => s.toJson()).toList(),
        'pairs': pairs.map((p) => p.toJson()).toList(),
        'pendingVolumeRestore': pendingVolumeRestore,
      };

  factory AppConfig.fromJson(Map<String, dynamic> json) {
    final mode = (json['mode'] as num?)?.toInt() ?? 1;
    final step = (json['step'] as num?)?.toDouble() ?? 10;
    // 新增字段：旧配置缺 language 时按默认语言补齐，不改动其它已有字段
    final language = (json['language'] as String?)?.trim();

    final list = <AppBinding>[];
    final raw = json['bindings'];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          list.add(AppBinding.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }

    final sequences = <ActionSequence>[];
    final rawSequences = json['sequences'];
    if (rawSequences is List) {
      for (final item in rawSequences) {
        if (item is Map) {
          sequences.add(
              ActionSequence.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }

    final pairs = <KeyPair>[];
    final rawPairs = json['pairs'];
    if (rawPairs is List) {
      for (final item in rawPairs) {
        final pair = KeyPair.fromJson(item);
        if (pair != null && pair.hasTwo) pairs.add(pair);
      }
    }

    // 迁移 v4 的模式 2 组合键（Alt+【 / Ctrl+】 这类修饰键组合）：
    // 语义已改为「功能键 + 第二键」，旧组合键一律清空，让用户按新流程重绑，
    // 预设值（高音 / 低音）与当前生效状态保持不动。
    final version = (json['version'] as num?)?.toInt() ?? 0;
    if (version < 5) {
      for (final binding in list) {
        if (binding.upKey != null && binding.upKey!.hasMods) {
          binding.upKey = null;
        }
        if (binding.downKey != null && binding.downKey!.hasMods) {
          binding.downKey = null;
        }
        binding.fnKey = null;
      }
    }

    // 迁移旧版 mode1Key：转成「切换高低预设」的单步序列（保留可读）
    if (raw is List) {
      for (var i = 0; i < raw.length && i < list.length; i++) {
        final item = raw[i];
        if (item is! Map) continue;
        final legacy = HotkeyCombo.fromJson(item['mode1Key']);
        if (legacy == null) continue;
        final binding = list[i];
        final exists =
            sequences.any((s) => s.key != null && s.key == legacy);
        if (exists) continue;
        sequences.add(ActionSequence(
          key: legacy,
          steps: [
            ActionStep(
              kind: ActionKind.togglePreset,
              processName: binding.processName,
            ),
          ],
        ));
      }
    }

    // 迁移旧版 v3「按键分组」：同一组内前两个程序组成一个按键对
    if (pairs.isEmpty) {
      final rawGroups = json['groups'];
      if (rawGroups is List) {
        for (final item in rawGroups) {
          if (item is! Map) continue;
          final names = <String>[];
          var firstHigh = true;
          final targets = item['targets'];
          if (targets is List) {
            for (final target in targets) {
              if (target is! Map) continue;
              final name = (target['processName'] as String?) ?? '';
              if (name.isEmpty) continue;
              if (names.any((n) => n.toLowerCase() == name.toLowerCase())) {
                continue;
              }
              if (names.isEmpty) {
                firstHigh = (target['high'] as bool?) ?? true;
              }
              names.add(name);
            }
          }
          if (names.length < 2) continue;
          pairs.add(KeyPair(
            key: HotkeyCombo.fromJson(item['key']),
            a: names[0],
            b: names[1],
            aHigh: firstHigh,
          ));
        }
      }
    }

    // 迁移更旧的 v2「每个程序一个切换键」：同键的两个程序组成一个按键对
    if (pairs.isEmpty && raw is List) {
      final byKey = <String, List<String>>{};
      final combos = <String, HotkeyCombo>{};
      for (final item in raw) {
        if (item is! Map) continue;
        final combo = HotkeyCombo.fromJson(item['toggleKey']);
        final name = (item['processName'] as String?) ?? '';
        if (combo == null || !combo.isValid || name.isEmpty) continue;
        combos[combo.id] = combo;
        final names = byKey.putIfAbsent(combo.id, () => <String>[]);
        if (!names.any((n) => n.toLowerCase() == name.toLowerCase())) {
          names.add(name);
        }
      }
      byKey.forEach((id, names) {
        if (names.length < 2) return;
        pairs.add(KeyPair(key: combos[id], a: names[0], b: names[1]));
      });
    }

    // 程序退出后没来得及还原的音量：进程名 → 0-100
    final pendingVolumeRestore = <String, double>{};
    final rawPending = json['pendingVolumeRestore'];
    if (rawPending is Map) {
      for (final entry in rawPending.entries) {
        final key = entry.key.toString().trim().toLowerCase();
        final value = entry.value;
        if (key.isEmpty || value is! num) continue;
        pendingVolumeRestore[key] =
            value.toDouble().clamp(0.0, 100.0).toDouble();
      }
    }

    return AppConfig(
      mode: mode == 2 ? 2 : 1,
      step: step.clamp(1, 50).toDouble(),
      language: (language == null || language.isEmpty) ? 'zh_CN' : language,
      bindings: list,
      sequences: sequences,
      pairs: pairs,
      pendingVolumeRestore: pendingVolumeRestore,
    );
  }
}

/// 配置存储：%APPDATA%\VoxKey\config.json
class ConfigStore {
  static String get directory {
    final appData = Platform.environment['APPDATA'];
    if (appData != null && appData.isNotEmpty) {
      return '$appData\\VoxKey';
    }
    return '${Directory.current.path}\\VoxKey';
  }

  static String get filePath => '$directory\\config.json';

  static Future<AppConfig> load() async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return AppConfig();
      final text = await file.readAsString();
      if (text.trim().isEmpty) return AppConfig();
      final data = jsonDecode(text);
      if (data is Map) {
        return AppConfig.fromJson(Map<String, dynamic>.from(data));
      }
      return AppConfig();
    } catch (_) {
      return AppConfig();
    }
  }

  static Future<bool> save(AppConfig config) async {
    try {
      final dir = Directory(directory);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final text = const JsonEncoder.withIndent('  ').convert(config.toJson());
      await File(filePath).writeAsString(text, flush: true);
      return true;
    } catch (_) {
      return false;
    }
  }
}
