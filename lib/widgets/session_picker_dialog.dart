import 'package:flutter/material.dart';

import '../models/audio_session.dart';
import '../i18n/i18n.dart';
import '../theme/app_theme.dart';
import '../services/process_icon.dart';

/// 「检测并选择」对话框：列出当前有可见窗口的桌面程序，多选后绑定
///
/// 不要求程序正在发声；系统进程与无窗口的后台进程都会被过滤掉。
class SessionPickerDialog extends StatefulWidget {
  final List<AudioSessionInfo> sessions;
  final Set<String> existingNames;
  final Future<List<AudioSessionInfo>> Function() onRefresh;

  const SessionPickerDialog({
    super.key,
    required this.sessions,
    required this.existingNames,
    required this.onRefresh,
  });

  @override
  State<SessionPickerDialog> createState() => _SessionPickerDialogState();
}

class _SessionPickerDialogState extends State<SessionPickerDialog> {
  final Set<String> _selected = <String>{};
  String _filter = '';
  bool _refreshing = false;
  late List<AudioSessionInfo> _sessions = List<AudioSessionInfo>.of(widget.sessions);

  List<AudioSessionInfo> get _visible {
    final items = <AudioSessionInfo>[];
    final seen = <String>{};
    for (final s in _sessions) {
      // 过滤系统声音、dll 会话与系统进程
      if (!s.isUserProgram) continue;
      final key = s.processName.toLowerCase();
      if (!seen.add(key)) continue; // 同进程多会话只留一条
      if (_filter.isEmpty) {
        items.add(s);
        continue;
      }
      final q = _filter.toLowerCase();
      if (s.processName.toLowerCase().contains(q) ||
          s.displayName.toLowerCase().contains(q)) {
        items.add(s);
      }
    }
    items.sort((a, b) =>
        a.processName.toLowerCase().compareTo(b.processName.toLowerCase()));
    return items;
  }

  int get _filteredCount =>
      widget.sessions.where((s) => !s.isUserProgram).length;

  @override
  Widget build(BuildContext context) {
    final existingLower =
        widget.existingNames.map((e) => e.toLowerCase()).toSet();
    final items = _visible;

    return Dialog(
      backgroundColor: AppColors.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: SizedBox(
        width: 520,
        height: 520,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 标题
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 12, 8),
              child: Row(
                children: [
                  const Icon(Icons.window_rounded,
                      size: 18, color: AppColors.brand),
                  const SizedBox(width: 8),
                  Text(
                    t('picker.title'),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    t('picker.count', {'n': items.length}),
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textFaint,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _refreshing
                        ? null
                        : () async {
                            setState(() => _refreshing = true);
                            final list = await widget.onRefresh();
                            if (!mounted) return;
                            setState(() {
                              _sessions = List<AudioSessionInfo>.of(list);
                              _refreshing = false;
                              _selected.removeWhere((n) => !list.any(
                                  (s) => s.processName.toLowerCase() == n));
                            });
                          },
                    icon: _refreshing
                        ? const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(strokeWidth: 1.6),
                          )
                        : const Icon(Icons.refresh_rounded, size: 15),
                    label: Text(t('picker.recheck'),
                        style: const TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),
            // 搜索
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: SizedBox(
                height: 32,
                child: TextField(
                  onChanged: (v) => setState(() => _filter = v.trim()),
                  style: const TextStyle(fontSize: 12.5),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: t('picker.searchHint'),
                    hintStyle: const TextStyle(
                        fontSize: 12, color: AppColors.textFaint),
                    prefixIcon: const Icon(Icons.search_rounded, size: 16),
                    prefixIconConstraints:
                        const BoxConstraints(minWidth: 30),
                    filled: true,
                    fillColor: AppColors.surfaceAlt,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(7),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(7),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(7),
                      borderSide: const BorderSide(color: AppColors.brand),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            // 列表
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Text(
                          items.isEmpty && _filteredCount > 0
                              ? t('picker.filteredEmpty',
                                  {'n': _filteredCount})
                              : t('picker.empty'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 12.5, color: AppColors.textFaint),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final s = items[index];
                        final name = s.processName.toLowerCase();
                        final already = existingLower.contains(name);
                        final selected = _selected.contains(name);
                        return _SessionTile(
                          session: s,
                          alreadyBound: already,
                          selected: selected,
                          // 点击即切换选中状态，可反复勾选 / 取消
                          onTap: () {
                            setState(() {
                              if (selected) {
                                _selected.remove(name);
                              } else {
                                _selected.add(name);
                              }
                            });
                          },
                        );
                      },
                    ),
            ),
            // 底部
            Container(
              padding: const EdgeInsets.fromLTRB(18, 10, 14, 12),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: Row(
                children: [
                  Text(
                    t('picker.selected', {
                      'n': _selected.length,
                      'extra': _filteredCount > 0
                          ? t('picker.filteredExtra', {'n': _filteredCount})
                          : '',
                    }),
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textSub),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(t('btn.cancel'),
                        style: const TextStyle(fontSize: 12.5)),
                  ),
                  const SizedBox(width: 6),
                  FilledButton(
                    onPressed: _selected.isEmpty
                        ? null
                        : () {
                            final picked = _sessions
                                .where((s) => _selected.contains(
                                    s.processName.toLowerCase()))
                                .toList();
                            Navigator.of(context).pop(picked);
                          },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.brand,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                    ),
                    child: Text(
                      t('picker.bind', {'n': _selected.length}),
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SessionTile extends StatelessWidget {
  final AudioSessionInfo session;
  final bool alreadyBound;
  final bool selected;
  final VoidCallback? onTap;

  const _SessionTile({
    required this.session,
    required this.alreadyBound,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.brand.withValues(alpha: 0.06)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected
                ? AppColors.brand.withValues(alpha: 0.35)
                : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.check_box_rounded
                  : Icons.check_box_outline_blank_rounded,
              size: 17,
              color: selected ? AppColors.brand : AppColors.borderStrong,
            ),
            const SizedBox(width: 8),
            // 程序自己的图标
            ProcessIconView(exePath: session.exePath, size: 22),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    session.title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    session.subtitle.isEmpty ? '—' : session.subtitle,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.textFaint),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              alreadyBound
                  ? t('picker.bound')
                  : '${session.volume.toStringAsFixed(0)}%',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: alreadyBound ? AppColors.textFaint : AppColors.textSub,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
