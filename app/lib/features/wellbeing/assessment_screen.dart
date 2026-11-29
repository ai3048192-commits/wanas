import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../screens/doctors/doctors_screen.dart';
import '../../widgets/common.dart';
import '../../widgets/rules_sheet.dart';
import '../shared.dart';

class _Test {
  final String kind, title, subtitle, intro, source;
  final List<String> questions;
  final List<(String, int)> options;
  const _Test(this.kind, this.title, this.subtitle, this.intro, this.questions, this.options, this.source);
}

/// UCLA Loneliness Scale — نسخة الـ 3 أسئلة (Hughes et al., 2004)
const _ucla = _Test(
  'ucla3',
  'مقياس الوحدة',
  'UCLA • 3 أسئلة',
  'قد إيه بتحس بالحاجات دي؟',
  [
    'قد إيه بتحس إنك مفتقد حد قريب منك يونسك؟',
    'قد إيه بتحس إنك مستبعد أو متساب برّه؟',
    'قد إيه بتحس إنك معزول عن الناس؟',
  ],
  [('نادراً', 1), ('أحياناً', 2), ('كتير', 3)],
  'Hughes, Waite, Hawkley & Cacioppo (2004) — Three-Item Loneliness Scale',
);

/// GAD-7 (Spitzer et al., 2006)
const _gad7 = _Test(
  'gad7',
  'مقياس القلق',
  'GAD-7 • 7 أسئلة',
  'في آخر أسبوعين، قد إيه ضايقتك الحاجات دي؟',
  [
    'إنك تحس بتوتر أو قلق أو إنك على أعصابك',
    'إنك مش قادر توقف القلق أو تتحكم فيه',
    'إنك تقلق زيادة على حاجات كتير مختلفة',
    'صعوبة إنك تسترخي',
    'إنك متوتر لدرجة إن صعب تقعد في مكان واحد',
    'إنك تتضايق أو تتعصب بسهولة',
    'إنك تحس بخوف كأن حاجة وحشة هتحصل',
  ],
  [('خالص', 0), ('كام يوم', 1), ('أكتر من نص الأيام', 2), ('كل يوم تقريباً', 3)],
  'Spitzer, Kroenke, Williams & Löwe (2006) — GAD-7',
);

/// اختبارات بسيطة معروفة علمياً — مش تشخيص
class AssessmentsScreen extends StatefulWidget {
  const AssessmentsScreen({super.key});

  @override
  State<AssessmentsScreen> createState() => _AssessmentsScreenState();
}

class _AssessmentsScreenState extends State<AssessmentsScreen> {
  List<dynamic> _history = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = (await Api.instance.get('/assessments')) as List;
      if (mounted) setState(() => _history = r);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final tests = [_ucla, if (!Session.instance.isKid) _gad7];
    const levels = {
      'low': 'قليل', 'moderate': 'متوسط', 'high': 'عالي',
      'minimal': 'طبيعي', 'mild': 'خفيف', 'severe': 'عالي',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('اعرف نفسك أكتر')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 30),
        children: [
          const _Disclaimer(),
          const SizedBox(height: 14),
          ...tests.map((t) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SoftCard(
                  color: AppColors.card,
                  onTap: () async {
                    await pushPage(context, _TestScreen(test: t));
                    _load();
                  },
                  child: Row(children: [
                    Text(t.kind == 'ucla3' ? '🫂' : '🌀', style: const TextStyle(fontSize: 32)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(t.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        Text('${t.subtitle} • دقيقة واحدة', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                      ]),
                    ),
                    const Icon(Icons.chevron_left_rounded),
                  ]),
                ),
              )),
          if (_history.isNotEmpty) ...[
            const SectionTitle('نتايجك اللي فاتت', subtitle: 'محدش بيشوفها غيرك'),
            ..._history.take(10).map((h) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Text(h['kind'] == 'ucla3' ? '🫂' : '🌀', style: const TextStyle(fontSize: 22)),
                  title: Text('${h['kind'] == 'ucla3' ? 'الوحدة' : 'القلق'}: ${levels[h['level']] ?? h['level']} (${h['score']})'),
                  subtitle: Text(timeAgo(asDate(h['created_at']))),
                )),
          ],
        ],
      ),
    );
  }
}

class _Disclaimer extends StatelessWidget {
  const _Disclaimer();

  @override
  Widget build(BuildContext context) => SoftCard(
        color: AppColors.lavender,
        child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('ℹ️', style: TextStyle(fontSize: 20)),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'الاختبارات دي معروفة علمياً وبتساعدك تفهم إحساسك، لكنها مش تشخيص. '
              'التشخيص بيكون مع دكتور متخصص بس.',
              style: TextStyle(height: 1.6, fontSize: 14, color: Color(0xFF343044)),
            ),
          ),
        ]),
      );
}

class _TestScreen extends StatefulWidget {
  final _Test test;
  const _TestScreen({required this.test});

  @override
  State<_TestScreen> createState() => _TestScreenState();
}

class _TestScreenState extends State<_TestScreen> {
  late final List<int?> _answers = List.filled(widget.test.questions.length, null);
  Map<String, dynamic>? _result;
  bool _sending = false;

  Future<void> _submit() async {
    if (_answers.contains(null)) return showMsg(context, 'جاوب على كل الأسئلة');
    setState(() => _sending = true);
    try {
      final r = await Api.instance.post('/assessments', {'kind': widget.test.kind, 'answers': _answers});
      if (mounted) setState(() => _result = Map<String, dynamic>.from(r as Map));
    } catch (e) {
      if (mounted) showMsg(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.test;
    return Scaffold(
      appBar: AppBar(title: Text(t.title)),
      body: _result != null ? _resultView(_result!) : ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 30),
        children: [
          Text(t.intro, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          for (var i = 0; i < t.questions.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SoftCard(
                color: AppColors.card,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${i + 1}. ${t.questions[i]}', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, height: 1.5)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: t.options
                        .map((o) => ChoiceChip(
                              label: Text(o.$1),
                              selected: _answers[i] == o.$2,
                              selectedColor: AppColors.primary,
                              labelStyle: TextStyle(color: _answers[i] == o.$2 ? Colors.white : AppColors.text),
                              onSelected: (_) => setState(() => _answers[i] = o.$2),
                            ))
                        .toList(),
                  ),
                ]),
              ),
            ),
          ElevatedButton(
            onPressed: _sending ? null : _submit,
            child: const Text('شوف النتيجة'),
          ),
          const SizedBox(height: 10),
          Text('المصدر: ${t.source}', textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
        ],
      ),
    );
  }

  Widget _resultView(Map<String, dynamic> r) {
    final score = asInt(r['score']);
    final max = asInt(r['max']);
    final suggest = asBool(r['suggest_doctor']);
    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        const SizedBox(height: 10),
        Center(
          child: SizedBox(
            width: 150,
            height: 150,
            child: Stack(alignment: Alignment.center, children: [
              SizedBox(
                width: 150,
                height: 150,
                child: CircularProgressIndicator(
                  value: max == 0 ? 0 : score / max,
                  strokeWidth: 12,
                  backgroundColor: AppColors.lavender,
                  color: suggest ? AppColors.peach : AppColors.primary,
                ),
              ),
              Text('$score / $max', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
        const SizedBox(height: 22),
        Text('${r['message']}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, height: 1.7, fontWeight: FontWeight.w700)),
        const SizedBox(height: 18),
        const _Disclaimer(),
        const SizedBox(height: 18),
        if (suggest) ...[
          ElevatedButton.icon(
            onPressed: () => pushPage(context, const DoctorsScreen()),
            icon: const Text('🩺'),
            label: const Text('كلّم دكتور نفسي'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => showHelpSheet(context),
            icon: const Text('🆘'),
            label: const Text('أرقام المساعدة'),
          ),
        ] else
          OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('تمام 💜')),
      ],
    );
  }
}
