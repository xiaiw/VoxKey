import 'package:flutter/material.dart';

import '../models/binding.dart';
import '../i18n/i18n.dart';
import '../services/process_icon.dart';
import '../theme/app_theme.dart';
import 'percent_selector.dart';

/// 单个程序的音量预设卡片
///
/// 卡片本身可点击：点击切换「选中」状态，选中后到下方键盘布局上点键即可完成绑定。
/// 所有说明文字都放在对应组件的**上方**，不放在右侧。
class BindingCard extends StatelessWidget {
  final AppBinding binding;
  final int mode;

  /// 是否是当前选中的程序（高亮边框）
  final bool selected;

  /// 选中态强调色：模式 2 用该程序自己的颜色（A 紫 / B 玫红）
  final Color accent;

  /// 点击卡片：切换选中态
  final VoidCallback onTap;

  final ValueChanged<double> onHighChanged;
  final ValueChanged<double> onLowChanged;
  final ValueChanged<double> onHighPreview;
  final ValueChanged<double> onLowPreview;

  /// 模式 2 的某个键被点击（引导到下方键盘区点键）
  final ValueChanged<int> onBindHint; // slot: 0 = 功能键, 2 = 减音键, 1 = 加音键

  /// 清除模式 2 的某个键
  final ValueChanged<int> onClearKey; // slot

  final VoidCallback onRemove;

  /// 是否是音乐 / 视频类播放器（决定是否显示自动暂停勾选项）
  final bool isMedia;

  /// 勾选状态变化
  final ValueChanged<bool> onAutoPauseChanged;

  const BindingCard({
    super.key,
    required this.binding,
    required this.mode,
    required this.selected,
    required this.accent,
    required this.onTap,
    required this.onHighChanged,
    required this.onLowChanged,
    required this.onHighPreview,
    required this.onLowPreview,
    required this.onBindHint,
    required this.onClearKey,
    required this.onRemove,
    required this.isMedia,
    required this.onAutoPauseChanged,
  });

  @override
  Widget build(BuildContext context) {
    final b = binding;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          padding: const EdgeInsets.fromLTRB(14, 9, 12, 9),
          decoration: BoxDecoration(
            color: selected ? accent.withValues(alpha: 0.06) : AppColors.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? accent : AppColors.border,
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 标题行：状态点 + 程序图标 + 程序名（完整显示，可换行）+ 移除
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _marker(b),
                  const SizedBox(width: 6),
                  ProcessIconView(exePath: b.exePath, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      b.displayName,
                      maxLines: 2,
                      softWrap: true,
                      style: const TextStyle(
                        fontSize: 14.5,
                        height: 1.25,
                        fontWeight: FontWeight.w600,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: IconButton(
                      tooltip: t('card.remove'),
                      onPressed: onRemove,
                      iconSize: 17,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints.tightFor(width: 28, height: 28),
                      icon: const Icon(Icons.close_rounded,
                          color: AppColors.textFaint),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              // 运行状态与当前音量（说明文字放在滑块上方）
              Wrap(
                spacing: 10,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: b.isOnline
                              ? AppColors.onlineDot
                              : AppColors.offlineDot,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        b.isOnline
                            ? t('card.running', {'pid': b.pid})
                            : t('card.notRunning'),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textFaint,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceAlt,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      t('card.actualVolume',
                          {'v': b.volume.toStringAsFixed(0)}),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSub,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              // 当前生效预设（松手后停在该预设），放在滑块上方
              Container(
                constraints: const BoxConstraints(minHeight: 22),
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: (b.isHigh ? AppColors.highAccent : AppColors.lowAccent)
                      .withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    t(b.isHigh ? 'card.currentHigh' : 'card.currentLow',
                        {'name': b.displayName}),
                    maxLines: 2,
                    softWrap: true,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: b.isHigh
                          ? AppColors.highAccent
                          : AppColors.lowAccent,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              // 预设滑块：拖动实时试听，松手后停在该预设
              PercentRow(
                label: t('card.highPreset'),
                accent: AppColors.highAccent,
                value: b.highPreset,
                onChanged: onHighChanged,
                onPreview: onHighPreview,
              ),
              PercentRow(
                label: t('card.lowPreset'),
                accent: AppColors.lowAccent,
                value: b.lowPreset,
                onChanged: onLowChanged,
                onPreview: onLowPreview,
              ),
              // 模式 2 才显示每个程序的三个键；模式 1 的键由按键对管理
              if (mode == 2) ...[
                const SizedBox(height: 6),
                Text(
                  b.hasFnGroup
                      ? t('card.fnCombo', {
                          'fn': b.fnKey?.label ?? '',
                          'down': b.downKey?.label ?? '',
                          'up': b.upKey?.label ?? '',
                        })
                      : t('card.fnHint'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.3,
                    color: AppColors.textFaint,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _KeyChip(
                      role: t('role.fn'),
                      keyLabel: b.fnKey?.label,
                      accent: accent,
                      onTap: () => onBindHint(0),
                      onClear: b.fnKey == null
                          ? null
                          : () => onClearKey(0),
                    ),
                    _KeyChip(
                      role: t('role.down'),
                      keyLabel: b.downKey?.label,
                      accent: accent,
                      onTap: () => onBindHint(2),
                      onClear: b.downKey == null
                          ? null
                          : () => onClearKey(2),
                    ),
                    _KeyChip(
                      role: t('role.up'),
                      keyLabel: b.upKey?.label,
                      accent: accent,
                      onTap: () => onBindHint(1),
                      onClear: b.upKey == null
                          ? null
                          : () => onClearKey(1),
                    ),
                  ],
                ),
              ],
              // 媒体程序：低预设 0% 自动暂停（说明与勾选合并成一行，省高度）
              if (isMedia) ...[
                const SizedBox(height: 4),
                InkWell(
                  onTap: () => onAutoPauseChanged(!b.autoPauseOnZero),
                  borderRadius: BorderRadius.circular(6),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: Checkbox(
                          value: b.autoPauseOnZero,
                          onChanged: (v) => onAutoPauseChanged(v ?? false),
                          activeColor: AppColors.brand,
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                      const SizedBox(width: 5),
                      const Icon(Icons.pause_circle_outline_rounded,
                          size: 13, color: AppColors.textFaint),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          b.autoPauseOnZero
                              ? t('card.autoPauseOn')
                              : t('card.autoPauseOff'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textSub,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// 左侧标记：选中打勾，未选中显示运行状态点
  Widget _marker(AppBinding b) {
    if (selected) {
      return Icon(Icons.check_circle_rounded, size: 18, color: accent);
    }
    return Container(
      width: 7,
      height: 7,
      margin: const EdgeInsets.only(left: 5, right: 5, top: 7),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.borderStrong,
      ),
    );
  }
}

/// 模式 2 的单个键方块（功能键 / 减音键 / 加音键）
class _KeyChip extends StatelessWidget {
  final String role;
  final String? keyLabel;
  final Color accent;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  const _KeyChip({
    required this.role,
    required this.keyLabel,
    required this.accent,
    required this.onTap,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final bound = keyLabel != null && keyLabel!.isNotEmpty;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: bound
              ? t('card.roleHasKey', {'role': role, 'key': keyLabel ?? ''})
              : t('card.rolePick', {'role': role}),
          waitDuration: const Duration(milliseconds: 400),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: bound
                    ? accent.withValues(alpha: 0.12)
                    : AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: bound
                      ? accent.withValues(alpha: 0.55)
                      : AppColors.borderStrong,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    role,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: bound ? accent : AppColors.textFaint,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    bound ? keyLabel! : t('card.bind'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: bound ? accent : AppColors.textSub,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (onClear != null && bound)
          GestureDetector(
            onTap: onClear,
            child: const Padding(
              padding: EdgeInsets.only(left: 3),
              child: Icon(Icons.cancel_outlined,
                  size: 14, color: AppColors.textFaint),
            ),
          ),
      ],
    );
  }
}
