import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../services/native_bridge.dart';
import '../theme/app_theme.dart';

/// 进程图标缓存：从 exe 提取图标并解码为 ui.Image
class ProcessIconCache {
  static final Map<String, ui.Image> _cache = <String, ui.Image>{};
  static final Map<String, Future<ui.Image?>> _pending =
      <String, Future<ui.Image?>>{};
  static final Set<String> _failed = <String>{};

  static ui.Image? cached(String exePath) {
    if (exePath.isEmpty) return null;
    return _cache[exePath.toLowerCase()];
  }

  static bool failed(String exePath) =>
      exePath.isNotEmpty && _failed.contains(exePath.toLowerCase());

  static Future<ui.Image?> load(String exePath, {int size = 32}) {
    if (exePath.isEmpty) return Future<ui.Image?>.value();
    final key = exePath.toLowerCase();
    final hit = _cache[key];
    if (hit != null) return Future<ui.Image?>.value(hit);
    final pending = _pending[key];
    if (pending != null) return pending;

    final future = _load(key, exePath, size);
    _pending[key] = future;
    return future.whenComplete(() => _pending.remove(key));
  }

  static Future<ui.Image?> _load(String key, String exePath, int size) async {
    try {
      final icon = await NativeBridge.processIcon(exePath, size: size);
      if (icon == null || icon.width <= 0 || icon.height <= 0) {
        _failed.add(key);
        return null;
      }
      final pixels = _premultiply(icon);
      final completer = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        pixels,
        icon.width,
        icon.height,
        ui.PixelFormat.bgra8888,
        completer.complete,
      );
      final image = await completer.future;
      _cache[key] = image;
      return image;
    } catch (_) {
      _failed.add(key);
      return null;
    }
  }

  /// Flutter 的 bgra8888 期望预乘 alpha，这里做一次换算
  static Uint8List _premultiply(ProcessIcon icon) {
    final source = icon.bytes;
    final result = Uint8List.fromList(source);
    for (var i = 0; i + 3 < result.length; i += 4) {
      final a = source[i + 3];
      if (a == 255) continue;
      if (a == 0) {
        result[i] = 0;
        result[i + 1] = 0;
        result[i + 2] = 0;
        continue;
      }
      result[i] = (source[i] * a) ~/ 255;
      result[i + 1] = (source[i + 1] * a) ~/ 255;
      result[i + 2] = (source[i + 2] * a) ~/ 255;
    }
    return result;
  }
}

/// 显示某个程序的图标，取不到时用占位图标
class ProcessIconView extends StatelessWidget {
  final String exePath;
  final double size;

  const ProcessIconView({
    super.key,
    required this.exePath,
    this.size = 20,
  });

  @override
  Widget build(BuildContext context) {
    final ready = ProcessIconCache.cached(exePath);
    if (ready != null) {
      return _frame(ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: RawImage(
          image: ready,
          width: size,
          height: size,
          filterQuality: FilterQuality.medium,
        ),
      ));
    }

    if (exePath.isEmpty || ProcessIconCache.failed(exePath)) {
      return _placeholder();
    }

    return FutureBuilder<ui.Image?>(
      future: ProcessIconCache.load(exePath),
      builder: (context, snapshot) {
        final image = snapshot.data;
        if (image == null) {
          if (snapshot.connectionState == ConnectionState.done) {
            return _placeholder();
          }
          return _frame(_skeleton());
        }
        return _frame(ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: RawImage(
            image: image,
            width: size,
            height: size,
            filterQuality: FilterQuality.medium,
          ),
        ));
      },
    );
  }

  Widget _frame(Widget child) => SizedBox(width: size, height: size, child: child);

  Widget _skeleton() => DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(4),
        ),
      );

  Widget _placeholder() => _frame(
        Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: AppColors.border),
          ),
          child: Icon(
            Icons.apps_rounded,
            size: size * 0.62,
            color: AppColors.textFaint,
          ),
        ),
      );
}
