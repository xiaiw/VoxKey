import 'hotkey.dart';
import '../i18n/i18n.dart';

/// 单键模式下一个按键可执行的动作类型
enum ActionKind {
  setHigh,
  setLow,
  setPercent,
  togglePreset,
  activate,
}

extension ActionKindInfo on ActionKind {
  String get jsonKey {
    switch (this) {
      case ActionKind.setHigh:
        return 'setHigh';
      case ActionKind.setLow:
        return 'setLow';
      case ActionKind.setPercent:
        return 'setPercent';
      case ActionKind.togglePreset:
        return 'togglePreset';
      case ActionKind.activate:
        return 'activate';
    }
  }

  String get label {
    switch (this) {
      case ActionKind.setHigh:
        return t('act.high');
      case ActionKind.setLow:
        return t('act.low');
      case ActionKind.setPercent:
        return t('act.percent');
      case ActionKind.togglePreset:
        return t('act.toggle');
      case ActionKind.activate:
        return t('act.focus');
    }
  }

  bool get needsPercent => this == ActionKind.setPercent;

  static ActionKind parse(String? raw) {
    switch (raw) {
      case 'setHigh':
        return ActionKind.setHigh;
      case 'setLow':
        return ActionKind.setLow;
      case 'setPercent':
        return ActionKind.setPercent;
      case 'activate':
        return ActionKind.activate;
      case 'togglePreset':
      default:
        return ActionKind.togglePreset;
    }
  }
}

/// 动作序列中的一步
class ActionStep {
  ActionKind kind;

  /// 目标进程名（如 MyDouyin.exe）
  String processName;

  /// 仅 setPercent 使用，0-100
  double percent;

  ActionStep({
    required this.kind,
    required this.processName,
    this.percent = 50,
  });

  Map<String, dynamic> toJson() => {
        'kind': kind.jsonKey,
        'processName': processName,
        'percent': percent,
      };

  factory ActionStep.fromJson(Map<String, dynamic> json) {
    return ActionStep(
      kind: ActionKindInfo.parse(json['kind'] as String?),
      processName: (json['processName'] as String?) ?? '',
      percent: ((json['percent'] as num?)?.toDouble() ?? 50)
          .clamp(0.0, 100.0)
          .toDouble(),
    );
  }

  /// 人类可读描述
  String describe() {
    switch (kind) {
      case ActionKind.setHigh:
        return '${t('act.high')} · $processName';
      case ActionKind.setLow:
        return '${t('act.low')} · $processName';
      case ActionKind.setPercent:
        return '$processName · ${percent.toStringAsFixed(0)}%';
      case ActionKind.togglePreset:
        return '${t('act.toggle')} · $processName';
      case ActionKind.activate:
        return '${t('act.focus')} · $processName';
    }
  }

  ActionStep copy() =>
      ActionStep(kind: kind, processName: processName, percent: percent);
}

/// 一个绑定到具体按键的动作序列
class ActionSequence {
  HotkeyCombo? key;
  List<ActionStep> steps;

  ActionSequence({
    this.key,
    List<ActionStep>? steps,
  }) : steps = steps ?? <ActionStep>[];

  bool get isValid => key != null && key!.isValid && steps.isNotEmpty;

  int get stepCount => steps.length;

  /// 列表里展示的一行摘要
  String get summary {
    if (steps.isEmpty) return t('act.none');
    return steps.map((s) => s.kind.label).join(' → ');
  }

  Map<String, dynamic> toJson() => {
        'key': key?.toJson(),
        'steps': steps.map((s) => s.toJson()).toList(),
      };

  factory ActionSequence.fromJson(Map<String, dynamic> json) {
    final list = <ActionStep>[];
    final raw = json['steps'];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          list.add(ActionStep.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    return ActionSequence(
      key: HotkeyCombo.fromJson(json['key']),
      steps: list,
    );
  }
}
