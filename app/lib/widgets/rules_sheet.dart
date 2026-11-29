import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/theme.dart';
import 'common.dart';

const communityRules = <(String, String)>[
  ('🎭', 'متقولش اسمك الحقيقي، ولا رقمك، ولا عنوانك، ولا حساباتك.'),
  ('🤍', 'اسمع من غير ما تحكم على حد. كل واحد ليه ظروفه.'),
  ('🚫', 'ممنوع التنمر أو الشتيمة أو أي كلام يجرح.'),
  ('🛡️', 'لو حد ضايقك، بلّغ عنه أو اعمله حظر فوراً.'),
  ('☕', 'لو اتفقتوا تخرجوا، يبقى في مكان عام وزحمة دايماً.'),
  ('🆘', 'لو حاسس إنك ممكن تأذي نفسك، كلم خط المساعدة فوراً.'),
];

/// أرقام المساعدة (مصر) — راجعها وحدّثها حسب بلدك قبل النشر
const helplines = <(String, String, String)>[
  ('الخط الساخن للصحة النفسية', '08008880700', 'مجاني'),
  ('الأمانة العامة للصحة النفسية', '0220816831', ''),
  ('خط نجدة الطفل', '16000', 'للأطفال'),
  ('الإسعاف', '123', 'طوارئ'),
];

Future<void> showHelpSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: AppColors.background,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('🆘', textAlign: TextAlign.center, style: TextStyle(fontSize: 40)),
            const SizedBox(height: 8),
            const Text('إنت مهم، ووجودك فارق',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('لو حاسس إنك في خطر أو ممكن تأذي نفسك، كلم حد من دول دلوقتي. مفيش حاجة تستاهل.',
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, height: 1.6)),
            const SizedBox(height: 18),
            ...helplines.map((h) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SoftCard(
                    onTap: () => launchUrl(Uri.parse('tel:${h.$2}')),
                    child: Row(
                      children: [
                        const CircleAvatar(
                            backgroundColor: AppColors.peach, child: Icon(Icons.call, color: Colors.white)),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(h.$1, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
                              if (h.$3.isNotEmpty) Text(h.$3, style: TextStyle(color: AppColors.muted, fontSize: 13)),
                            ],
                          ),
                        ),
                        Text(h.$2,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, color: AppColors.primary, fontSize: 16)),
                      ],
                    ),
                  ),
                )),
          ],
        ),
      ),
    ),
  );
}

/// شيت البلاغ / الحظر
Future<bool> showUserActions(BuildContext context, {required int userId, required String nickname, String context0 = ''}) async {
  final result = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          Text(nickname, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(Icons.flag_outlined, color: AppColors.peach),
            title: const Text('بلّغ عن مضايقة'),
            onTap: () => Navigator.pop(context, 'report'),
          ),
          ListTile(
            leading: const Icon(Icons.block, color: Colors.redAccent),
            title: const Text('حظر (مش هيقدر يكلمك تاني)'),
            onTap: () => Navigator.pop(context, 'block'),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (result == null || !context.mounted) return false;

  try {
    if (result == 'block') {
      await Api.instance.post('/blocks', {'user_id': userId});
      if (context.mounted) showMsg(context, 'تم الحظر. مش هتشوف رسايله تاني.');
      return true;
    }
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('إيه اللي حصل؟'),
        children: ['تنمر أو شتيمة', 'كلام غير لائق', 'طلب معلومات شخصية', 'إزعاج / سبام', 'حاجة تانية']
            .map((r) => SimpleDialogOption(onPressed: () => Navigator.pop(ctx, r), child: Text(r)))
            .toList(),
      ),
    );
    if (reason == null) return false;
    await Api.instance.post('/reports', {'user_id': userId, 'reason': reason, 'context': context0});
    if (context.mounted) showMsg(context, 'شكراً إنك بلّغت 💜 هنراجع الموضوع.');
  } catch (e) {
    if (context.mounted) showMsg(context, e);
  }
  return false;
}
