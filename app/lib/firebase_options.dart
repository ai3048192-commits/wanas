// إعدادات Firebase للتطبيق (مشروع wanas-aebce).
// القيم دي مش سرية — ده الإعداد العام بتاع تطبيق الموبايل (نفس اللي جوه google-services.json).
// المفتاح السري بتاع السيرفر في backend/firebase-service-account.json ومش بيترفع على git.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        // iOS لسه متضافش على Firebase — التطبيق هيشتغل من غير إشعارات هناك
        throw UnsupportedError('Firebase not configured for $defaultTargetPlatform');
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDwFYfOyVIwT3DDNVk6Tz_XI--3C7TuAW0',
    appId: '1:298864199119:android:d60c2769ae45e536513eba',
    messagingSenderId: '298864199119',
    projectId: 'wanas-aebce',
    storageBucket: 'wanas-aebce.firebasestorage.app',
  );
}
