import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../i18n/i18n.dart';
import '../utils/keyboard_layout.dart';

/// 全键盘布局图
///
/// 键位三态：白色=可用，蓝色=本工具已绑定，灰色=被系统/其它程序占用
/// 组合键（如 Alt+【）在键帽上叠加修饰键徽标，被占用的组合键同样标灰。
class KeyboardMap extends StatelessWidget {
  final Set<int> occupiedKeys;
  final Set<int> boundKeys;
  final String? Function(int vk)? ownerOf;

  /// VK -> 该键上被占用的组合键标签（如 'Alt+【'）
  final Map<int, List<String>> takenCombos;

  /// VK -> 该键上本工具绑定的修饰键徽标（如 'Alt'、'Ctrl'）
  final Map<int, String> comboBadges;

  /// VK -> 该键所属程序的颜色（模式 2 用颜色区分两个程序的键组）
  final Map<int, Color> keyColors;

  final ValueChanged<int>? onKeyTap;

  /// 紧凑模式（对话框内使用）
  final bool compact;

  const KeyboardMap({
    super.key,
    required this.occupiedKeys,
    required this.boundKeys,
    this.ownerOf,
    this.takenCombos = const <int, List<String>>{},
    this.comboBadges = const <int, String>{},
    this.keyColors = const <int, Color>{},
    this.onKeyTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 横向 22 个键宽（主键区 15 + 编辑区 3 + 小键盘 4），纵向最多 6 行；
        // 键宽同时受可用宽度和可用高度限制，空间不够就等比缩小，
        // 保证整块键盘永远落在给定区域内（不会把下方按钮挤出去）。
        const columns = 22.0;
        const rows = 6.0;
        const gapRatio = 0.1;
        final availW =
            constraints.maxWidth.isFinite ? constraints.maxWidth : 1000.0;
        final availH =
            constraints.maxHeight.isFinite ? constraints.maxHeight : 340.0;
        var unit = availW / (columns + gapRatio * 2);
        final byHeight = availH / (rows + gapRatio * (rows - 1));
        if (byHeight < unit) unit = byHeight;
        // 下限放到 13：窗口矮时优先保住整块键盘可见，而不是让它溢出
        unit = unit.clamp(compact ? 12.0 : 13.0, compact ? 38.0 : 72.0);
        final gap = unit * gapRatio;
        final scale = unit / 42.0;
        final mainWidth = 15.0 * unit - gap;
        final editWidth = 3.0 * unit - gap;
        final numpadWidth = 4.0 * unit - gap;
        final blockGap = unit * 0.33;
        final naturalWidth =
            mainWidth + blockGap + editWidth + blockGap + numpadWidth;

        // 高度有富余时把行间距拉开，让整块键盘铺满下段区域
        final surplus = availH - (rows * unit + (rows - 1) * gap);
        var rowGap = gap;
        if (surplus > 0) {
          rowGap = (gap + surplus / (rows - 1)).clamp(gap, unit * 1.15);
        }
        final naturalHeight = rows * unit + (rows - 1) * rowGap;

        Widget block(List<List<KeyDef>> keyRows) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < keyRows.length; i++) ...[
                if (i > 0) SizedBox(height: rowGap),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var j = 0; j < keyRows[i].length; j++) ...[
                      if (j > 0) SizedBox(width: gap),
                      _buildKey(keyRows[i][j], unit, gap, scale),
                    ],
                  ],
                ),
              ],
            ],
          );
        }

        Widget chart = SizedBox(
          width: naturalWidth,
          height: naturalHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(width: mainWidth, child: block(kMainRows)),
              SizedBox(width: blockGap),
              block(kEditRows),
              SizedBox(width: blockGap),
              block(kNumpadRows),
            ],
          ),
        );

        // 兜底：万一 clamp 之后仍然超出给定区域，整体等比缩到区域内
        if (naturalWidth > availW + 0.5 || naturalHeight > availH + 0.5) {
          chart = FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.topCenter,
            child: chart,
          );
        }
        return chart;
      },
    );
  }

  Widget _buildKey(KeyDef def, double unit, double gap, double scale) {
    final width = def.w * unit - gap;

    if (def.vk <= 0) {
      return SizedBox(width: width, height: unit - gap);
    }

    final occupied = occupiedKeys.contains(def.vk);
    final bound = boundKeys.contains(def.vk);
    final takenCombosHere = takenCombos[def.vk] ?? const <String>[];
    final badge = comboBadges[def.vk];

    final programColor = keyColors[def.vk];

    Color bg;
    Color fg;
    Color? border;
    if (programColor != null) {
      // 模式 2：属于某个程序的键用该程序的颜色
      bg = programColor;
      fg = Colors.white;
      border = Color.alphaBlend(
        Colors.black.withValues(alpha: 0.28),
        programColor,
      );
    } else if (bound) {
      bg = AppColors.keyBound;
      fg = AppColors.keyTextOnDark;
      border = AppColors.brandDark;
    } else if (occupied || takenCombosHere.isNotEmpty) {
      bg = AppColors.keyTaken;
      fg = AppColors.keyTextTaken;
      border = AppColors.keyTaken;
    } else {
      bg = AppColors.keyFree;
      fg = AppColors.keyTextFree;
      border = AppColors.borderStrong;
    }

    final name = ownerOf?.call(def.vk);
    String tip;
    if (name != null) {
      tip = '${vkLabel(def.vk)} — $name';
      if (takenCombosHere.isNotEmpty) {
        tip = t('kbd.tipCombo',
            {'key': tip, 'combos': takenCombosHere.join('、')});
      }
    } else if (takenCombosHere.isNotEmpty) {
      tip = t('kbd.tipCombosOnly', {
        'key': vkLabel(def.vk),
        'combos': takenCombosHere.join('、'),
      });
    } else if (occupied) {
      tip = t('kbd.tipTaken', {'key': vkLabel(def.vk)});
    } else {
      tip = vkLabel(def.vk);
    }

    Widget text;
    if (badge != null && badge.isNotEmpty) {
      text = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            badge,
            maxLines: 1,
            overflow: TextOverflow.clip,
            style: TextStyle(
              fontSize: (compact ? 6.5 : 7.5) * scale,
              height: 1.0,
              fontWeight: FontWeight.w700,
              color: fg.withValues(alpha: 0.92),
            ),
          ),
          SizedBox(height: 1 * scale),
          Text(
            def.label,
            maxLines: 1,
            overflow: TextOverflow.clip,
            style: TextStyle(
              fontSize: (compact ? 9 : 10) * scale,
              height: 1.0,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      );
    } else if (def.sub != null && def.w <= 1.0) {
      text = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            def.label,
            style: TextStyle(
              fontSize: 11 * scale,
              height: 1.0,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
          SizedBox(height: 2 * scale),
          Text(
            def.sub!,
            style: TextStyle(fontSize: 8 * scale, height: 1.0, color: fg),
          ),
        ],
      );
    } else {
      text = Text(
        def.label,
        maxLines: 1,
        overflow: TextOverflow.clip,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: (compact ? 9.5 : 10.5) * scale,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      );
    }

    return _KeyCap(
      width: width,
      height: unit - gap,
      bg: bg,
      border: border,
      enabled: def.bindable && onKeyTap != null,
      tooltip: tip,
      onTap: () => onKeyTap?.call(def.vk),
      child: text,
    );
  }
}

class _KeyCap extends StatefulWidget {
  final double width;
  final double height;
  final Color bg;
  final Color? border;
  final bool enabled;
  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  const _KeyCap({
    required this.width,
    required this.height,
    required this.bg,
    required this.border,
    required this.enabled,
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  @override
  State<_KeyCap> createState() => _KeyCapState();
}

class _KeyCapState extends State<_KeyCap> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final bg = _hover && widget.enabled
        ? Color.alphaBlend(Colors.white.withValues(alpha: 0.12), widget.bg)
        : widget.bg;

    final box = Container(
      width: widget.width,
      height: widget.height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: widget.border ?? AppColors.borderStrong,
          width: 1,
        ),
      ),
      child: widget.child,
    );

    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 450),
      child: MouseRegion(
        cursor: widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: widget.enabled
            ? GestureDetector(onTap: widget.onTap, child: box)
            : box,
      ),
    );
  }
}

/// 键盘图三态图例
class KeyboardLegend extends StatelessWidget {
  final bool compact;

  /// 需要额外说明的程序配色（模式 2）：颜色 + 程序名
  final List<(Color, String)> programChips;

  /// 竖排显示（放在键盘图右侧，节省上方高度）
  final bool vertical;

  const KeyboardLegend({
    super.key,
    this.compact = false,
    this.programChips = const <(Color, String)>[],
    this.vertical = false,
  });

  @override
  Widget build(BuildContext context) {
    Widget chip(Color color, String text) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(3),
                border: Border.all(color: AppColors.borderStrong, width: 1),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 2,
              softWrap: true,
              style: const TextStyle(fontSize: 11.5, color: AppColors.textSub),
            ),
          ),
        ],
      );
    }

    final items = <Widget>[
      for (final item in programChips) chip(item.$1, item.$2),
      chip(AppColors.keyBound, t('legend.bound')),
      chip(AppColors.keyTaken, t('legend.taken')),
      chip(AppColors.keyFree, t('legend.free')),
    ];

    if (vertical) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            items[i],
          ],
        ],
      );
    }

    return Wrap(
      spacing: 16,
      runSpacing: 6,
      children: items,
    );
  }
}
