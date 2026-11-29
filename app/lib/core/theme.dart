import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ألوان ونس.
/// الألوان الثابتة (primary/peach/green/ink) زي ما هي في الوضعين.
/// background/card/text/muted/lavender بتتغير مع الوضع الليلي — عشان كده مش const،
/// ومينفعش تتحط جوه `const TextStyle(...)` مثلاً.
class AppColors {
  static bool dark = false;

  static const primary = Color(0xFF6556A8); // Primary Purple
  static const peach = Color(0xFFF3A995); // Warm Peach
  static const green = Color(0xFFA9C7B5); // Soft Green
  static const white = Colors.white;

  /// نص غامق ثابت — للكتابة فوق الخلفيات الفاتحة (peach/green) حتى في الوضع الليلي
  static const ink = Color(0xFF343044);

  static Color get background => dark ? const Color(0xFF17141F) : const Color(0xFFFFF8F1);
  static Color get card => dark ? const Color(0xFF241F31) : Colors.white;
  static Color get text => dark ? const Color(0xFFEDEAF5) : const Color(0xFF343044);
  static Color get muted => dark ? const Color(0xFFA39DB5) : const Color(0xFF8A8599);
  static Color get lavender => dark ? const Color(0xFF362F4D) : const Color(0xFFE8DFF5);
}

class AppTheme {
  static ThemeData get light => _build(false);
  static ThemeData get dark => _build(true);

  static ThemeData _build(bool dark) {
    final bg = dark ? const Color(0xFF17141F) : const Color(0xFFFFF8F1);
    final card = dark ? const Color(0xFF241F31) : Colors.white;
    final text = dark ? const Color(0xFFEDEAF5) : const Color(0xFF343044);
    final muted = dark ? const Color(0xFFA39DB5) : const Color(0xFF8A8599);
    final lavender = dark ? const Color(0xFF362F4D) : const Color(0xFFE8DFF5);
    final brightness = dark ? Brightness.dark : Brightness.light;

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        brightness: brightness,
        primary: dark ? const Color(0xFF9C8FE0) : AppColors.primary,
        secondary: AppColors.peach,
        surface: bg,
        onSurface: text,
      ),
      scaffoldBackgroundColor: bg,
      dividerColor: lavender,
    );

    final textTheme = GoogleFonts.tajawalTextTheme(base.textTheme).apply(bodyColor: text, displayColor: text);

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        systemOverlayStyle: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        titleTextStyle: GoogleFonts.tajawal(fontSize: 20, fontWeight: FontWeight.w800, color: text),
      ),
      cardColor: card,
      dialogTheme: DialogThemeData(backgroundColor: card),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: bg, modalBackgroundColor: bg),
      chipTheme: ChipThemeData(backgroundColor: card, labelStyle: TextStyle(color: text)),
      listTileTheme: ListTileThemeData(textColor: text, iconColor: AppColors.primary),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: card,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        hintStyle: GoogleFonts.tajawal(color: muted),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: lavender, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: lavender,
          minimumSize: const Size.fromHeight(56),
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          textStyle: GoogleFonts.tajawal(fontSize: 17, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: dark ? const Color(0xFFB9AEF0) : AppColors.primary,
          minimumSize: const Size.fromHeight(56),
          side: BorderSide(color: dark ? const Color(0xFF9C8FE0) : AppColors.primary, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          textStyle: GoogleFonts.tajawal(fontSize: 17, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: dark ? const Color(0xFFB9AEF0) : AppColors.primary),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? const Color(0xFF3A3450) : const Color(0xFF343044),
        contentTextStyle: GoogleFonts.tajawal(color: Colors.white, fontSize: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

/// اختيار الوضع: فاتح / ليلي / زي الموبايل / أوتوماتيك بالليل (من 9 بالليل لـ 6 الصبح)
enum AppThemeChoice { system, light, dark, night }

class ThemeController extends ChangeNotifier {
  ThemeController._();
  static final ThemeController instance = ThemeController._();

  static const _key = 'wanas_theme';
  static const _reminderKey = 'wanas_night_reminder';

  AppThemeChoice choice = AppThemeChoice.system;

  /// التذكير اللطيف لما المستخدم يكون صاحي متأخر
  bool nightReminder = true;
  Timer? _timer;

  static const labels = {
    AppThemeChoice.system: 'زي الموبايل',
    AppThemeChoice.light: 'فاتح ☀️',
    AppThemeChoice.dark: 'ليلي 🌙',
    AppThemeChoice.night: 'ليلي بالليل بس',
  };

  static bool isLateNight([DateTime? now]) {
    final h = (now ?? DateTime.now()).hour;
    return h >= 21 || h < 6;
  }

  ThemeMode get mode => switch (choice) {
        AppThemeChoice.system => ThemeMode.system,
        AppThemeChoice.light => ThemeMode.light,
        AppThemeChoice.dark => ThemeMode.dark,
        AppThemeChoice.night => isLateNight() ? ThemeMode.dark : ThemeMode.light,
      };

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    choice = AppThemeChoice.values.firstWhere((c) => c.name == p.getString(_key), orElse: () => AppThemeChoice.system);
    nightReminder = p.getBool(_reminderKey) ?? true;
    // في الوضع الأوتوماتيك بنراجع الساعة كل دقيقة
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (choice == AppThemeChoice.night) notifyListeners();
    });
    notifyListeners();
  }

  Future<void> setChoice(AppThemeChoice c) async {
    choice = c;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, c.name);
  }

  Future<void> setNightReminder(bool v) async {
    nightReminder = v;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setBool(_reminderKey, v);
  }

  /// بيتنادى من MaterialApp.builder. لو الوضع اتغير، بنعيد بناء كل الشاشات
  /// عشان أي حاجة بتستخدم AppColors تاخد اللون الجديد.
  static void syncBrightness(Brightness b) {
    final isDark = b == Brightness.dark;
    if (AppColors.dark == isDark) return;
    AppColors.dark = isDark;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      void rebuild(Element e) {
        e.markNeedsBuild();
        e.visitChildren(rebuild);
      }

      WidgetsBinding.instance.rootElement?.visitChildren(rebuild);
    });
  }

  @visibleForTesting
  void disposeTimer() => _timer?.cancel();
}
