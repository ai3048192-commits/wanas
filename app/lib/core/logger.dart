import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

/// 24) كل الأخطاء بتتسجل هنا — اليوزر عمره ما يشوف تفاصيل تقنية.
/// لو حبيت تبعتها لخدمة زي Sentry/Crashlytics، ضيفها في [error].
class AppLogger {
  AppLogger._();

  static void error(String message, [Object? error, StackTrace? stack]) {
    developer.log(message, name: 'WANAS', error: error, stackTrace: stack, level: 1000);
    if (kDebugMode) debugPrint('[WANAS] $message ${error ?? ''}');
  }

  /// رسالة آمنة نعرضها لليوزر من أي exception
  static String userMessage(Object e, {String fallback = 'حصلت مشكلة، جرب تاني'}) {
    // الأنواع المعروفة اللي رسايلها مكتوبة لليوزر
    if (e is String) return e;
    final type = e.runtimeType.toString();
    if (type == 'ApiException') return e.toString();
    error('Unexpected error shown as generic message', e);
    return fallback;
  }
}
