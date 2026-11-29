import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../firebase_options.dart';
import 'api.dart';
import 'logger.dart';

/// صوت الإشعار لما التطبيق مفتوح (لما التطبيق مقفول الموبايل نفسه هو اللي بيشغل الصوت).
/// المستخدم يقدر يقفله من الإعدادات: NotificationSound.setEnabled(false)
class NotificationSound {
  NotificationSound._();
  static const _prefKey = 'notification_sound';
  static AudioPlayer? _player;
  static DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  static Future<bool> enabled() async => (await SharedPreferences.getInstance()).getBool(_prefKey) ?? true;

  static Future<void> setEnabled(bool on) async => (await SharedPreferences.getInstance()).setBool(_prefKey, on);

  static Future<void> play() async {
    // لو وصل كذا إشعار ورا بعض، رنة واحدة كفاية
    if (DateTime.now().difference(_last) < const Duration(seconds: 2)) return;
    _last = DateTime.now();
    try {
      if (!await enabled()) return;
      final p = _player ??= AudioPlayer();
      await p.setAsset('assets/sounds/notify.wav');
      await p.setVolume(0.8);
      await p.seek(Duration.zero);
      await p.play();
    } catch (e) {
      AppLogger.error('Notification sound failed', e);
    }
  }
}

/// إشعارات Firebase: "حد رد عليك"، "لقينالك حد"، تذكير الجلسات...
///
/// محتاج ملفات Firebase بتاعة المشروع (مرة واحدة):
///   dart pub global activate flutterfire_cli && flutterfire configure
/// لو الملفات مش موجودة التطبيق بيشتغل عادي من غير إشعارات.
class PushService {
  PushService._();
  static final PushService instance = PushService._();

  bool _ready = false;
  String? _token;
  StreamSubscription<String>? _refreshSub;

  /// بيتنادى لما المستخدم يدوس على إشعار (conversation_id مثلاً)
  void Function(Map<String, dynamic> data)? onOpen;

  /// بيتنادى لما إشعار يوصل والتطبيق مفتوح (عشان نظهره جوه التطبيق)
  void Function(String title, String body, Map<String, dynamic> data)? onForeground;

  Future<void> init() async {
    if (_ready) return;
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    } catch (e) {
      AppLogger.error('Firebase not configured — push disabled', e);
      return;
    }
    _ready = true;

    FirebaseMessaging.onMessage.listen((m) {
      final n = m.notification;
      if (n != null) {
        NotificationSound.play();
        onForeground?.call(n.title ?? 'ونس', n.body ?? '', m.data);
      }
    });
    FirebaseMessaging.onMessageOpenedApp.listen((m) => onOpen?.call(m.data));
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) {
      // نستنى أول frame عشان الـ Navigator يكون جاهز
      WidgetsBinding.instance.addPostFrameCallback((_) => onOpen?.call(initial.data));
    }
  }

  /// بعد تسجيل الدخول: نطلب الإذن ونبعت التوكن للسيرفر
  Future<void> register() async {
    if (!_ready) return;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
      _token = await FirebaseMessaging.instance.getToken();
      if (_token != null) await _send(_token!);
      await _refreshSub?.cancel();
      _refreshSub = FirebaseMessaging.instance.onTokenRefresh.listen((t) {
        _token = t;
        _send(t);
      });
    } catch (e) {
      AppLogger.error('Push register failed', e);
    }
  }

  Future<void> _send(String token) =>
      Api.instance.post('/devices', {'token': token, 'platform': Platform.isIOS ? 'ios' : 'android'}).catchError((_) {});

  /// قبل تسجيل الخروج: عشان الموبايل ده ميوصلوش إشعارات الحساب
  Future<void> unregister() async {
    if (!_ready) return;
    await _refreshSub?.cancel();
    _refreshSub = null;
    final t = _token ?? await FirebaseMessaging.instance.getToken().catchError((_) => null);
    if (t == null) return;
    try {
      await Api.instance.deleteWithBody('/devices', {'token': t});
    } catch (_) {}
    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
    _token = null;
  }
}
