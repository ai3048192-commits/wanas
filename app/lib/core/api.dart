import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'config.dart';
import 'logger.dart';

class ApiException implements Exception {
  final String message;
  final int status;

  /// كود ثابت من السيرفر (زي "captcha" أو "weak_password")
  final String? code;
  ApiException(this.message, this.status, [this.code]);

  @override
  String toString() => message;
}

class Api {
  Api._();
  static final Api instance = Api._();

  final http.Client _client = http.Client();
  String? token;

  /// بيتنادى لما السيرفر يرجع 401 (الجلسة انتهت)
  void Function()? onUnauthorized;

  Future<dynamic> get(String path, [Map<String, dynamic>? query]) => _send('GET', path, query: query);
  Future<dynamic> post(String path, [Object? body]) => _send('POST', path, body: body ?? {});
  Future<dynamic> put(String path, [Object? body]) => _send('PUT', path, body: body ?? {});
  Future<dynamic> delete(String path) => _send('DELETE', path);
  Future<dynamic> deleteWithBody(String path, Object body) => _send('DELETE', path, body: body);

  /// تحميل ملف (زي الرسايل الصوتية) بالتوكن
  Future<Uint8List> getBytes(String path) async {
    final uri = Uri.parse('${AppConfig.apiBase}$path');
    if (!AppConfig.isAllowedUri(uri, release: kReleaseMode)) throw ApiException('الاتصال مش آمن، حدّث التطبيق', 0);
    http.Response res;
    try {
      res = await _client.get(uri, headers: {if (token != null) 'Authorization': 'Bearer $token'}).timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw ApiException('السيرفر مش بيرد، جرب تاني', 0);
    } catch (_) {
      throw ApiException('مفيش اتصال بالإنترنت', 0);
    }
    if (res.statusCode >= 400) {
      if (res.statusCode == 401 && token != null) onUnauthorized?.call();
      throw ApiException('معرفناش نحمّل الملف', res.statusCode);
    }
    return res.bodyBytes;
  }

  Future<dynamic> _send(String method, String path, {Object? body, Map<String, dynamic>? query}) async {
    var uri = Uri.parse('${AppConfig.apiBase}$path');
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(queryParameters: query.map((k, v) => MapEntry(k, '$v')));
    }
    if (!AppConfig.isAllowedUri(uri, release: kReleaseMode)) {
      AppLogger.error('Blocked non-HTTPS request', uri.replace(query: '').toString());
      throw ApiException('الاتصال مش آمن، حدّث التطبيق', 0);
    }

    final req = http.Request(method, uri);
    req.headers['Content-Type'] = 'application/json';
    req.headers['Accept'] = 'application/json';
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    if (body != null) req.body = jsonEncode(body);

    http.Response res;
    try {
      final streamed = await _client.send(req).timeout(const Duration(seconds: 20));
      res = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw ApiException('السيرفر مش بيرد، جرب تاني', 0);
    } catch (e, st) {
      AppLogger.error('Network error $method $path', e, st);
      throw ApiException('مفيش اتصال بالإنترنت', 0);
    }

    dynamic data;
    try {
      data = res.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(res.bodyBytes));
    } catch (e) {
      AppLogger.error('Bad JSON from $method $path (${res.statusCode})', e);
      data = null;
    }

    if (res.statusCode >= 400) {
      if (res.statusCode == 401 && token != null) onUnauthorized?.call();
      if (res.statusCode >= 500) {
        AppLogger.error('Server error $method $path (${res.statusCode})', data is Map ? data['ref'] : null);
      }
      // 15) بنعرض نص الخطأ بس لو هو string قصير — غير كده رسالة عامة
      final err = data is Map ? data['error'] : null;
      final msg = (err is String && err.isNotEmpty && err.length <= 200) ? err : 'حصلت مشكلة، جرب تاني';
      final code = data is Map && data['code'] is String ? data['code'] as String : null;
      throw ApiException(msg, res.statusCode, code);
    }
    return data;
  }
}

// ---------- helpers للبيانات الراجعة من Postgres ----------
int asInt(dynamic v) => v is int ? v : (v is num ? v.toInt() : int.tryParse('$v') ?? 0);

bool asBool(dynamic v) => v == true || v == 't' || v == 'true' || v == 1 || v == '1';

DateTime? asDate(dynamic v) {
  if (v == null) return null;
  try {
    return DateTime.parse('$v').toLocal();
  } catch (_) {
    return null;
  }
}
