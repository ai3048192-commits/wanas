import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'push.dart';

class Session extends ChangeNotifier {
  Session._();
  static final Session instance = Session._();

  static const _tokenKey = 'wanas_token';

  Map<String, dynamic>? me;

  bool get loggedIn => Api.instance.token != null;
  int get userId => asInt(me?['id']);
  String get ageGroup => (me?['age_group'] ?? 'adults') as String;
  bool get isAdult => ageGroup == 'adults';
  bool get isKid => ageGroup == 'kids';
  String get nickname => (me?['nickname'] ?? '') as String;
  String get avatar => (me?['avatar'] ?? '🌙') as String;
  String get role => (me?['role'] ?? 'user') as String;
  bool get isDoctor => role == 'doctor';
  bool get isStaff => role == 'moderator' || role == 'admin';

  /// الأطفال لازم ولي الأمر يوافق قبل ما يكلموا حد
  bool get needsParentConsent => isKid && me != null && !asBool(me?['parent_consent'] ?? true);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    Api.instance.token = prefs.getString(_tokenKey);
    Api.instance.onUnauthorized = () => logout();
    if (Api.instance.token != null) {
      try {
        await refreshMe();
      } on ApiException catch (e) {
        if (e.status == 401 || e.status == 403) await logout();
      }
    }
  }

  Future<void> signIn(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
    Api.instance.token = token;
    await refreshMe();
  }

  Future<void> refreshMe() async {
    final wasNull = me == null;
    me = Map<String, dynamic>.from(await Api.instance.get('/me') as Map);
    notifyListeners();
    if (wasNull) PushService.instance.register(); // أول ما يدخل: نسجل الموبايل للإشعارات
  }

  bool _loggingOut = false;

  Future<void> logout() async {
    if (_loggingOut) return;
    _loggingOut = true;
    try {
      try {
        if (Api.instance.token != null) await PushService.instance.unregister();
      } catch (_) {}
      try {
        if (Api.instance.token != null) await Api.instance.post('/auth/logout');
      } catch (_) {}
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_tokenKey);
      Api.instance.token = null;
      me = null;
      notifyListeners();
    } finally {
      _loggingOut = false;
    }
  }
}
