import 'package:flutter/material.dart';

/// VoxKey 视觉规范：浅灰底 + 蓝色主色 + 细边框卡片
class AppColors {
  static const Color brand = Color(0xFF2F6FEB);
  static const Color brandDark = Color(0xFF1C4FB2);
  static const Color brandSoft = Color(0xFFE8F0FE);

  static const Color bg = Color(0xFFF4F5F7);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceAlt = Color(0xFFFAFBFC);

  static const Color border = Color(0xFFE2E5EA);
  static const Color borderStrong = Color(0xFFCFD4DB);

  static const Color text = Color(0xFF1F2329);
  static const Color textSub = Color(0xFF626A76);
  static const Color textFaint = Color(0xFF929AA6);

  static const Color ok = Color(0xFF16A34A);
  static const Color warn = Color(0xFFD97706);
  static const Color danger = Color(0xFFDC2626);

  /// 键盘图三态
  static const Color keyFree = Color(0xFFFFFFFF);
  static const Color keyBound = Color(0xFF2F6FEB);
  static const Color keyTaken = Color(0xFFC9CDD4);
  static const Color keyTextFree = Color(0xFF3A4049);
  static const Color keyTextOnDark = Color(0xFFFFFFFF);
  static const Color keyTextTaken = Color(0xFF7A828E);

  /// 卡片白（surface 别名）
  static const Color card = Color(0xFFFFFFFF);

  /// 运行状态点
  static const Color onlineDot = Color(0xFF16A34A);
  static const Color offlineDot = Color(0xFFC9CDD4);

  /// 高音 / 低音预设强调色
  static const Color highAccent = Color(0xFF2F6FEB);
  static const Color lowAccent = Color(0xFF7C5CE0);
}

class AppTheme {
  static ThemeData build() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.brand,
        brightness: Brightness.light,
        surface: AppColors.surface,
      ),
      scaffoldBackgroundColor: AppColors.bg,
      fontFamily: 'Microsoft YaHei UI',
      visualDensity: VisualDensity.standard,
    );

    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: AppColors.text,
        displayColor: AppColors.text,
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        thickness: 1,
        space: 1,
      ),
      cardTheme: const CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(10)),
          side: BorderSide(color: AppColors.border),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: AppColors.text.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(6),
        ),
        textStyle: const TextStyle(color: Colors.white, fontSize: 12),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.brand,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.text,
          side: const BorderSide(color: AppColors.borderStrong),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.brand,
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: AppColors.brand,
        inactiveTrackColor: const Color(0xFFE3E7EE),
        thumbColor: Colors.white,
        overlayColor: AppColors.brand.withValues(alpha: 0.10),
        trackHeight: 4,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
        trackShape: const RoundedRectSliderTrackShape(),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.text.withValues(alpha: 0.94),
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(
          AppColors.borderStrong.withValues(alpha: 0.9),
        ),
        thickness: const WidgetStatePropertyAll(8),
        radius: const Radius.circular(4),
      ),
    );
  }
}
