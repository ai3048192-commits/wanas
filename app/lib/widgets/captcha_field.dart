import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/logger.dart';
import '../core/theme.dart';

/// 19) بيمسك حالة الـ captcha عشان الفورم يبعتها مع الطلب.
class CaptchaController extends ChangeNotifier {
  String? _id;
  Uint8List? image;
  bool loading = false;
  bool failed = false;
  final answer = TextEditingController();

  bool get ready => _id != null && answer.text.trim().isNotEmpty;

  /// الحقول اللي بتتضاف للـ body
  Map<String, String> get fields => {'captcha_id': _id ?? '', 'captcha_answer': answer.text.trim()};

  Future<void> refresh() async {
    loading = true;
    failed = false;
    answer.clear();
    notifyListeners();
    try {
      final res = await Api.instance.get('/captcha');
      final data = '${res['image']}';
      image = base64Decode(data.substring(data.indexOf(',') + 1));
      _id = '${res['captcha_id']}';
    } catch (e, st) {
      AppLogger.error('captcha load failed', e, st);
      failed = true;
      _id = null;
      image = null;
    }
    loading = false;
    notifyListeners();
  }

  /// لو الطلب رجع بخطأ captcha أو اتستخدمت خلاص، لازم صورة جديدة
  Future<void> handleError(Object e) async {
    // الـ captcha بتتمسح من السيرفر بعد أي محاولة، فنجيب واحدة جديدة دايماً
    if (e is ApiException && e.status != 0) await refresh();
  }

  @override
  void dispose() {
    answer.dispose();
    super.dispose();
  }
}

class CaptchaField extends StatefulWidget {
  final CaptchaController controller;
  const CaptchaField({super.key, required this.controller});

  @override
  State<CaptchaField> createState() => _CaptchaFieldState();
}

class _CaptchaFieldState extends State<CaptchaField> {
  @override
  void initState() {
    super.initState();
    if (widget.controller.image == null && !widget.controller.loading) widget.controller.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 64,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.lavender, width: 1.5),
                  ),
                  child: c.loading
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                      : c.image != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.memory(c.image!, height: 60, fit: BoxFit.contain, gaplessPlayback: true),
                            )
                          : Text('مقدرناش نحمّل الصورة', style: TextStyle(color: AppColors.muted)),
                ),
              ),
              IconButton(
                tooltip: 'صورة تانية',
                onPressed: c.loading ? null : c.refresh,
                icon: const Icon(Icons.refresh_rounded, color: AppColors.primary),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: c.answer,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            enableSuggestions: false,
            maxLength: 8,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              hintText: 'اكتب الحروف اللي في الصورة',
              counterText: '',
              prefixIcon: Icon(Icons.verified_user_outlined),
            ),
          ),
        ],
      ),
    );
  }
}
