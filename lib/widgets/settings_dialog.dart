import 'package:flutter/material.dart';

import '../i18n/i18n.dart';
import '../services/native_bridge.dart';
import '../services/update_service.dart';
import '../state/app_state.dart';

/// 打开设置区（独立对话框，不占用主界面三段布局的可用空间）
Future<void> showSettingsDialog(BuildContext context, AppState state) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => SettingsDialog(state: state),
  );
}

class SettingsDialog extends StatefulWidget {
  const SettingsDialog({super.key, required this.state});

  final AppState state;

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  bool _autoStart = false;
  bool _autoStartLoading = true;
  String? _autoStartError;

  bool _checking = false;
  UpdateStatus? _updateStatus;
  String _updateArg = '';
  String? _updateUrl;

  @override
  void initState() {
    super.initState();
    _loadAutoStart();
  }

  // ---------------------------------------------------------- 开机自启

  Future<void> _loadAutoStart() async {
    final real = await NativeBridge.getAutoStart();
    if (!mounted) return;
    setState(() {
      _autoStart = real;
      _autoStartLoading = false;
    });
  }

  Future<void> _toggleAutoStart(bool value) async {
    setState(() {
      _autoStart = value;
      _autoStartError = null;
      _autoStartLoading = true;
    });
    final ok = await NativeBridge.setAutoStart(value);
    // 无论写入结果如何，最终状态一律以注册表真实状态为准
    final real = await NativeBridge.getAutoStart();
    if (!mounted) return;
    setState(() {
      _autoStart = real;
      _autoStartLoading = false;
      _autoStartError =
          (ok && real == value) ? null : t('settings.autostartFail');
    });
  }

  // ---------------------------------------------------------- 检查更新

  Future<void> _checkUpdate() async {
    setState(() {
      _checking = true;
      _updateStatus = null;
      _updateArg = '';
      _updateUrl = null;
    });
    final info = await UpdateService.checkLatest();
    if (!mounted) return;
    setState(() {
      _checking = false;
      // 只记录状态，文案在 build 时按当前语言生成，切换语言后可即时更新
      _updateStatus = info.status;
      switch (info.status) {
        case UpdateStatus.noRepo:
          _updateArg = '';
        case UpdateStatus.upToDate:
          _updateArg = kAppVersion;
        case UpdateStatus.hasUpdate:
          _updateArg = info.latestVersion;
          _updateUrl = info.releaseUrl;
        case UpdateStatus.failed:
          _updateArg = info.error;
      }
    });
  }

  // ---------------------------------------------------------- UI

  /// 按当前语言生成检查更新结果文案
  String? _updateText() {
    final status = _updateStatus;
    if (status == null) return null;
    switch (status) {
      case UpdateStatus.noRepo:
        return t('settings.noRepo');
      case UpdateStatus.upToDate:
        return t('settings.upToDate', {'v': kAppVersion});
      case UpdateStatus.hasUpdate:
        return t('settings.newVersion', {'v': _updateArg});
      case UpdateStatus.failed:
        return t('settings.updateFail', {'err': _updateArg});
    }
  }

  @override
  Widget build(BuildContext context) {
    // 监听 AppState：语言切换后设置区自身文案立即刷新
    return AnimatedBuilder(
      animation: widget.state,
      builder: (context, _) => _buildDialog(context),
    );
  }

  Widget _buildDialog(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final updateText = _updateText();
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 620),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
              child: Row(
                children: [
                  Icon(Icons.settings, size: 18, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t('settings.title'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: t('settings.close'),
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionTitle(t('settings.groupLang')),
                    Text(
                      t('settings.langDesc'),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final lang in I18n.supported)
                          ChoiceChip(
                            label: Text(
                              I18n.nameOf(lang),
                              style: const TextStyle(fontSize: 12),
                            ),
                            selected: widget.state.language == lang,
                            onSelected: (_) =>
                                widget.state.setLanguage(lang),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _sectionTitle(t('settings.groupGeneral')),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: _autoStart,
                      title: Text(
                        t('settings.autostart'),
                        style: const TextStyle(fontSize: 13),
                      ),
                      subtitle: Text(
                        t('settings.autostartDesc'),
                        style: const TextStyle(fontSize: 11),
                      ),
                      onChanged:
                          _autoStartLoading ? null : (v) => _toggleAutoStart(v),
                    ),
                    if (_autoStartError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          _autoStartError!,
                          style: TextStyle(
                            fontSize: 11,
                            color: scheme.error,
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    _sectionTitle(t('settings.groupAbout')),
                    Row(
                      children: [
                        Text(
                          t('settings.version', {'v': kAppVersion}),
                          style: const TextStyle(fontSize: 12.5),
                        ),
                        const SizedBox(width: 12),
                        OutlinedButton(
                          onPressed: _checking ? null : _checkUpdate,
                          child: Text(
                            _checking
                                ? t('settings.checking')
                                : t('settings.checkUpdate'),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    if (updateText != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          updateText,
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    if (_updateUrl != null && _updateUrl!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: TextButton(
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(0, 28),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () =>
                              NativeBridge.openUrl(_updateUrl!),
                          child: Text(
                            t('settings.openRelease'),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
    );
  }
}
