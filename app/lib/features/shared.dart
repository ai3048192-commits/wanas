import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../core/api.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../widgets/rules_sheet.dart';

/// أدوات مشتركة لمميزات المرحلة التانية

const inviteUrl = String.fromEnvironment('INVITE_URL', defaultValue: 'https://wanas.app');

Future<T?> pushPage<T>(BuildContext context, Widget page) =>
    Navigator.push<T>(context, MaterialPageRoute(builder: (_) => page));

/// لو السيرفر قال إن الكلام فيه خطر على صاحبه، نظهر أرقام المساعدة
void handleCrisis(BuildContext context, dynamic res) {
  if (res is Map && asBool(res['crisis']) && context.mounted) showHelpSheet(context);
}

/// إعدادات المستخدم الإضافية (لهجة، ونس+، الونيس الموثوق، فترة التهدئة)
class Prefs2 extends ChangeNotifier {
  Prefs2._();
  static final Prefs2 instance = Prefs2._();

  Map<String, dynamic> data = {};

  bool get isPlus => asBool(data['is_plus']);
  bool get isTrusted => asBool(data['is_trusted']);
  bool get onDuty => asBool(data['on_duty']);
  String get dialect => (data['dialect'] ?? 'eg') as String;
  Map get cooldown => (data['cooldown'] as Map?) ?? const {};

  Future<void> refresh() async {
    try {
      data = Map<String, dynamic>.from(await Api.instance.get('/me/prefs') as Map);
      notifyListeners();
    } catch (_) {}
  }
}

const dialectLabels = {'eg': '🇪🇬 مصري', 'gulf': '🌴 خليجي', 'levant': '🌿 شامي', 'en': '🌍 English'};

Uri apiUri(String path) => Uri.parse('${AppConfig.apiBase}$path');

Map<String, String> authHeaders() =>
    Api.instance.token == null ? {} : {'Authorization': 'Bearer ${Api.instance.token}'};

/// رفع multipart (للصور)
Future<Map<String, dynamic>> uploadMultipart(String path, Map<String, String> fields,
    {String? fileField, String? filePath}) async {
  final req = http.MultipartRequest('POST', apiUri(path))
    ..headers.addAll(authHeaders())
    ..headers['Accept'] = 'application/json'
    ..fields.addAll(fields);
  if (fileField != null && filePath != null) {
    req.files.add(await http.MultipartFile.fromPath(fileField, filePath));
  }
  http.Response res;
  try {
    res = await http.Response.fromStream(await req.send().timeout(const Duration(seconds: 60)));
  } catch (_) {
    throw ApiException('مفيش اتصال بالإنترنت', 0);
  }
  dynamic data;
  try {
    data = jsonDecode(utf8.decode(res.bodyBytes));
  } catch (_) {}
  if (res.statusCode >= 400) {
    throw ApiException(data is Map && data['error'] != null ? '${data['error']}' : 'حصلت مشكلة، جرب تاني', res.statusCode);
  }
  return data is Map ? Map<String, dynamic>.from(data) : {};
}

/// عنوان قسم
class SectionTitle extends StatelessWidget {
  final String text;
  final String? subtitle;
  const SectionTitle(this.text, {super.key, this.subtitle});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(subtitle!, style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.5)),
              ),
          ],
        ),
      );
}

/// صندوق كتابة بسيط في bottom sheet
Future<String?> askText(BuildContext context,
    {required String title, String? hint, int maxLength = 500, int minLines = 3, String? note}) {
  final c = TextEditingController();
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(22, 20, 22, MediaQuery.of(ctx).viewInsets.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          if (note != null) ...[
            const SizedBox(height: 6),
            Text(note, textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, height: 1.5, fontSize: 13.5)),
          ],
          const SizedBox(height: 14),
          TextField(
            controller: c,
            autofocus: true,
            minLines: minLines,
            maxLines: 8,
            maxLength: maxLength,
            decoration: InputDecoration(hintText: hint),
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: const Text('ابعت'),
          ),
        ],
      ),
    ),
  );
}

/// شريط أفقي بسيط (للتقارير والتحليلات)
class BarRow extends StatelessWidget {
  final String label;
  final num? value;
  final num max;
  final Color? color;
  const BarRow({super.key, required this.label, required this.value, required this.max, this.color});

  @override
  Widget build(BuildContext context) {
    final v = value ?? 0;
    final frac = max <= 0 ? 0.0 : (v / max).clamp(0.0, 1.0).toDouble();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 120, child: Text(label, style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis)),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: frac,
                minHeight: 12,
                backgroundColor: AppColors.lavender,
                color: color ?? AppColors.primary,
              ),
            ),
          ),
          SizedBox(
            width: 44,
            child: Text(value == null ? '<5' : '$value',
                textAlign: TextAlign.end, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}
