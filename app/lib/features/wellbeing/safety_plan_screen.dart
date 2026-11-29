import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/rules_sheet.dart';

/// "خطة أمان": الحاجات اللي بتهديك والناس اللي تكلمها لو حصلت أزمة.
/// محفوظة على الموبايل بس — مش بتتبعت للسيرفر أبداً.
class SafetyPlanScreen extends StatefulWidget {
  const SafetyPlanScreen({super.key});

  @override
  State<SafetyPlanScreen> createState() => _SafetyPlanScreenState();
}

class _SafetyPlanScreenState extends State<SafetyPlanScreen> {
  static const _key = 'wanas_safety_plan';

  static const sections = [
    ('signs', '⚠️', 'علامات إن الأزمة جاية', 'أفكار أو مشاعر أو مواقف بتحصل قبلها', 'مثلاً: بقعد لوحدي وأقفل الموبايل'),
    ('calm', '🌿', 'حاجات بتهديني', 'حاجات أقدر أعملها لوحدي', 'مثلاً: دش دافي، تمرين التنفس، أسمع قرآن أو أغنية'),
    ('places', '☕', 'أماكن وناس بتلهيني', 'أماكن عامة أو ناس أقعد معاهم من غير ما أحكي', 'مثلاً: بيت جدتي، الجامع، الكافيه اللي جنبنا'),
    ('people', '📞', 'ناس أكلمهم لو احتجت', 'اسم ورقم (محفوظين عندك بس)', 'مثلاً: ماما - 01xxxxxxxxx'),
    ('safe', '🔒', 'إزاي أخلي المكان آمن', 'أبعد عن أي حاجة ممكن أأذي بيها نفسي', 'مثلاً: أدي الأدوية لحد أثق فيه'),
    ('reasons', '💜', 'أسباب أعيش عشانها', 'ناس، أحلام، حاجات بحبها', 'مثلاً: أختي الصغيرة، نفسي أسافر'),
  ];

  Map<String, List<String>> _plan = {};
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    final m = raw == null ? <String, dynamic>{} : jsonDecode(raw) as Map<String, dynamic>;
    setState(() {
      _plan = {for (final s in sections) s.$1: List<String>.from((m[s.$1] as List?) ?? const [])};
      _loaded = true;
    });
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(_plan));
  }

  Future<void> _add(String key, String hint) async {
    final c = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: TextField(controller: c, autofocus: true, maxLength: 120, decoration: InputDecoration(hintText: hint)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('ضيف')),
        ],
      ),
    );
    if (v == null || v.isEmpty) return;
    setState(() => _plan[key]!.add(v));
    _save();
  }

  /// لو السطر فيه رقم، ندوس عليه نتصل
  String? _phoneIn(String s) {
    final digits = s.replaceAll(RegExp(r'[^0-9+]'), '');
    return digits.length >= 3 ? digits : null;
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const Scaffold(body: LoadingView());
    return Scaffold(
      appBar: AppBar(
        title: const Text('خطة الأمان بتاعتي'),
        actions: [IconButton(icon: const Text('🆘', style: TextStyle(fontSize: 18)), onPressed: () => showHelpSheet(context))],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 30),
        children: [
          SoftCard(
            color: AppColors.lavender,
            child: const Text(
              'اكتب خطتك وانت هادي، عشان لما الأزمة تيجي تلاقيها جاهزة قدامك. '
              'الخطة دي محفوظة على موبايلك بس، ومحدش يقدر يشوفها حتى ونس 🔒',
              style: TextStyle(height: 1.7, color: Color(0xFF343044)),
            ),
          ),
          const SizedBox(height: 12),
          ...sections.map((s) {
            final items = _plan[s.$1]!;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SoftCard(
                color: AppColors.card,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(s.$2, style: const TextStyle(fontSize: 22)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.$3, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        Text(s.$4, style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                      ]),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_circle_rounded, color: AppColors.primary),
                      onPressed: () => _add(s.$1, s.$5),
                    ),
                  ]),
                  ...items.asMap().entries.map((e) {
                    final phone = s.$1 == 'people' ? _phoneIn(e.value) : null;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(phone != null ? Icons.call_rounded : Icons.circle, size: phone != null ? 20 : 8, color: AppColors.primary),
                      title: Text(e.value, style: const TextStyle(fontSize: 15)),
                      onTap: phone == null ? null : () => launchUrl(Uri.parse('tel:$phone')),
                      trailing: IconButton(
                        icon: Icon(Icons.close_rounded, size: 18, color: AppColors.muted),
                        onPressed: () {
                          setState(() => items.removeAt(e.key));
                          _save();
                        },
                      ),
                    );
                  }),
                ]),
              ),
            );
          }),
          SoftCard(
            color: const Color(0xFFFCE3DA),
            onTap: () => showHelpSheet(context),
            child: const Row(children: [
              Text('🆘', style: TextStyle(fontSize: 22)),
              SizedBox(width: 10),
              Expanded(
                child: Text('لو كل ده ما نفعش، كلم خط المساعدة فوراً. إنت مهم.',
                    style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF343044))),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}
