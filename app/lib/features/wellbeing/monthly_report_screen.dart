import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../growth/share_card.dart';

/// تقرير شهري لطيف: "اتكلمت مع 12 شخص الشهر ده، ومزاجك اتحسن 30% 🎉"
class MonthlyReportScreen extends StatefulWidget {
  const MonthlyReportScreen({super.key});

  @override
  State<MonthlyReportScreen> createState() => _MonthlyReportScreenState();
}

class _MonthlyReportScreenState extends State<MonthlyReportScreen> {
  Map<String, dynamic>? _r;
  late DateTime _month;

  static const _months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = now.day <= 5 ? DateTime(now.year, now.month - 1) : DateTime(now.year, now.month);
    _load();
  }

  Future<void> _load() async {
    setState(() => _r = null);
    try {
      final m = '${_month.year}-${_month.month.toString().padLeft(2, '0')}';
      final r = await Api.instance.get('/me/monthly', {'month': m});
      if (mounted) setState(() => _r = Map<String, dynamic>.from(r as Map));
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  String _headline(Map r) {
    final people = asInt(r['people_talked']);
    final change = r['mood_change_pct'];
    final parts = <String>[];
    if (people > 0) parts.add('اتكلمت مع $people شخص الشهر ده');
    if (change != null && asInt(change) > 0) parts.add('ومزاجك اتحسن ${asInt(change)}% 🎉');
    if (parts.isEmpty) return 'كل خطوة صغيرة بتفرق… الشهر الجاي هيبقى أحلى 💜';
    return parts.join('، ');
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    final now = DateTime.now();
    final canNext = DateTime(_month.year, _month.month + 1).isBefore(DateTime(now.year, now.month + 1));
    return Scaffold(
      appBar: AppBar(title: const Text('تقريرك الشهري')),
      body: r == null
          ? const LoadingView()
          : ListView(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 30),
              children: [
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_right_rounded),
                    onPressed: () {
                      _month = DateTime(_month.year, _month.month - 1);
                      _load();
                    },
                  ),
                  Text('${_months[_month.month - 1]} ${_month.year}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded),
                    onPressed: canNext
                        ? () {
                            _month = DateTime(_month.year, _month.month + 1);
                            _load();
                          }
                        : null,
                  ),
                ]),
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [AppColors.primary, Color(0xFF8574C9)]),
                    borderRadius: BorderRadius.circular(26),
                  ),
                  child: Column(children: [
                    const Text('✨', style: TextStyle(fontSize: 40)),
                    const SizedBox(height: 8),
                    Text(_headline(r),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 21, height: 1.6, fontWeight: FontWeight.w800)),
                  ]),
                ),
                const SizedBox(height: 16),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.6,
                  children: [
                    _tile('🤝', r['people_talked'], 'شخص اتكلمت معاهم'),
                    _tile('💬', r['messages'], 'رسالة بعتها'),
                    _tile('👥', r['rooms'], 'دايرة شاركت فيها'),
                    _tile('🤍', r['metoo_received'], '"أنا كمان" على كلامك'),
                    _tile('💌', r['letters_sent'], 'رسالة لحد غريب'),
                    _tile('🎧', r['thanks_received'], 'حد شكرك إنك سمعته'),
                    _tile('✅', r['challenges_done'], 'تحدي يومي عملته'),
                    _tile('📅', r['mood_days'], 'يوم سجلت فيه مزاجك'),
                  ],
                ),
                const SizedBox(height: 12),
                if (r['mood_avg'] != null)
                  SoftCard(
                    color: AppColors.card,
                    child: Text(
                      'متوسط مزاجك الشهر ده ${r['mood_avg']} من 5'
                      '${r['mood_prev_avg'] != null ? ' (الشهر اللي فات ${r['mood_prev_avg']})' : ''}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () => showShareCard(context, text: _headline(r), footer: 'تقريري الشهري في ونس'),
                  icon: const Icon(Icons.ios_share_rounded),
                  label: const Text('شارك التقرير كصورة'),
                ),
              ],
            ),
    );
  }

  Widget _tile(String icon, dynamic value, String label) => SoftCard(
        color: AppColors.card,
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('$icon ${asInt(value)}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.primary)),
          Text(label, style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
        ]),
      );
}
