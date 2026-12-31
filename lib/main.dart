import 'dart:async';

import 'package:flutter/material.dart';

import 'models/audio_session.dart';
import 'models/binding.dart';
import 'models/hotkey.dart';
import 'services/native_bridge.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';
import 'utils/keyboard_layout.dart';
import 'widgets/binding_card.dart';
import 'widgets/keyboard_map.dart';
import 'widgets/session_picker_dialog.dart';
import 'i18n/i18n.dart';
import 'widgets/settings_dialog.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // 常驻后台的小工具：给图片缓存设上限，避免解码图无界增长占用私有内存
  final imageCache = PaintingBinding.instance.imageCache;
  imageCache.maximumSize = 24;
  imageCache.maximumSizeBytes = 8 << 20;
  runApp(const VoxKeyApp());
}

class VoxKeyApp extends StatelessWidget {
  const VoxKeyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VoxKey',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final AppState _state = AppState();
  Timer? _toastTimer;

  /// 模式 2：当前选中的程序（进程名，保留原始大小写）；null 表示没选
  String? _selectedName;

  /// 保存按钮上方的即时提示（「保存成功」/失败原因），1.5 秒后自动消失
  String _saveHint = '';
  bool _saveHintOk = true;
  Timer? _saveHintTimer;

  @override
  void initState() {
    super.initState();
    _state.addListener(_onStateChanged);
    _state.init();
  }

  void _onStateChanged() {
    if (_state.toast != null) {
      _toastTimer?.cancel();
      _toastTimer = Timer(const Duration(seconds: 4), () {
        _state.clearToast();
      });
    }
    // 程序被移除后清理选中态
    final alive =
        _state.bindings.map((b) => b.processName.toLowerCase()).toSet();
    if (_selectedName != null &&
        !alive.contains(_selectedName!.toLowerCase())) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _selectedName = null);
      });
    }
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    _saveHintTimer?.cancel();
    _state.removeListener(_onStateChanged);
    _state.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- 计算属性

  int get _selectedIndex {
    final name = _selectedName;
    if (name == null) return -1;
    return _state.bindings.indexWhere(
      (b) => b.processName.toLowerCase() == name.toLowerCase(),
    );
  }

  AppBinding? get _selectedBinding {
    final i = _selectedIndex;
    return i >= 0 ? _state.bindings[i] : null;
  }

  /// 程序在列表中的配色（A 紫 / B 玫红）
  Color _accentOf(int index) =>
      index >= 0 && index < kProgramAccents.length
          ? Color(kProgramAccents[index])
          : AppColors.brand;

  /// 中段·程序区上方提示
  String get _programHint {
    final list = _state.bindings;
    if (_state.mode == 1) {
      if (list.length < 2) return t('hint.m1.need2');
      return t('hint.m1.ready');
    }
    if (list.isEmpty) return t('hint.m2.empty');
    final b = _selectedBinding;
    if (b == null) return t('hint.m2.step1');
    if (b.fnKey == null) return t('hint.m2.fn', {'name': b.displayName});
    if (b.downKey == null || b.upKey == null) {
      return t('hint.m2.vol', {'name': b.displayName});
    }
    return t('hint.m2.done',
        {'name': b.displayName, 'key': b.fnKey!.label});
  }

  /// 下段·键盘区上方提示
  String get _keyboardHint {
    if (_state.mode == 1) {
      final bound = _state.pairs.where((p) => p.isBound).toList();
      if (bound.isNotEmpty) {
        return t('hint.kb.bound', {'key': bound.first.keyLabel});
      }
      return t('hint.kb.empty');
    }
    final b = _selectedBinding;
    if (b == null) return t('hint.kb.select');
    if (b.fnKey == null) return t('hint.kb.fn', {'name': b.displayName});
    if (b.downKey == null || b.upKey == null) return t('hint.kb.vol');
    return t('hint.kb.done', {
      'fn': b.fnKey!.label,
      'down': b.downKey!.label,
      'up': b.upKey!.label,
    });
  }

  // ---------------------------------------------------------------- 布局

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: AnimatedBuilder(
        animation: _state,
        builder: (context, _) {
          return Column(
            children: [
              _buildHeader(),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final availH =
                          c.maxHeight.isFinite ? c.maxHeight : 620.0;
                      final programSection = _buildProgramSection();
                      // 窗口矮到连「卡片 + 键盘 + 按钮」都排不下时，
                      // 退化成整页可滚动，绝不把任何内容裁掉
                      if (availH < 430) {
                        return SingleChildScrollView(
                          child: Column(
                            children: [
                              programSection,
                              const SizedBox(height: 14),
                              SizedBox(
                                height: 300,
                                child: _buildKeyboardSection(),
                              ),
                            ],
                          ),
                        );
                      }
                      // 键盘区保底高度（含保存按钮），保证按钮永远在窗口内。
                      // 模式 2 的卡片多一行键位绑定，需要把保底高度让出一点，
                      // 才能让两张卡片（含绑定按钮）在默认窗口内完整显示。
                      final double keyboardMin =
                          _state.mode == 2 ? 178.0 : 200.0;
                      final double programMax =
                          (availH - 14 - keyboardMin).clamp(180.0, availH);
                      return Column(
                        children: [
                          // 中段：优先让程序卡片完整显示（不被裁），
                          // 只有超过可用高度时才会在自己内部滚动
                          ConstrainedBox(
                            constraints: BoxConstraints(maxHeight: programMax),
                            child: SingleChildScrollView(
                              child: programSection,
                            ),
                          ),
                          const SizedBox(height: 14),
                          // 下段：吃掉剩余高度；键盘图按给定高度自适应缩小，
                          // 保存按钮固定在卡片最底部，任何窗口高度下都可见
                          Expanded(child: _buildKeyboardSection()),
                        ],
                      );
                    },
                  ),
                ),
              ),
              _buildStatusBar(),
            ],
          );
        },
      ),
    );
  }

  // 上段：标题栏
  Widget _buildHeader() {
    return Container(
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Image.asset(
            'assets/logo.png',
            width: 26,
            height: 26,
            filterQuality: FilterQuality.high,
            errorBuilder: (c, e, s) => const Icon(
              Icons.filter_vintage_rounded,
              size: 24,
              color: AppColors.brand,
            ),
          ),
          const SizedBox(width: 9),
          const Text(
            'VoxKey',
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(width: 4),
          // 左上角齿轮：打开设置区（独立对话框，不占用三段布局空间）
          IconButton(
            tooltip: t('settings.open'),
            onPressed: () => showSettingsDialog(context, _state),
            icon: const Icon(Icons.settings_rounded, size: 18),
            color: AppColors.textSub,
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
          ),
          const SizedBox(width: 8),
          _ModeSwitch(
            mode: _state.mode,
            onChanged: (m) {
              setState(() => _selectedName = null);
              _state.setMode(m);
            },
          ),
          const SizedBox(width: 14),
          Container(width: 1, height: 16, color: AppColors.border),
          const SizedBox(width: 12),
          Text(
            t('app.subtitle'),
            style: const TextStyle(fontSize: 11.5, color: AppColors.textFaint),
          ),
          const Spacer(),
          if (_state.mode == 2) ...[
            TextButton.icon(
              onPressed: () {
                final count = _state.applyDefaultCombos();
                _state.showToast(count > 0
                    ? t('toast.defaultCombos', {'n': count})
                    : t('toast.allConfigured'));
              },
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 30),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              icon: const Icon(Icons.auto_awesome_rounded, size: 14),
              label: Text(t('header.applyDefault'),
                  style: const TextStyle(fontSize: 11.5)),
            ),
            const SizedBox(width: 8),
            Text(
              t('header.step'),
              style: const TextStyle(fontSize: 11.5, color: AppColors.textSub),
            ),
            const SizedBox(width: 6),
            _StepSelector(value: _state.step, onChanged: _state.setStep),
            const SizedBox(width: 12),
          ],
        ],
      ),
    );
  }

  // 中段：程序与音量
  Widget _buildProgramSection() {
    final list = _state.bindings;
    return _panel(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 标题行：只放标题、数量与操作按钮（提示文字统一放在下方卡片区的上方）
          Row(
            children: [
              Text(
                t('sec.programs'),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(width: 8),
              _badge('${list.length}/2', AppColors.brandSoft, AppColors.brand),
              const Spacer(),
              if (list.isNotEmpty)
                TextButton(
                  onPressed: _confirmClearAll,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textFaint,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 32),
                  ),
                  child: Text(t('btn.clear'),
                      style: const TextStyle(fontSize: 11.5)),
                ),
              const SizedBox(width: 6),
              FilledButton.icon(
                onPressed: _state.busy ? null : _detect,
                icon: _state.busy
                    ? const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.6,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.search_rounded, size: 15),
                label: Text(t('btn.detect'),
                    style: const TextStyle(fontSize: 12.5)),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.brand,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // 提示文字放在程序卡片上方
          _hintLine(_programHint),
          const SizedBox(height: 10),
          if (list.isEmpty)
            _emptyState()
          else
            LayoutBuilder(
              builder: (context, cc) {
                const double gap = 16;
                // 可用宽度可能无界（极端约束），退回一个安全默认值，避免除零/无限宽
                final bool bounded =
                    cc.hasBoundedWidth && cc.maxWidth.isFinite && cc.maxWidth > 0;
                final double availW = bounded ? cc.maxWidth : 900.0;
                // 显式宽度：每张卡片固定拿「(容器宽 - 间距) / 2」，
                // 不再用 Expanded 让卡片内部控件去反推父宽度，杜绝横向溢出
                final double cardW = ((availW - gap) / 2).clamp(200.0, availW);
                if (list.length == 1) {
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: availW < 620 ? availW : 620,
                      child: _buildCard(list[0], 0),
                    ),
                  );
                }
                // 容器太窄（两列放不下 330 宽的卡片）时改为上下排列，
                // 保证程序名、滑块与百分比框都能完整显示
                if (availW < 2 * 330 + gap) {
                  return Column(
                    children: [
                      for (var i = 0; i < list.length; i++) ...[
                        if (i > 0) const SizedBox(height: gap),
                        SizedBox(
                          width: availW,
                          child: _buildCard(list[i], i),
                        ),
                      ],
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < list.length; i++) ...[
                      if (i > 0) const SizedBox(width: gap),
                      SizedBox(
                        width: cardW,
                        child: _buildCard(list[i], i),
                      ),
                    ],
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  // 下段：键盘布局
  Widget _buildKeyboardSection() {
    final keyColors = <int, Color>{};
    final chips = <(Color, String)>[];
    if (_state.mode == 2) {
      _state.keyProgramIndex.forEach((vk, idx) {
        keyColors[vk] = _accentOf(idx);
      });
      for (var i = 0; i < _state.bindings.length; i++) {
        chips.add((_accentOf(i), _state.bindings[i].displayName));
      }
    }
    return _panel(
      child: LayoutBuilder(
        builder: (context, kc) {
          // 高度特别紧时先收起图例，把空间让给键盘图与保存按钮
          final bool tight = kc.maxHeight.isFinite && kc.maxHeight < 250;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    t('sec.keyboard'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => _state.probeOccupiedKeys(),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 26),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 14),
                    label: Text(t('btn.reprobe'),
                        style: const TextStyle(fontSize: 11.5)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              // 提示文字放在键盘图上方
              _hintLine(_keyboardHint),
              const SizedBox(height: 4),
              // 键盘图吃掉所有剩余高度：空间不够时自己等比缩小，
              // 绝不把下面的保存按钮顶出可视区；图例竖排在右侧，
              // 不再占用键盘图上方的高度
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: ClipRect(
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: KeyboardMap(
                            occupiedKeys: _state.takenVks,
                            boundKeys: _state.boundVks,
                            takenCombos: _state.takenCombosByVk,
                            comboBadges: _state.comboBadges,
                            keyColors: keyColors,
                            ownerOf: _state.ownerOfKey,
                            onKeyTap: _onKeyTap,
                          ),
                        ),
                      ),
                    ),
                    if (chips.isNotEmpty && !tight) ...[
                      const SizedBox(width: 20),
                      SizedBox(
                        width: 148,
                        child: KeyboardLegend(
                          programChips: chips,
                          compact: true,
                          vertical: true,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 6),
              // 保存结果即时提示（位于按钮上方，1.5 秒后随窗口最小化一起消失）
              if (_saveHint.isNotEmpty) ...[
                Center(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: (_saveHintOk
                              ? AppColors.brand
                              : const Color(0xFFD93F3F))
                          .withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _saveHintOk
                              ? Icons.check_circle_rounded
                              : Icons.error_outline_rounded,
                          size: 15,
                          color: _saveHintOk
                              ? AppColors.brand
                              : const Color(0xFFD93F3F),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _saveHint,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: _saveHintOk
                                ? AppColors.brand
                                : const Color(0xFFD93F3F),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              // 键盘区最下方：保存设置（保存后提示 1.5 秒再最小化窗口）
              Center(
                child: SizedBox(
                  height: 40,
                  child: FilledButton.icon(
                    onPressed: _state.busy ? null : _onSaveSettings,
                    icon: const Icon(Icons.save_rounded, size: 17),
                    label: Text(
                      t('btn.save'),
                      style: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.brand,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 30, vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// 保存设置：立即落盘，提示「保存成功」，1.5 秒后最小化主窗口
  Future<void> _onSaveSettings() async {
    final ok = await _state.saveNow();
    if (!mounted) return;
    _saveHintTimer?.cancel();
    setState(() {
      _saveHintOk = ok;
      _saveHint = ok ? t('save.ok') : t('save.fail');
    });
    _saveHintTimer = Timer(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      setState(() => _saveHint = '');
    });
    if (!ok) return;
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    if (!mounted) return;
    await NativeBridge.minimizeMainWindow();
  }

  Widget _panel({required Widget child}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }

  /// 统一的一条上方提示
  Widget _hintLine(String text) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 1),
              child: Icon(Icons.info_outline_rounded,
                  size: 13, color: AppColors.textFaint),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                text,
                maxLines: 2,
                style: const TextStyle(
                  fontSize: 11.5,
                  height: 1.35,
                  color: AppColors.textSub,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _badge(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }

  Widget _buildCard(AppBinding b, int index) {
    final lower = b.processName.toLowerCase();
    final selected = _state.mode == 2
        ? (_selectedName?.toLowerCase() == lower)
        : false;
    return BindingCard(
      key: ValueKey<String>(b.processName),
      binding: b,
      mode: _state.mode,
      selected: selected,
      accent: _state.mode == 2 ? _accentOf(index) : AppColors.brand,
      onTap: () => _toggleSelect(b, index),
      isMedia: _state.isMediaApp(b),
      onHighPreview: (v) => _state.previewVolume(b, v),
      onLowPreview: (v) => _state.previewVolume(b, v),
      onHighChanged: (v) => _state.setPreset(b, high: true, value: v),
      onLowChanged: (v) => _state.setPreset(b, high: false, value: v),
      onBindHint: (slot) => _hintBinding(b, slot),
      onClearKey: (slot) => _clearKey(b, slot),
      onAutoPauseChanged: (v) => _state.setAutoPause(b, v),
      onRemove: () {
        setState(() {
          if (_selectedName?.toLowerCase() == lower) _selectedName = null;
        });
        _state.removeBinding(b);
      },
    );
  }

  Widget _emptyState() {
    return SizedBox(
      height: 132,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.volume_up_rounded, size: 34, color: AppColors.borderStrong),
          const SizedBox(height: 10),
          Text(
            t('empty.title'),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textSub,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            t('empty.hint', {'n': _state.bindings.length}),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11.5, color: AppColors.textFaint),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBar() {
    final toast = _state.toast;
    final missing = _state.plannedKeyCount - _state.registeredCount;
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _state.registeredCount > 0
                  ? AppColors.ok
                  : AppColors.textFaint,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            t('status.registered', {'n': _state.registeredCount}),
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textSub,
            ),
          ),
          if (missing > 0) ...[
            const SizedBox(width: 8),
            Text(
              t('status.missing', {
                'plan': _state.plannedKeyCount,
                'miss': missing,
              }),
              style: const TextStyle(fontSize: 11, color: AppColors.warn),
            ),
          ],
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              toast ?? '',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, color: AppColors.textSub),
            ),
          ),
          if (_state.takenVks.isNotEmpty) ...[
            Text(
              t('status.taken', {'n': _state.takenVks.length}),
              style:
                  const TextStyle(fontSize: 10.5, color: AppColors.textFaint),
            ),
            const SizedBox(width: 10),
          ],
          const Text(
            r'配置：%APPDATA%\VoxKey\config.json',
            style: TextStyle(fontSize: 10.5, color: AppColors.textFaint),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- 交互

  /// 点卡片：模式 2 单选（选中态高亮）；模式 1 只提示当前切换键状态
  void _toggleSelect(AppBinding b, int index) {
    if (_state.mode == 1) {
      final bound = _state.pairs.where((p) => p.isBound).toList();
      if (bound.isEmpty) {
        _state.showToast(t('toast.m1.click'));
      } else {
        _state.showToast(t('toast.m1.state', {
          'name': bound.first.aHigh ? b.displayName : t('otherProgram'),
        }));
      }
      return;
    }
    final lower = b.processName.toLowerCase();
    setState(() {
      _selectedName = _selectedName?.toLowerCase() == lower ? null : b.processName;
    });
    final now = _selectedBinding;
    if (now == null) {
      _state.showToast(t('toast.deselected', {'name': b.displayName}));
      return;
    }
    if (now.fnKey == null) {
      _state.showToast(t('toast.m2.pickFn', {'name': b.displayName}));
    } else if (now.downKey == null || now.upKey == null) {
      _state.showToast(t('toast.m2.pickVol', {'name': b.displayName}));
    } else {
      _state.showToast(t('toast.m2.done3', {'name': b.displayName}));
    }
  }

  /// 卡片上的键方块被点：把注意力引到键盘布局
  void _hintBinding(AppBinding b, int slot) {
    if (_state.mode == 1) {
      _state.showToast(t('toast.m1.shared'));
      return;
    }
    setState(() => _selectedName = b.processName);
    final role = switch (slot) {
      0 => t('role.fn'),
      2 => t('role.down'),
      _ => t('role.up'),
    };
    if (slot == 0) {
      _state.showToast(t('toast.m2.pickRole',
          {'name': b.displayName, 'role': role}));
    } else {
      _state.showToast(t('toast.m2.pickRole2',
          {'name': b.displayName, 'role': role}));
    }
  }

  Future<void> _clearKey(AppBinding b, int slot) async {
    if (slot == 0) {
      await _state.clearFnKey(b);
      _state.showToast(t('toast.clear.fn', {'name': b.displayName}));
      return;
    }
    await _state.clearKey(b, slot);
    _state.showToast(t('toast.clear.vol', {
      'name': b.displayName,
      'role': slot == 2 ? t('role.down') : t('role.up'),
    }));
  }

  Future<void> _detect() async {
    if (_state.bindings.length >= kMaxPrograms) {
      _state.showToast(t('toast.max2'));
      return;
    }
    await _state.refreshProcesses(silent: true);
    if (!mounted) return;
    final picked = await showDialog<List<AudioSessionInfo>>(
      context: context,
      builder: (_) => SessionPickerDialog(
        sessions: _state.processes,
        existingNames: _state.bindings.map((b) => b.processName).toSet(),
        onRefresh: () async {
          await _state.refreshProcesses(silent: true);
          return _state.processes;
        },
      ),
    );
    if (picked == null || picked.isEmpty) return;
    final room = kMaxPrograms - _state.bindings.length;
    final take = picked.length > room ? picked.sublist(0, room) : picked;
    await _state.addSessions(take);
    if (picked.length > room) {
      _state.showToast(t('toast.max2'));
    }
  }

  /// 键盘布局上点键：不弹窗，按当前状态直接完成绑定 / 解除
  Future<void> _onKeyTap(int vk) async {
    if (_state.mode == 1) {
      await _onMode1Key(vk);
      return;
    }
    await _onMode2Key(vk);
  }

  /// 模式 1：一个键绑两个程序，按一下切窗口 + 高低音互换
  Future<void> _onMode1Key(int vk) async {
    final label = vkLabel(vk);
    final existing = _state.pairForVk(vk);
    if (existing != null) {
      await _state.clearVkEverywhere(vk);
      _state.showToast(t('toast.clear.pair', {'key': label}));
      return;
    }

    // 单键切换必须是真的按一下，修饰键单独注册成热键没有意义
    const modifierVks = <int>{0x10, 0x11, 0x12, 0x5B, 0x5C, 0x5D};
    if (modifierVks.contains(vk)) {
      _state.showToast(t('toast.modifier.m1', {'key': label}));
      return;
    }
    if (_state.occupiedKeys.contains(vk)) {
      _state.showToast(t('toast.occupied', {'key': label}));
      return;
    }

    final list = _state.bindings;
    if (list.length < 2) {
      _state.showToast(t('toast.need2', {'n': list.length}));
      return;
    }
    await _state.assignPair(
      HotkeyCombo(vk),
      list[0].processName,
      list[1].processName,
    );
    _state.showToast(t('toast.pair.bound', {
      'key': label,
      'a': list[0].displayName,
      'b': list[1].displayName,
    }));
  }

  /// 模式 2：选程序 → 点功能键 → 点减音键 → 点加音键（全程不弹窗）
  Future<void> _onMode2Key(int vk) async {
    final label = vkLabel(vk);
    final b = _selectedBinding;
    if (b == null) {
      _state.showToast(t('toast.selectCard'));
      return;
    }

    // 点到自己已绑的键 → 解除
    if (b.fnKey != null && b.fnKey!.vk == vk) {
      await _state.clearFnKey(b);
      _state.showToast(
          t('toast.clear.fnKey', {'name': b.displayName, 'key': label}));
      return;
    }
    if (b.downKey != null && b.downKey!.vk == vk) {
      await _state.clearKey(b, 2);
      _state.showToast(
          t('toast.clear.downKey', {'name': b.displayName, 'key': label}));
      return;
    }
    if (b.upKey != null && b.upKey!.vk == vk) {
      await _state.clearKey(b, 1);
      _state.showToast(
          t('toast.clear.upKey', {'name': b.displayName, 'key': label}));
      return;
    }

    const modifierVks = <int>{0x10, 0x11, 0x12, 0x5B, 0x5C, 0x5D};
    if (modifierVks.contains(vk)) {
      _state.showToast(t('toast.modifier.m2', {'key': label}));
      return;
    }
    if (_state.occupiedKeys.contains(vk)) {
      _state.showToast(t('toast.occupied', {'key': label}));
      return;
    }
    final owner = _state.vkOwner(vk, except: b);
    if (owner != null) {
      _state.showToast(t('toast.bound.owner', {'key': label, 'owner': owner}));
      return;
    }

    if (b.fnKey == null) {
      await _state.bindFnKey(b, HotkeyCombo(vk));
      _state.showToast(
          t('toast.fn.set', {'key': label, 'name': b.displayName}));
      return;
    }
    if (b.downKey == null) {
      await _state.bindKey(b, 2, HotkeyCombo(vk));
      _state.showToast(t('toast.down.set', {'key': label}));
      return;
    }
    if (b.upKey == null) {
      await _state.bindKey(b, 1, HotkeyCombo(vk));
      _state.showToast(t('toast.combo.done', {
        'fn': b.fnKey!.label,
        'down': b.downKey!.label,
        'up': label,
      }));
      return;
    }
    _state.showToast(t('toast.m2.allset', {'name': b.displayName}));
  }

  Future<void> _confirmClearAll() async {
    final ok = await _confirm(
      t('confirm.clearTitle'),
      t('confirm.clearBody', {'n': _state.bindings.length}),
    );
    if (ok == true) {
      setState(() => _selectedName = null);
      await _state.clearAllBindings();
      _state.showToast(t('toast.clearedAll'));
    }
  }

  Future<bool?> _confirm(String title, String content) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
        content: Text(
          content,
          style: const TextStyle(fontSize: 12.5, color: AppColors.textSub),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(t('btn.cancel'),
                style: const TextStyle(fontSize: 12.5)),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.brand,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            ),
            child: Text(t('btn.ok'),
                style: const TextStyle(fontSize: 12.5)),
          ),
        ],
      ),
    );
  }
}

/// 全局模式切换：模式 1 单键循环切换 / 模式 2 功能键+ 加减键调节
class _ModeSwitch extends StatelessWidget {
  final int mode;
  final ValueChanged<int> onChanged;

  const _ModeSwitch({required this.mode, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _item(1, t('mode.1')),
          _item(2, t('mode.2')),
        ],
      ),
    );
  }

  Widget _item(int value, String label) {
    final active = mode == value;
    return GestureDetector(
      onTap: () => onChanged(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppColors.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active
                ? AppColors.brand.withValues(alpha: 0.35)
                : Colors.transparent,
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 3,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            color: active ? AppColors.brand : AppColors.textSub,
          ),
        ),
      ),
    );
  }
}

/// 模式 2 的升降步长选择
class _StepSelector extends StatelessWidget {
  final double value;
  final ValueChanged<double> onChanged;

  const _StepSelector({required this.value, required this.onChanged});

  static const List<double> _options = [5, 10, 15, 20, 25];

  @override
  Widget build(BuildContext context) {
    final current = _options.contains(value) ? value : 10.0;
    return Container(
      height: 28,
      padding: const EdgeInsets.only(left: 8, right: 2),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: AppColors.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<double>(
          value: current,
          isDense: true,
          icon: const Icon(Icons.expand_more_rounded,
              size: 15, color: AppColors.textSub),
          style: const TextStyle(fontSize: 11.5, color: AppColors.text),
          dropdownColor: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          items: [
            for (final v in _options)
              DropdownMenuItem<double>(
                value: v,
                child: Text(
                  '${v.toStringAsFixed(0)}%',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}
