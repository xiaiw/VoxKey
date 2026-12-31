import 'dart:async';

import 'package:flutter/foundation.dart';

import '../i18n/i18n.dart';
import '../models/action.dart';
import '../models/audio_session.dart';
import '../models/binding.dart';
import '../models/hotkey.dart';
import '../models/key_pair.dart';
import '../services/config_store.dart';
import '../services/native_bridge.dart';
import '../utils/keyboard_layout.dart';

/// 热键 ID 编码：1000 + 序号 * 10 + 槽位
/// 模式 1：序号 = 动作序列序号，槽位固定 1
/// 模式 2：序号 = 绑定序号，槽位 1=升一档、2=降一档
const int hotkeyIdBase = 1000;

/// 模式 2 每组键的默认功能键：程序 A 用 F9、程序 B 用 F10
const List<int> kDefaultFnVks = [0x78, 0x79];

/// 模式 2 默认的减音键 / 加音键（A：【 / 】；B：- / =，两组不重叠，配色不会互相覆盖）
const int kDefaultDownVk = 0xDB;
const int kDefaultUpVk = 0xDD;

/// 每个程序默认的（减音键, 加音键），按程序序号取用
const List<List<int>> kDefaultVolumeVks = [
  [0xDB, 0xDD], // 【 减一档 / 】 加一档
  [0xBD, 0xBB], // - 减一档 / = 加一档
];

/// 程序卡片与键盘图使用的两种程序配色（A 紫 / B 玫红）
const List<int> kProgramAccents = [0xFF7C4DFF, 0xFFE64A6B];

/// 最多同时管理的程序数量
const int kMaxPrograms = 2;

/// 媒体类程序的进程名关键字，用于决定是否显示「0% 自动暂停」勾选项
const List<String> kMediaKeywords = [
  'music',
  'player',
  'media',
  'spotify',
  'cloudmusic',
  'qqmusic',
  'kugou',
  'kuwo',
  'netease',
  'potplayer',
  'vlc',
  'mpc-hc',
  'foobar',
  'douyin',
  'bilibili',
  'iqiyi',
  'youku',
  'qqlive',
  'tencentvideo',
  'wmplayer',
  'groove',
  'tidal',
  'deezer',
  'video',
];

class _HotkeyTarget {
  final AppBinding? binding;
  final KeyPair? pair;

  /// 模式 2：1 = 升一档，2 = 降一档；模式 1 的按键对固定为 0
  final int slot;

  const _HotkeyTarget.binding(AppBinding this.binding, this.slot)
      : pair = null;

  const _HotkeyTarget.pair(KeyPair this.pair)
      : binding = null,
        slot = 0;
}

class AppState extends ChangeNotifier {
  AppConfig _config = AppConfig();

  /// 最近一次枚举到的音频会话
  List<AudioSessionInfo> sessions = const [];

  /// 最近一次枚举到的「有可见窗口的桌面程序」（检测弹窗用）
  List<AudioSessionInfo> processes = const [];

  /// 最近一次枚举到的系统媒体会话
  List<MediaSessionInfo> mediaSessions = const [];

  /// 被系统/其它程序占用的按键（不含修饰键）
  Set<int> occupiedKeys = <int>{};

  /// 被占用的组合键（HotkeyCombo.id）
  Set<String> occupiedCombos = <String>{};

  /// 本工具注册失败的键（VK -> 原因）
  Map<int, String> failedKeys = <int, String>{};

  /// 已注册成功的键数量
  int registeredCount = 0;

  bool busy = false;
  String? toast;

  StreamSubscription<HotkeyEvent>? _sub;
  Map<int, _HotkeyTarget> _idMap = {};
  Timer? _saveTimer;
  Timer? _aliveTimer;
  bool _checkingAlive = false;

  /// VK -> 被占用的组合键标签（键盘图 tooltip 用）
  Map<int, List<String>> takenCombosByVk = <int, List<String>>{};

  /// VK -> 本工具绑定的组合键标签（键盘图徽标用）
  Map<int, List<String>> boundCombosByVk = <int, List<String>>{};

  /// 拖动滑块时的节流时间戳
  final Map<String, int> _previewStamp = <String, int>{};

  /// 由本工具主动暂停播放的程序
  final Set<String> _autoPaused = <String>{};

  /// 程序重开后补设音量的重试次数：一直设不上就放弃，避免无休止轮询
  final Map<String, int> _pendingRestoreTries = <String, int>{};

  bool _runningSequence = false;

  /// 当前界面语言
  AppLang get language => I18n.current;

  /// 切换界面语言：立即生效、同步原生层文案并写入配置
  Future<void> setLanguage(AppLang lang) async {
    if (I18n.current == lang) return;
    I18n.setLang(lang);
    _config.language = I18n.codeOf(lang);
    await NativeBridge.setUiLanguage(_config.language);
    notifyListeners();
    _scheduleSave();
  }

  int get mode => _config.mode;
  double get step => _config.step;
  List<AppBinding> get bindings => _config.bindings;
  List<ActionSequence> get sequences => _config.sequences;

  /// 模式 1：一个按键 → 两个程序，按下互换状态
  List<KeyPair> get pairs => _config.pairs;

  /// 当前模式下已配置的热键总数（模式 1 一个按键算 1 个键）
  int get plannedKeyCount => mode == 1
      ? pairs.where((p) => p.isBound).length
      : bindings.fold<int>(0, (sum, b) => sum + b.mode2KeyCount);

  /// 键盘图上显示为「已绑定」的 VK 集合
  Set<int> get boundVks {
    final set = <int>{};
    if (mode == 1) {
      for (final p in pairs) {
        // 程序被关掉后按键仍然占用着，这里也要算成已占用
        if (p.key != null && p.key!.isValid) set.add(p.key!.vk);
      }
    } else {
      for (final b in bindings) {
        for (final key in [b.fnKey, b.downKey, b.upKey]) {
          if (key != null && key.isValid) set.add(key.vk);
        }
      }
    }
    return set;
  }

  /// 模式 2：VK -> 程序序号（0 / 1），键盘图按程序配色
  Map<int, int> get keyProgramIndex {
    final map = <int, int>{};
    if (mode != 2) return map;
    for (var i = 0; i < bindings.length && i < 2; i++) {
      final b = bindings[i];
      for (final key in [b.fnKey, b.downKey, b.upKey]) {
        if (key != null && key.isValid) map[key.vk] = i;
      }
    }
    return map;
  }

  /// 键盘图上显示为「被占用」的 VK 集合（无修饰键的占用 + 组合键占用）
  Set<int> get takenVks {
    final set = <int>{...occupiedKeys};
    set.addAll(takenCombosByVk.keys);
    return set;
  }

  /// 键盘图上叠加的小徽标：模式 1 显示两个程序首字母，模式 2 标出功能键 / 减 / 加
  Map<int, String> get comboBadges {
    final map = <int, String>{};
    if (mode == 1) {
      for (final p in pairs) {
        if (!p.isBound) continue;
        map[p.key!.vk] = '${_initialOf(p.a)}|${_initialOf(p.b)}';
      }
      return map;
    }
    for (final b in bindings) {
      final fn = b.fnKey;
      if (fn == null || !fn.isValid) continue;
      map[fn.vk] = 'FN';
      final down = b.downKey;
      if (down != null && down.isValid) map[down.vk] = '\u2212';
      final up = b.upKey;
      if (up != null && up.isValid) map[up.vk] = '+';
    }
    return map;
  }

  String _initialOf(String? processName) {
    if (processName == null || processName.isEmpty) return '?';
    return processName[0].toUpperCase();
  }

  Future<void> init() async {
    _config = await ConfigStore.load();
    I18n.setLang(I18n.fromCode(_config.language));
    await NativeBridge.setUiLanguage(_config.language);
    _sub = NativeBridge.hotkeyEvents().listen(_onHotkeyEvent);
    await refreshSessions(syncVolume: true, silent: true);
    await probeOccupiedKeys(silent: true);
    await applyHotkeys(silent: true);
    _startAliveWatch();
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _saveTimer?.cancel();
    _aliveTimer?.cancel();
    NativeBridge.clearHotkeys();
    super.dispose();
  }

  /// 每 1.8 秒看一眼：绑定的程序还在不在、有没有程序重开后要补设音量
  void _startAliveWatch() {
    _aliveTimer?.cancel();
    _aliveTimer = Timer.periodic(
      const Duration(milliseconds: 1800),
      (_) => unawaited(_tickAlive()),
    );
  }

  Future<void> _tickAlive() async {
    await _restorePendingVolumes();
    await _watchBoundApps();
  }

  /// 绑定的程序被关掉时：解除这条绑定、把另一个程序的音量还原
  ///
  /// 还原只动音量，不碰播放状态：视频、音乐程序原来暂停就还是暂停。
  /// 按键本身保留下来，之后按下去只提示「缺少绑定程序」。
  Future<void> _watchBoundApps() async {
    if (_checkingAlive || busy || mode != 1) return;
    _checkingAlive = true;
    try {
      // 1) 已经选进列表的程序，逐个确认还在不在
      final aliveByName = <String, bool>{};
      for (final b in List<AppBinding>.from(bindings)) {
        aliveByName[b.processName] =
            await NativeBridge.isProcessRunning(b.processName, pid: b.pid);
      }
      if (aliveByName.isEmpty) return;

      bool isAlive(String name) {
        final lower = name.toLowerCase();
        for (final entry in aliveByName.entries) {
          if (entry.key.toLowerCase() == lower) return entry.value;
        }
        return true; // 名单里查不到就当它还在，不轻举妄动
      }

      final deadLower = <String>{
        for (final entry in aliveByName.entries)
          if (entry.value == false) entry.key.toLowerCase()
      };
      if (deadLower.isEmpty) return;

      // 2) 按键对：把关掉的程序摘掉，给还活着的那个还原音量
      var pairChanged = false;
      var bothGone = false;
      String? firstGone;
      String? firstKept;

      for (final pair in List<KeyPair>.from(pairs)) {
        if (pair.key == null || !pair.key!.isValid) continue;
        final dead = <String>[];
        final kept = <String>[];
        for (final name in [pair.a, pair.b]) {
          if (name == null || name.isEmpty) continue;
          if (isAlive(name)) {
            kept.add(name);
          } else {
            dead.add(name);
          }
        }
        if (dead.isEmpty) continue;

        for (final name in kept) {
          final restored = await NativeBridge.restoreVolume(name);
          final binding = findBinding(name);
          if (binding != null) {
            if (restored != null) {
              binding.volume = restored.clamp(0.0, 100.0).toDouble();
            }
            firstKept ??= binding.displayName;
          } else {
            firstKept ??= name;
          }
          _autoPaused.remove(name);
        }
        for (final name in dead) {
          final binding = findBinding(name);
          firstGone ??= binding?.displayName ?? name;
          pair.dropProcess(name);
          _autoPaused.remove(name);
          await _rememberPendingRestore(name);
        }
        bothGone = kept.isEmpty;
        pairChanged = true;
      }

      // 3) 程序列表：把已经关掉的摘掉，卡片跟着消失，
      //    界面上才看得出「已经解绑」；重开后再从「检测并选择」选回来
      final removedNames = <String>[];
      for (final b in List<AppBinding>.from(_config.bindings)) {
        if (deadLower.contains(b.processName.toLowerCase())) {
          removedNames.add(b.displayName);
          _config.bindings.remove(b);
        }
      }

      if (removedNames.isEmpty && !pairChanged) return;

      // 两个程序都没了，这条绑定已经没有意义，连按键一起释放
      pairs.removeWhere(
          (p) => (p.a == null || p.a!.isEmpty) && (p.b == null || p.b!.isEmpty));

      final goneName =
          firstGone ?? (removedNames.isNotEmpty ? removedNames.first : '');
      await _ensureSingleAutoPause();
      _scheduleSave();
      if (pairChanged && bothGone) {
        toast = t('toast.bothAppsGone');
      } else if (firstKept != null) {
        toast = t('toast.appGone', {'name': goneName, 'kept': firstKept});
      } else {
        toast = t('toast.appUnbound', {'name': goneName});
      }
      notifyListeners();
      await applyHotkeys(silent: true);
      notifyListeners();
    } finally {
      _checkingAlive = false;
    }
  }

  /// 程序已经退出时，音量其实设不回去了（音频会话跟着一起消失）
  ///
  /// 先把「它本来该有的音量」记下来，等它下次启动再补设；
  /// 不记的话 Windows 会把这个压低的音量当成它的记忆值，重开还是小声。
  Future<void> _rememberPendingRestore(String processName) async {
    if (processName.isEmpty) return;
    final key = processName.toLowerCase();
    if (_config.pendingVolumeRestore.containsKey(key)) return;
    final original = await NativeBridge.originalVolume(processName);
    if (original == null) return;
    // 会话还在的话能直接设回去，就不用等它下次启动
    final restored = await NativeBridge.restoreVolume(processName);
    if (restored != null) return;
    _config.pendingVolumeRestore[key] = original.clamp(0.0, 100.0).toDouble();
  }

  /// 之前被关掉的程序又启动了：把音量补设回它原来的值
  ///
  /// 只补音量，不碰播放状态；设不上（刚启动还没建音频会话）就等下一轮。
  Future<void> _restorePendingVolumes() async {
    if (_config.pendingVolumeRestore.isEmpty || busy) return;
    final finished = <String>[];
    final dropped = <String>[];
    var lastValue = 0.0;
    for (final entry
        in Map<String, double>.from(_config.pendingVolumeRestore).entries) {
      final name = entry.key;
      if (!await NativeBridge.isProcessRunning(name)) continue;
      final tries = (_pendingRestoreTries[name] ?? 0) + 1;
      _pendingRestoreTries[name] = tries;
      if (tries > 120) {
        // 程序在跑却一直建不出音频会话（比如根本没出声），不再等它
        dropped.add(name);
        continue;
      }
      if (!await NativeBridge.applyVolumeRestore(name, entry.value)) continue;
      finished.add(name);
      lastValue = entry.value;
    }
    for (final name in dropped) {
      _config.pendingVolumeRestore.remove(name);
      _pendingRestoreTries.remove(name);
    }
    if (finished.isEmpty) {
      if (dropped.isNotEmpty) _scheduleSave();
      return;
    }
    for (final name in finished) {
      _config.pendingVolumeRestore.remove(name);
      _pendingRestoreTries.remove(name);
    }
    await refreshSessions(syncVolume: true, silent: true);
    final shown = finished.last;
    final binding = findBinding(shown);
    toast = t('toast.volumeRestored', {
      'name': binding?.displayName ?? shown,
      'v': lastValue.round().toString(),
    });
    _scheduleSave();
    notifyListeners();
  }

  // ------------------------------------------------------------ 会话枚举

  Future<void> refreshSessions({
    bool syncVolume = true,
    bool silent = false,
  }) async {
    if (!silent) {
      busy = true;
      notifyListeners();
    }
    try {
      final list = await NativeBridge.listSessions();
      sessions = list;
      // 同一个进程可能有多条会话，取音量最高的一条做代表
      final byName = <String, AudioSessionInfo>{};
      for (final s in list) {
        if (s.processName.isEmpty) continue;
        final key = s.processName.toLowerCase();
        final prev = byName[key];
        if (prev == null || s.volume > prev.volume) byName[key] = s;
      }
      for (final b in bindings) {
        final match = byName[b.processName.toLowerCase()];
        if (match != null) {
          b.pid = match.pid;
          b.exePath = match.exePath;
          if (syncVolume) b.volume = match.volume.clamp(0, 100).toDouble();
        } else {
          b.pid = null;
          // 保留上次读到的路径，程序暂时关闭时卡片图标仍然显示
        }
      }
      mediaSessions = await NativeBridge.listMediaSessions();
      if (!silent) {
        toast = t('toast.refreshed', {'n': list.length});
      }
    } catch (e) {
      toast = e.toString();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// 枚举当前有可见窗口的桌面程序（不要求正在发声）
  Future<void> refreshProcesses({bool silent = false}) async {
    if (!silent) {
      busy = true;
      notifyListeners();
    }
    try {
      processes = await NativeBridge.listProcesses();
    } catch (error) {
      if (!silent) toast = '$error';
    }
    if (!silent) {
      busy = false;
      notifyListeners();
    }
  }

  /// 该程序是否属于音乐/视频类播放器
  bool isMediaApp(AppBinding binding) {
    final name = binding.processName.toLowerCase();
    if (name.isEmpty) return false;
    final stem =
        name.endsWith('.exe') ? name.substring(0, name.length - 4) : name;
    for (final media in mediaSessions) {
      final app = media.appId.toLowerCase();
      if (app == name || (stem.isNotEmpty && app.contains(stem))) return true;
    }
    return kMediaKeywords.any(name.contains);
  }

  /// 当前有媒体会话的程序名集合（供列表标注）
  bool get hasAnyMediaSession => mediaSessions.isNotEmpty;

  // ------------------------------------------------------------ 绑定管理

  Future<void> addSessions(List<AudioSessionInfo> picked) async {
    final existing =
        bindings.map((b) => b.processName.toLowerCase()).toSet();
    var added = 0;
    var blocked = false;
    for (final s in picked) {
      if (s.isSystemSounds || s.processName.isEmpty) continue;
      if (existing.contains(s.processName.toLowerCase())) continue;
      if (bindings.length >= kMaxPrograms) {
        blocked = true;
        break;
      }
      existing.add(s.processName.toLowerCase());
      final b = AppBinding(
        processName: s.processName,
        displayName: s.processName,
        // 新加的程序统一用 高 100% / 低 0%；列表里已有的程序保持原设置
        highPreset: 100,
        lowPreset: 0,
        volume: s.volume.clamp(0, 100).toDouble(),
        isHigh: true,
      )
        ..pid = s.pid
        ..exePath = s.exePath;
      // 音乐、视频类程序默认勾上「低音 0% 时自动暂停」，不用每次手动勾
      if (isMediaApp(b)) b.autoPauseOnZero = true;
      bindings.add(b);
      added++;
    }
    if (added == 0) {
      toast = blocked ? t('toast.max2') : t('toast.alreadyBound');
      notifyListeners();
      return;
    }
    toast = blocked
        ? t('toast.addedMax', {'n': added})
        : t('toast.added', {'n': added});
    await _ensureSingleAutoPause();
    await _afterChange();
  }

  Future<void> removeBinding(AppBinding binding) async {
    bindings.removeWhere((b) => identical(b, binding));
    // 同步把该程序移出所有按键对
    for (final p in pairs) {
      p.dropProcess(binding.processName);
    }
    pairs.removeWhere((p) => !p.hasTwo);
    // 同步清理引用了该程序的动作步骤
    for (final seq in sequences) {
      seq.steps.removeWhere((s) =>
          s.processName.toLowerCase() == binding.processName.toLowerCase());
    }
    sequences.removeWhere((s) => s.steps.isEmpty && s.key == null);
    await _ensureSingleAutoPause();
    await _afterChange();
  }

  Future<void> clearAllBindings() async {
    bindings.clear();
    sequences.clear();
    pairs.clear();
    await _afterChange();
  }

  // ------------------------------------------------------------ 预设与音量

  /// 拖动滑块松手：写入预设值，并让这个程序停在该预设状态上
  ///
  /// 调低音预设松手 → 程序切到低音预设；调高音预设松手 → 切到高音预设。
  Future<void> setPreset(AppBinding binding,
      {required bool high, required double value}) async {
    final v = value.clamp(0.0, 100.0).toDouble();
    if (high) {
      binding.highPreset = v;
      binding.isHigh = true;
    } else {
      binding.lowPreset = v;
      binding.isHigh = false;
    }
    await applyVolume(binding, v);
    toast = t(high ? 'toast.preset.high' : 'toast.preset.low',
        {'name': binding.displayName});
    _scheduleSave();
    notifyListeners();
  }

  /// 拖动滑块过程中的实时音量：只改实际音量与显示，不写预设、不落盘
  Future<void> previewVolume(AppBinding binding, double percent) async {
    final v = percent.clamp(0.0, 100.0).toDouble();
    binding.volume = v;
    notifyListeners();

    final pid = binding.pid;
    if (pid == null) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final last = _previewStamp[binding.processName] ?? 0;
    if (now - last < 33) return; // 约 30 次/秒，够跟手又不刷爆通道
    _previewStamp[binding.processName] = now;

    // 不等待原生返回：拖动过程中连续调用排队会让音量明显滞后
    unawaited(
      NativeBridge.setVolume(pid, v, processName: binding.processName),
    );
  }

  /// 直接把音量应用到目标进程，并按需联动媒体暂停/恢复
  Future<void> applyVolume(AppBinding binding, double percent) async {
    final v = percent.clamp(0.0, 100.0).toDouble();
    binding.volume = v;
    notifyListeners();
    if (binding.pid != null) {
      final ok = await NativeBridge.setVolume(
        binding.pid!,
        v,
        processName: binding.processName,
      );
      if (!ok) {
        toast = t('toast.volumeFail', {'name': binding.displayName});
        notifyListeners();
      }
    } else {
      toast = t('toast.notRunning', {'name': binding.displayName});
      notifyListeners();
    }
    await _syncMediaFor(binding);
    _scheduleSave();
  }

  /// 低预设为 0% 时自动暂停播放；回到高预设时恢复
  Future<void> _syncMediaFor(AppBinding binding) async {
    if (!binding.autoPauseOnZero) return;
    final lowIsZero = binding.lowPreset <= 0.5;
    if (binding.isHigh) {
      if (_autoPaused.contains(binding.processName)) {
        final ok = await NativeBridge.mediaControl(
            binding.processName, MediaCommand.play);
        if (ok) {
          _autoPaused.remove(binding.processName);
          toast = t('toast.resumed', {'name': binding.displayName});
          notifyListeners();
        }
      }
      return;
    }
    if (!lowIsZero) return;
    if (_autoPaused.contains(binding.processName)) return;
    final ok = await NativeBridge.mediaControl(
        binding.processName, MediaCommand.pause);
    if (ok) {
      _autoPaused.add(binding.processName);
      toast = t('toast.paused', {'name': binding.displayName});
      notifyListeners();
    }
  }

  /// 管理列表只剩一个程序时，默认让它「低音 0% 时自动暂停」
  ///
  /// 只剩一个程序说明按键已经缺一半，这时候最容易出现「低音 0% 但还在响」，
  /// 所以替它勾上；用户之后手动取消勾选不会再被强行改回来。
  Future<void> _ensureSingleAutoPause() async {
    if (bindings.length != 1) return;
    final only = bindings.first;
    if (only.autoPauseOnZero) return;
    only.autoPauseOnZero = true;
    await _syncMediaFor(only);
  }

  Future<void> setAutoPause(AppBinding binding, bool value) async {
    binding.autoPauseOnZero = value;
    _scheduleSave();
    if (!value) {
      if (_autoPaused.contains(binding.processName)) {
        await NativeBridge.mediaControl(
            binding.processName, MediaCommand.play);
        _autoPaused.remove(binding.processName);
      }
    } else {
      await _syncMediaFor(binding);
    }
    notifyListeners();
  }

  Future<void> setMode(int newMode) async {
    if (_config.mode == newMode) return;
    _config.mode = newMode;
    await _afterChange();
    if (newMode == 1) {
      toast = t('toast.mode1');
    } else {
      toast = t('toast.mode2', {'step': step.toStringAsFixed(0)});
    }
    notifyListeners();
  }

  Future<void> setStep(double value) async {
    _config.step = value.clamp(1.0, 50.0).toDouble();
    _scheduleSave();
    notifyListeners();
  }

  // ------------------------------------------------------------ 组合键

  /// 给还没有键组的程序补一组默认键（A：F9、【、】；B：F10、【、】）
  int applyDefaultCombos({bool silent = false}) {
    var applied = 0;
    for (var i = 0; i < bindings.length && i < kMaxPrograms; i++) {
      final binding = bindings[i];
      if (binding.hasFnGroup) continue;
      final fnVk = kDefaultFnVks[i];
      final volumeVks = kDefaultVolumeVks[i];
      final downVk = volumeVks[0];
      final upVk = volumeVks[1];
      // 任何一个键已被别的程序占用就跳过，避免两套键互相覆盖配色
      if (vkOwner(fnVk, except: binding) != null ||
          vkOwner(downVk, except: binding) != null ||
          vkOwner(upVk, except: binding) != null) {
        continue;
      }
      binding.fnKey = HotkeyCombo(fnVk);
      binding.downKey = HotkeyCombo(downVk);
      binding.upKey = HotkeyCombo(upVk);
      applied++;
    }
    if (applied > 0) {
      _scheduleSave();
      notifyListeners();
      if (!silent) toast = t('toast.defaultCombos', {'n': applied});
    }
    return applied;
  }

  /// 解除其它地方对同一个键的占用（模式 1 的按键对 / 模式 2 的整组键）
  void _releaseCombo(HotkeyCombo combo) {
    for (final b in bindings) {
      if (b.fnKey == null || b.fnKey!.vk != combo.vk) continue;
      b.fnKey = null;
      b.upKey = null;
      b.downKey = null;
    }
    for (final p in pairs) {
      if (p.key != null && p.key!.vk == combo.vk) p.key = null;
    }
    pairs.removeWhere((p) => p.key == null);
  }

  /// 某个键是否已被本工具其它地方占用（模式 2 的 fn / 减 / 加，模式 1 的按键对）
  String? vkOwner(int vk, {AppBinding? except}) {
    if (mode == 1) {
      for (final p in pairs) {
        if (p.isBound && p.key!.vk == vk) {
          return '${p.keyLabel} → ${p.summary}';
        }
      }
      return null;
    }
    for (final b in bindings) {
      if (identical(b, except)) continue;
      if (b.fnKey != null && b.fnKey!.vk == vk) {
        return t('label.fn', {'name': b.displayName});
      }
      if (b.downKey != null && b.downKey!.vk == vk) {
        return t('label.down', {'name': b.displayName});
      }
      if (b.upKey != null && b.upKey!.vk == vk) {
        return t('label.up', {'name': b.displayName});
      }
    }
    return null;
  }

  /// 模式 2 第一步：给程序指定功能键
  Future<void> bindFnKey(AppBinding binding, HotkeyCombo combo) async {
    if (!combo.isValid) return;
    binding.fnKey = HotkeyCombo(combo.vk);
    await _afterChange();
  }

  /// 模式 2：slot 1 = 升一档，2 = 降一档（模式 1 的键由按键对管理，见 assignPair）
  Future<void> bindKey(AppBinding binding, int slot, HotkeyCombo combo) async {
    if (!combo.isValid) return;
    final plain = HotkeyCombo(combo.vk);
    if (slot == 1) {
      binding.upKey = plain;
    } else {
      binding.downKey = plain;
    }
    await _afterChange();
  }

  /// 清掉某个程序的整组键（功能键 + 减音键 + 加音键）
  Future<void> clearProgramKeys(AppBinding binding) async {
    binding.fnKey = null;
    binding.upKey = null;
    binding.downKey = null;
    await _afterChange();
  }

  /// 只清掉功能键（保留已选的减音键 / 加音键，等用户重新点功能键）
  Future<void> clearFnKey(AppBinding binding) async {
    binding.fnKey = null;
    await _afterChange();
  }

  Future<void> clearKey(AppBinding binding, int slot) async {
    if (slot == 1) {
      binding.upKey = null;
    } else {
      binding.downKey = null;
    }
    await _afterChange();
  }

  /// 清除某个 VK 上（含所有修饰键组合）的全部绑定
  Future<void> clearVkEverywhere(int vk) async {
    for (final b in bindings) {
      if (b.upKey != null && b.upKey!.vk == vk) b.upKey = null;
      if (b.downKey != null && b.downKey!.vk == vk) b.downKey = null;
    }
    // 模式 1：该键上的按键对一并解除
    pairs.removeWhere((p) => p.key != null && p.key!.vk == vk);
    await _afterChange();
  }

  HotkeyCombo? keyOf(AppBinding b, int slot) =>
      slot == 1 ? b.upKey : b.downKey;

  /// 该 VK 上本工具绑定的描述（键盘图 tooltip）
  String? ownerOfKey(int vk) {
    final labels = <String>[];
    if (mode == 1) {
      for (final p in pairs) {
        if (p.isBound && p.key!.vk == vk) {
          labels.add('${p.keyLabel} → ${p.summary}');
        }
      }
    } else {
      for (final b in bindings) {
        if (b.fnKey != null && b.fnKey!.isValid && b.fnKey!.vk == vk) {
          labels.add(t('label.fn', {'name': b.displayName}));
        }
        if (b.downKey != null && b.downKey!.isValid && b.downKey!.vk == vk) {
          labels.add(t('label.down', {'name': b.displayName}));
        }
        if (b.upKey != null && b.upKey!.isValid && b.upKey!.vk == vk) {
          labels.add(t('label.up', {'name': b.displayName}));
        }
      }
    }
    return labels.isEmpty ? null : labels.join('；');
  }

  bool isKeyBound(int vk) => ownerOfKey(vk) != null;

  // ------------------------------------------------------------ 按键对（模式 1）

  /// 按虚拟键码查找按键对（键盘图点击用）
  KeyPair? pairForVk(int vk) {
    for (final p in pairs) {
      if (p.isBound && p.key!.vk == vk) return p;
    }
    return null;
  }

  /// 取回或新建某个组合键的按键对
  KeyPair ensurePair(HotkeyCombo combo) {
    for (final p in pairs) {
      if (p.key == combo) return p;
    }
    final pair = KeyPair(key: combo);
    pairs.add(pair);
    return pair;
  }

  /// 提交按键对：一个按键 + 两个程序；没选满两个程序则不保留
  Future<void> savePair(
    KeyPair pair, {
    HotkeyCombo? key,
    String? a,
    String? b,
  }) async {
    final usable = key != null && key.isValid;
    final nextA = (a == null || a.isEmpty) ? null : a;
    final nextB = (b == null || b.isEmpty) ? null : b;
    final ready = usable &&
        nextA != null &&
        nextB != null &&
        nextA.toLowerCase() != nextB.toLowerCase();

    if (usable) {
      _releaseCombo(key);
      pair.key = key;
    } else {
      pair.key = null;
    }
    pair.a = nextA;
    pair.b = nextB;

    if (!ready) {
      pairs.removeWhere((p) => identical(p, pair));
    } else {
      pairs.removeWhere((p) => !identical(p, pair) && p.key == pair.key);
    }
    await _afterChange();
  }

  Future<void> deletePair(KeyPair pair) async {
    pairs.removeWhere((p) => identical(p, pair));
    await _afterChange();
  }

  /// 模式 1：把一个键直接绑给两个程序（在键盘布局上点键即完成，不弹窗）
  Future<void> assignPair(HotkeyCombo key, String a, String b) async {
    if (!key.isValid) return;
    final lowerA = a.toLowerCase();
    final lowerB = b.toLowerCase();
    if (lowerA == lowerB) return;
    // 同一个键只保留一条绑定
    pairs.removeWhere((p) => p.key != null && p.key!.vk == key.vk);
    // 同一个程序不会同时出现在别的键上（避免一个程序被两把键抢着调）
    for (final p in pairs) {
      if (p.contains(a) || p.contains(b)) {
        p.dropProcess(p.contains(a) ? a : b);
      }
    }
    pairs.removeWhere((p) => !p.hasTwo);
    pairs.add(KeyPair(key: key, a: a, b: b));
    await _afterChange();
  }

  /// 模式 2：这个程序下一个应该绑定升一档还是降一档（都没绑时先升后降）
  int nextSlotFor(AppBinding binding) {
    final hasUp = binding.upKey != null && binding.upKey!.isValid;
    final hasDown = binding.downKey != null && binding.downKey!.isValid;
    if (!hasUp) return 1;
    if (!hasDown) return 2;
    return 1;
  }

  /// 一次按下：把窗口切到目标程序，并让两个程序的高低预设互换，循环往复
  ///
  /// 第一次按：切到 B 并把 B 设为高音预设、A 设为低音预设；
  /// 再按一次：切回 A 并互换，如此往复。
  Future<void> applyPair(KeyPair pair) async {
    if (!pair.hasTwo) {
      // 程序被关掉后按键还留着，按下去只提示「缺少绑定程序」，不执行切换
      if (pair.key != null && pair.key!.isValid) {
        toast = t('toast.pairMissingApp');
        notifyListeners();
        // 主窗口平时是最小化的，窗口里的提示条根本看不到，
        // 所以再弹一次屏幕浮窗，保证按下按键有反馈
        unawaited(
          NativeBridge.showSwitchOverlay(
            primary: t('overlay.pairMissingApp'),
            secondary: t('overlay.pairMissingHint', {'key': pair.keyLabel}),
          ),
        );
      }
      return;
    }
    final first = findBinding(pair.a!);
    final second = findBinding(pair.b!);
    if (first == null || second == null) return;

    pair.aHigh = !pair.aHigh;
    final target = pair.aHigh ? first : second;
    final other = pair.aHigh ? second : first;

    target.isHigh = true;
    other.isHigh = false;

    // 记录自动暂停状态的变化，用于浮窗里的「已暂停/已恢复播放」提示
    final pausedBefore = Set<String>.from(_autoPaused);

    await Future.wait([
      applyVolume(target, target.highPreset),
      applyVolume(other, other.lowPreset),
    ]);

    final pausedNow = _autoPaused.difference(pausedBefore);
    final resumedNow = pausedBefore.difference(_autoPaused);

    // 真正把目标程序的主窗口激活并置前（不只是改数值）
    final activated = await NativeBridge.activateWindow(
      target.processName,
      pid: target.pid,
    );

    // 另一个程序的窗口真正最小化，这样「已最小化」的提示才准确
    final minimized = await NativeBridge.minimizeProcessWindow(
      other.processName,
      pid: other.pid,
    );

    bool containsName(Set<String> names, String processName) {
      final target = processName.toLowerCase();
      return names.any((n) => n.toLowerCase() == target);
    }

    String mediaNote = '';
    if (containsName(pausedNow, other.processName)) {
      mediaNote = t('overlay.pausedNote', {'name': other.displayName});
    } else if (containsName(resumedNow, other.processName)) {
      mediaNote = t('overlay.resumedNote', {'name': other.displayName});
    } else if (containsName(resumedNow, target.processName)) {
      mediaNote = t('overlay.resumedNote', {'name': target.displayName});
    }

    toast = t('toast.pairSwitched', {
          'key': pair.keyLabel,
          'name': target.displayName,
          'a': target.displayName,
          'v1': target.highPreset.toStringAsFixed(0),
          'b': other.displayName,
          'v2': other.lowPreset.toStringAsFixed(0),
        }) +
        (activated ? '' : t('toast.activateFail'));
    _scheduleSave();
    notifyListeners();

    // 屏幕中下方的置顶浮窗：完整展示这次切换的状态
    unawaited(
      NativeBridge.showSwitchOverlay(
        primary: t('overlay.primary', {
          'name': target.displayName,
          'v': target.highPreset.toStringAsFixed(0),
        }),
        secondary: minimized
            ? t('overlay.minimized', {
                'name': other.displayName,
                'v': other.lowPreset.toStringAsFixed(0),
              })
            : t('overlay.volumeOnly', {
                'name': other.displayName,
                'v': other.lowPreset.toStringAsFixed(0),
              }),
        note: mediaNote,
      ),
    );
  }

  // ------------------------------------------------------------ 动作序列

  ActionSequence addSequence() {
    final seq = ActionSequence(key: null, steps: <ActionStep>[]);
    sequences.add(seq);
    _scheduleSave();
    notifyListeners();
    return seq;
  }

  Future<void> removeSequence(ActionSequence sequence) async {
    sequences.removeWhere((s) => identical(s, sequence));
    await _afterChange();
  }

  Future<void> bindSequenceKey(ActionSequence sequence, HotkeyCombo combo) async {
    if (!combo.isValid) return;
    _releaseCombo(combo);
    sequence.key = combo;
    await _afterChange();
  }

  Future<void> clearSequenceKey(ActionSequence sequence) async {
    sequence.key = null;
    await _afterChange();
  }

  /// 序列内容被对话框直接修改后统一提交
  Future<void> commitSequences() async {
    sequences.removeWhere((s) => s.steps.isEmpty && s.key == null);
    await _afterChange();
  }

  AppBinding? findBinding(String processName) {
    final target = processName.toLowerCase();
    for (final b in bindings) {
      if (b.processName.toLowerCase() == target) return b;
    }
    return null;
  }

  /// 执行一条动作序列
  Future<void> runSequence(ActionSequence sequence) async {
    if (_runningSequence || sequence.steps.isEmpty) return;
    _runningSequence = true;
    try {
      for (final step in sequence.steps) {
        final binding = findBinding(step.processName);
        if (step.kind == ActionKind.activate) {
          final ok = await NativeBridge.activateWindow(
            step.processName,
            pid: binding?.pid,
          );
          if (!ok) {
            toast = t('toast.switchFail', {'name': step.processName});
            notifyListeners();
          } else {
            toast = t('toast.switched', {'name': step.processName});
            notifyListeners();
          }
          // 等前台窗口切换完成，再继续后面的动作
          await Future<void>.delayed(const Duration(milliseconds: 260));
          continue;
        }
        if (binding == null) continue;
        await _applyStep(binding, step);
        await Future<void>.delayed(const Duration(milliseconds: 110));
      }
    } finally {
      _runningSequence = false;
      notifyListeners();
    }
  }

  Future<void> _applyStep(AppBinding binding, ActionStep step) async {
    switch (step.kind) {
      case ActionKind.setHigh:
        binding.isHigh = true;
        await applyVolume(binding, binding.highPreset);
        toast = t('toast.presetHighVal', {
          'name': binding.displayName,
          'v': binding.highPreset.toStringAsFixed(0),
        });
      case ActionKind.setLow:
        binding.isHigh = false;
        await applyVolume(binding, binding.lowPreset);
        toast = t('toast.presetLowVal', {
          'name': binding.displayName,
          'v': binding.lowPreset.toStringAsFixed(0),
        });
      case ActionKind.setPercent:
        await applyVolume(binding, step.percent);
        toast = '${binding.displayName} → ${step.percent.toStringAsFixed(0)}%';
      case ActionKind.togglePreset:
        final toHigh = !binding.isHigh;
        binding.isHigh = toHigh;
        await applyVolume(
            binding, toHigh ? binding.highPreset : binding.lowPreset);
        toast = t('toast.presetToggle', {
          'name': binding.displayName,
          'preset': t(toHigh ? 'preset.high' : 'preset.low'),
        });
      case ActionKind.activate:
        break;
    }
    notifyListeners();
  }

  // ------------------------------------------------------------ 热键注册

  Future<void> applyHotkeys({bool silent = false}) async {
    final map = <int, HotkeyCombo>{};
    final idMap = <int, _HotkeyTarget>{};
    var fnComboCount = 0;

    if (mode == 1) {
      var seq = 0;
      for (final p in pairs) {
        seq++;
        // 只要按键本身还有效就注册：程序被关掉之后按下去也要能提示「缺少绑定程序」
        if (p.key == null || !p.key!.isValid) continue;
        final id = hotkeyIdBase + seq * 10 + 1;
        map[id] = p.key!;
        idMap[id] = _HotkeyTarget.pair(p);
      }
      // 模式 1 只用 RegisterHotKey，清空模式 2 的功能键分组
      await NativeBridge.applyFnCombos(const []);
    } else {
      // 模式 2 的「功能键 + 第二键」由原生键盘钩子识别
      final combos = <FnCombo>[];
      var seq = 0;
      for (final b in bindings) {
        seq++;
        final fn = b.fnKey;
        if (fn == null || !fn.isValid) continue;
        final down = b.downKey;
        if (down != null && down.isValid) {
          final id = hotkeyIdBase + seq * 10 + 2;
          combos.add(FnCombo(fn.vk, down.vk, id));
          idMap[id] = _HotkeyTarget.binding(b, 2);
        }
        final up = b.upKey;
        if (up != null && up.isValid) {
          final id = hotkeyIdBase + seq * 10 + 1;
          combos.add(FnCombo(fn.vk, up.vk, id));
          idMap[id] = _HotkeyTarget.binding(b, 1);
        }
      }
      final accepted = await NativeBridge.applyFnCombos(combos);
      fnComboCount = combos.isEmpty ? 0 : (accepted > 0 ? combos.length : 0);
    }

    _idMap = idMap;
    boundCombosByVk = <int, List<String>>{};

    final results = await NativeBridge.applyHotkeys(map);
    final failures = <int, String>{};
    var okCount = 0;
    for (final r in results) {
      if (r.ok) {
        okCount++;
      } else {
        failures[r.combo.vk] = t('err.hotkeyTaken');
      }
    }
    failedKeys = failures;
    registeredCount = okCount + fnComboCount;
    if (!silent && failures.isNotEmpty) {
      toast = t('toast.hotkeyFail', {'n': failures.length});
    }
    notifyListeners();
  }

  Future<void> probeOccupiedKeys({bool silent = false}) async {
    // 先释放本工具占用的键，避免自测误判
    await NativeBridge.clearHotkeys();

    final plain = allBindableVks().map((vk) => HotkeyCombo(vk)).toList();
    final plainOccupied = await NativeBridge.probeKeys(plain);

    occupiedKeys = plainOccupied.map((c) => c.vk).toSet();
    // 模式 2 的键都是普通键（功能键 + 第二键），不再有修饰键组合
    occupiedCombos = <String>{};
    takenCombosByVk = <int, List<String>>{};

    if (!silent) {
      toast = t('toast.probeDone', {
        'n': occupiedKeys.length,
        'm': occupiedCombos.length,
      });
      notifyListeners();
    }
    // 重新注册本工具的热键
    await applyHotkeys(silent: true);
  }

  void _onHotkeyEvent(HotkeyEvent e) {
    final target = _idMap[e.id];
    if (target == null) return;

    final pair = target.pair;
    if (pair != null) {
      applyPair(pair);
      return;
    }

    final b = target.binding;
    if (b == null) return;
    final delta = target.slot == 1 ? step : -step;
    final next = (b.volume + delta).clamp(0.0, 100.0).toDouble();
    applyVolume(b, next);
    toast = '${b.displayName} → ${next.toStringAsFixed(0)}%';
    notifyListeners();
  }

  // ------------------------------------------------------------ 内部

  Future<void> _afterChange() async {
    _scheduleSave();
    notifyListeners();
    await applyHotkeys(silent: true);
    notifyListeners();
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), () {
      ConfigStore.save(_config);
    });
  }

  /// 立即把当前配置落盘（「保存设置」按钮用），返回是否成功
  Future<bool> saveNow() async {
    _saveTimer?.cancel();
    final ok = await ConfigStore.save(_config);
    toast = t(ok ? 'save.ok' : 'save.fail');
    notifyListeners();
    return ok;
  }

  /// 在状态栏显示一条提示
  void showToast(String message) {
    toast = message;
    notifyListeners();
  }

  void clearToast() {
    if (toast == null) return;
    toast = null;
    notifyListeners();
  }
}
