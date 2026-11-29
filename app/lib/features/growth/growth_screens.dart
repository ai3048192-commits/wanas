import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../screens/doctors/doctors_screen.dart';
import '../../widgets/common.dart';
import '../shared.dart';

// =====================================================================
//  شراكات: جامعات ومدارس وجمعيات صحة نفسية، وكافيهات بخصم لمستخدمي ونس
// =====================================================================
class PartnersScreen extends StatefulWidget {
  const PartnersScreen({super.key});

  @override
  State<PartnersScreen> createState() => _PartnersScreenState();
}

class _PartnersScreenState extends State<PartnersScreen> {
  late Future<List<dynamic>> _future = _load();
  Future<List<dynamic>> _load() async => (await Api.instance.get('/partners')) as List;

  static const kinds = {'ngo': ('💚', 'جمعيات صحة نفسية'), 'university': ('🎓', 'جامعات'), 'school': ('🏫', 'مدارس'), 'cafe': ('☕', 'أماكن للخروجات')};

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('شركاء ونس')),
      body: FutureBuilder<List<dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return ErrorView(error: snap.error!, onRetry: () => setState(() => _future = _load()));
          if (!snap.hasData) return const LoadingView();
          final items = snap.data!;
          if (items.isEmpty) return const EmptyState(emoji: '🤝', title: 'قريب هيبقى عندنا شركاء');
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 30),
            children: [
              for (final k in kinds.keys)
                if (items.any((p) => p['kind'] == k)) ...[
                  SectionTitle('${kinds[k]!.$1} ${kinds[k]!.$2}'),
                  ...items.where((p) => p['kind'] == k).map((raw) {
                    final p = raw as Map;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SoftCard(
                        color: AppColors.card,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${p['name']}', style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                          if ('${p['city']}'.isNotEmpty) Text('📍 ${p['city']}', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                          if ('${p['description']}'.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text('${p['description']}', style: const TextStyle(height: 1.5)),
                          ],
                          if ('${p['perk']}'.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text('🎁 ${p['perk']}', style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w800)),
                          ],
                          Row(children: [
                            if (p['code'] != null)
                              TextButton.icon(
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: '${p['code']}'));
                                  showMsg(context, 'اتنسخ الكود 📋');
                                },
                                icon: const Icon(Icons.copy_rounded, size: 16),
                                label: Text('${p['code']}'),
                              ),
                            const Spacer(),
                            if (p['url'] != null && '${p['url']}'.isNotEmpty)
                              TextButton(
                                onPressed: () => launchUrl(Uri.parse('${p['url']}'), mode: LaunchMode.externalApplication),
                                child: const Text('اعرف أكتر'),
                              ),
                          ]),
                        ]),
                      ),
                    );
                  }),
                ],
              const SizedBox(height: 10),
              Text('عايز تبقى شريك لونس؟ الجامعات والمدارس والجمعيات والأماكن الهادية يقدروا يتواصلوا مع إدارة ونس.',
                  style: TextStyle(color: AppColors.muted, height: 1.6, fontSize: 13)),
            ],
          );
        },
      ),
    );
  }
}

// =====================================================================
//  ونس+: جلسات دكاترة، مواضيع وأفاتارات زيادة، وتبرع. الدعم الأساسي ببلاش دايماً
// =====================================================================
class PlusScreen extends StatefulWidget {
  const PlusScreen({super.key});

  @override
  State<PlusScreen> createState() => _PlusScreenState();
}

class _PlusScreenState extends State<PlusScreen> {
  Map<String, dynamic>? _d;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = Map<String, dynamic>.from(await Api.instance.get('/plus') as Map);
      if (mounted) setState(() => _d = r);
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  Future<void> _request(String kind) async {
    final ref = TextEditingController();
    final amount = TextEditingController(text: kind == 'plus' ? '${_d?['price'] ?? ''}' : '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(kind == 'plus' ? 'اشترك في ونس+' : 'تبرّع لونس 💜'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${_d?['instructions'] ?? ''}', style: const TextStyle(height: 1.6)),
          const SizedBox(height: 10),
          TextField(controller: amount, keyboardType: TextInputType.number, decoration: const InputDecoration(hintText: 'المبلغ بالجنيه')),
          const SizedBox(height: 8),
          TextField(controller: ref, decoration: const InputDecoration(hintText: 'رقم العملية')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ابعت')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.instance.post('/plus/requests', {'kind': kind, 'payment_ref': ref.text.trim(), 'amount': int.tryParse(amount.text.trim()) ?? 0});
      if (!mounted) return;
      showMsg(context, kind == 'plus' ? 'وصلنا طلبك 💜 هنفعّله خلال 24 ساعة' : 'شكراً من قلبنا 💜 تبرعك بيخلي ونس ببلاش لناس كتير');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  Future<void> _pickAvatar() async {
    final avatars = (_d?['avatars'] as List?) ?? [];
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.background,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Wrap(
          spacing: 14,
          runSpacing: 14,
          alignment: WrapAlignment.center,
          children: avatars
              .map((a) => GestureDetector(
                    onTap: () => Navigator.pop(ctx, '$a'),
                    child: AvatarBubble(emoji: '$a', color: Session.instance.me?['avatar_color'] as String?, size: 60),
                  ))
              .toList(),
        ),
      ),
    );
    if (picked == null) return;
    try {
      await Api.instance.put('/me/prefs', {'avatar': picked});
      await Session.instance.refreshMe();
      if (mounted) showMsg(context, 'أفاتارك الجديد ✨');
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final plus = asBool(d?['is_plus']);
    final adult = Session.instance.isAdult;
    const statusLabel = {'pending': '⏳ بيتراجع', 'approved': '✅ اتأكد', 'rejected': '❌ ما اتأكدش'};
    return Scaffold(
      appBar: AppBar(title: const Text('ونس+ ✨')),
      body: d == null
          ? const LoadingView()
          : ListView(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 30),
              children: [
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [AppColors.primary, Color(0xFFF3A995)]),
                    borderRadius: BorderRadius.circular(26),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(plus ? '✨ إنت مشترك في ونس+' : '✨ ونس+',
                        style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text(
                      plus
                          ? 'شكراً إنك بتدعم ونس 💜${d['plus_until'] != null ? '\nلحد ${asDate(d['plus_until'])?.day}/${asDate(d['plus_until'])?.month}' : ''}'
                          : 'نسخة خفيفة بـ ${d['price']} جنيه في الشهر. الدعم الأساسي في ونس هيفضل ببلاش دايماً.',
                      style: const TextStyle(color: Colors.white, height: 1.6),
                    ),
                  ]),
                ),
                const SectionTitle('مميزات ونس+'),
                _perk('🎭', 'أفاتارات زيادة', '12 أفاتار جديد مش موجودين في النسخة العادية', plus ? _pickAvatar : null),
                _perk('🩺', 'جلسات مع دكاترة', 'احجز جلسة مع متخصص من صفحة الدكاترة', () => pushPage(context, const DoctorsScreen())),
                _perk('💜', 'إنت بتدعم غيرك', 'اشتراكك بيخلي ونس ببلاش للي مش قادر', null),
                const SizedBox(height: 16),
                if (!adult)
                  Text('الاشتراك والتبرع متاحين لـ 18 سنة وأكبر بس.', style: TextStyle(color: AppColors.muted))
                else ...[
                  if (!plus) ElevatedButton(onPressed: () => _request('plus'), child: const Text('اشترك')),
                  const SizedBox(height: 10),
                  OutlinedButton(onPressed: () => _request('donation'), child: const Text('تبرّع بأي مبلغ 💜')),
                ],
                if ((d['requests'] as List?)?.isNotEmpty ?? false) ...[
                  const SectionTitle('طلباتك'),
                  ...(d['requests'] as List).map((r) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${r['kind'] == 'plus' ? 'اشتراك' : 'تبرع'} • ${r['amount']} جنيه'),
                        subtitle: Text(timeAgo(asDate(r['created_at']))),
                        trailing: Text(statusLabel[r['status']] ?? ''),
                      )),
                ],
              ],
            ),
    );
  }

  Widget _perk(String icon, String title, String sub, VoidCallback? onTap) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Text(icon, style: const TextStyle(fontSize: 26)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(sub),
        trailing: onTap == null ? null : const Icon(Icons.chevron_left_rounded),
        onTap: onTap,
      );
}

// =====================================================================
//  اختيار اللهجة / اللغة (خليجي، شامي، إنجليزي… عشان المغتربين بالذات)
// =====================================================================
Future<void> pickDialect(BuildContext context) async {
  final current = Prefs2.instance.dialect;
  final picked = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 16),
        const Text('لهجتك أو لغتك', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 6, 24, 8),
          child: Text('هنقترحلك دايرة بلهجتك ومحتوى بلغتك. كل الدواير مفتوحة للكل.',
              textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, height: 1.5)),
        ),
        ...dialectLabels.entries.map((e) => RadioListTile<String>(
              value: e.key,
              groupValue: current,
              activeColor: AppColors.primary,
              title: Text(e.value),
              onChanged: (v) => Navigator.pop(ctx, v),
            )),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (picked == null || picked == current) return;
  try {
    await Api.instance.put('/me/prefs', {'dialect': picked});
    await Prefs2.instance.refresh();
    if (context.mounted) showMsg(context, 'تمام ${dialectLabels[picked]} — دايرتك موجودة في الدواير 💜');
  } catch (e) {
    if (context.mounted) showMsg(context, e);
  }
}
