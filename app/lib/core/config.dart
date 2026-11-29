class AppConfig {
  /// عنوان الـ PHP API.
  /// - Android Emulator: http://10.0.2.2:8000
  /// - موبايل حقيقي على نفس الشبكة: http://IP-الكمبيوتر:8000
  /// - بعد الرفع: https://api.your-domain.com
  /// ممكن تغيره وقت التشغيل: flutter run --dart-define=API_BASE=https://...
  static const apiBase = String.fromEnvironment('API_BASE', defaultValue: 'http://10.0.2.2:8000');

  /// 12) في نسخة الـ release ممنوع أي اتصال من غير HTTPS.
  /// (http مسموح بس وقت التطوير على الإيموليتر/الشبكة المحلية)
  static bool isAllowedUri(Uri uri, {required bool release}) => !release || uri.scheme == 'https';

  /// كل قد إيه الشات يجيب رسايل جديدة
  static const pollInterval = Duration(seconds: 3);
}
