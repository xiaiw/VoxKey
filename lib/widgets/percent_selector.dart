import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../i18n/i18n.dart';

/// 百分比预设行：滑块 + 可展开的精确百分比下拉
///
/// [onPreview] 在拖动过程中持续回调，用于实时改变程序音量；
/// [onChanged] 在拖动结束时回调，用于写入预设值。
class PercentRow extends StatefulWidget {
  final String label;
  final Color accent;
  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onPreview;

  const PercentRow({
    super.key,
    required this.label,
    required this.accent,
    required this.value,
    required this.onChanged,
    this.onPreview,
  });

  @override
  State<PercentRow> createState() => _PercentRowState();
}

class _PercentRowState extends State<PercentRow> {
  late double _local = widget.value.clamp(0.0, 100.0).toDouble();
  bool _dragging = false;

  @override
  void didUpdateWidget(covariant PercentRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dragging) return;
    if ((oldWidget.value - widget.value).abs() > 0.01) {
      _local = widget.value.clamp(0.0, 100.0).toDouble();
    }
  }

  void _commit(double v) {
    setState(() => _local = v.clamp(0.0, 100.0).toDouble());
    widget.onChanged(_local);
  }

  @override
  Widget build(BuildContext context) {
    final sliderTheme = SliderTheme.of(context).copyWith(
      activeTrackColor: widget.accent,
      inactiveTrackColor: AppColors.border,
      thumbColor: widget.accent,
      thumbShape: const RoundSliderThumbShape(
        enabledThumbRadius: 6,
        elevation: 1.5,
      ),
      overlayColor: widget.accent.withValues(alpha: 0.12),
      trackHeight: 3.5,
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 11),
    );

    return Row(
      children: [
        SizedBox(
          width: 56,
          child: Text(
            widget.label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSub,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: sliderTheme,
            child: Slider(
              value: _local,
              min: 0,
              max: 100,
              divisions: 100,
              onChangeStart: (_) => _dragging = true,
              onChanged: (v) {
                setState(() => _local = v);
                widget.onPreview?.call(v);
              },
              onChangeEnd: (v) {
                _dragging = false;
                widget.onChanged(v);
              },
            ),
          ),
        ),
        const SizedBox(width: 6),
        _PercentDropdown(
          value: _local,
          accent: widget.accent,
          onSelected: _commit,
        ),
      ],
    );
  }
}

class _PercentDropdown extends StatelessWidget {
  final double value;
  final Color accent;
  final ValueChanged<double> onSelected;

  const _PercentDropdown({
    required this.value,
    required this.accent,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final shown = value.round().clamp(0, 100);
    return PopupMenuButton<double>(
      tooltip: t('percent.pick'),
      offset: const Offset(0, 34),
      constraints: const BoxConstraints(maxHeight: 320, minWidth: 130),
      itemBuilder: (context) {
        return [
          for (var v = 0; v <= 100; v += 5)
            PopupMenuItem<double>(
              value: v.toDouble(),
              height: 34,
              child: Row(
                children: [
                  SizedBox(
                    width: 44,
                    child: Text(
                      '$v%',
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight:
                            v == shown ? FontWeight.w700 : FontWeight.w500,
                        color: v == shown ? accent : AppColors.text,
                      ),
                    ),
                  ),
                  if (v == shown)
                    Icon(Icons.check_rounded, size: 15, color: accent),
                ],
              ),
            ),
        ];
      },
      onSelected: onSelected,
      child: Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: AppColors.border),
        ),
        // 不设固定宽度：「100%」整体显示，不会把 % 挤到第二行
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$shown%',
              maxLines: 1,
              softWrap: false,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.expand_more_rounded,
              size: 15,
              color: AppColors.textFaint,
            ),
          ],
        ),
      ),
    );
  }
}
