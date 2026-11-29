import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../screens/chat/private_chat_screen.dart';
import '../../widgets/common.dart';
import '../../widgets/rules_sheet.dart';
import '../shared.dart';

// =====================================================================
//  "الونيس الموثوق": شارة لمستخدمين قدام ومتدربين على الاستماع، بيردوا على الجداد
// =====================================================================
class TrustedListenerScreen extends StatefulWidget {
  const TrustedListenerScreen({super.key});

  @override
  State<TrustedListenerScreen> createState() => _TrustedListenerScreenState();
}

class _TrustedListenerScreenState extends State<TrustedListenerScreen> {
  Map<String, dynamic>? _d;
  List<dynamic>? _requests;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await Api.instance.get('/trusted') as Map);
      if (!mounted) return;
      setState(() => _d = d);
      if (asBool(d['is_trusted'])) {
        _loadRequests();
        _timer ??= Timer.periodic(const Duration(seconds: 15), (_) => _loadRequests());
      }
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  Future<void> _loadRequests() async {
    try {
      final r = (await Api.instance.get('/listener/requests')) as List;
      if (mounted) setState(() => _requests = r);
    } catch (_) {}
  }

  Future<void> _accept(Map r) async {
    try {
      final res = await Api.instance.post('/listener/requests/${r['user_id']}/accept');
      if (!mounted) return;
      await pushPage(context, PrivateChatScreen(conversationId: asInt(res['conversation_id'])));
      _loadRequests();
    } catch (e) {
      if (mounted) showMsg(context, e);
      _loadRequests();
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    return Scaffold(
      appBar: AppBar(title: const Text('الونيس الموثوق 🎧')),
      body: d == null
          ? const LoadingView()
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 30),
                children: asBool(d['is_trusted']) ? _trustedView() : _applyView(d),
              ),
            ),
    );
  }

  List<Widget> _trustedView() => [
        SoftCard(
          color: AppColors.lavender,
          child: const Text('🎧 إنت ونيس موثوق. الناس الجديدة اللي محتاجة حد يسمعها بتظهر هنا. شكراً إنك موجود 💜',
              style: TextStyle(height: 1.6, fontWeight: FontWeight.w700, color: Color(0xFF343044))),
        ),
        const SectionTitle('ناس جديدة مستنية حد يسمعها'),
        if (_requests == null) const LoadingView(),
        if (_requests != null && _requests!.isEmpty)
          const EmptyState(emoji: '🌙', title: 'مفيش حد مستني دلوقتي', subtitle: 'هنبعتلك إشعار أول ما حد يطلب'),
        ...?_requests?.map((raw) {
          final r = raw as Map;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SoftCard(
              color: AppColors.card,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  AvatarBubble(emoji: '${r['avatar']}', color: r['avatar_color'] as String?, size: 40),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${r['nickname']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('مستني ${timeAgo(asDate(r['created_at']))}', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
                    ]),
                  ),
                  FilledButton(onPressed: () => _accept(r), child: const Text('اسمعه')),
                ]),
                const SizedBox(height: 8),
                Text('"${r['note']}"', style: const TextStyle(height: 1.5)),
                if (r['reasons'] != null) ...[
                  const SizedBox(height: 4),
                  Text('${r['reasons']}', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
                ],
              ]),
            ),
          );
        }),
        const SectionTitle('دليل الاستماع'),
        ..._guide.map((g) => ListTile(contentPadding: EdgeInsets.zero, leading: Text(g.$1, style: const TextStyle(fontSize: 20)), title: Text(g.$2))),
      ];

  List<Widget> _applyView(Map d) {
    final el = (d['eligibility'] as Map?) ?? {};
    final app = d['application'] as Map?;
    final quiz = (d['quiz'] as List?) ?? [];
    return [
      SoftCard(
        color: AppColors.lavender,
        child: const Text(
          'الونيس الموثوق مستخدم قديم في ونس، اتدرب على الاستماع، وبيرد على الناس الجديدة لما يبقوا محتاجين حد. '
          'بياخد شارة 🎧 جنب اسمه.',
          style: TextStyle(height: 1.7, color: Color(0xFF343044)),
        ),
      ),
      const SectionTitle('الشروط'),
      _req('عندك 30 يوم في ونس', asInt(el['days']) >= 30, '${el['days']} / 30 يوم'),
      _req('3 ناس شكروك إنك سمعتهم', asInt(el['thanks']) >= 3, '${el['thanks']} / 3'),
      _req('مفيش بلاغات عليك آخر 3 شهور', asInt(el['reports']) == 0, ''),
      _req('مش في فئة الأطفال', asBool(el['not_kid']), ''),
      if (app != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: SoftCard(
            color: AppColors.card,
            child: Text(app['status'] == 'pending' ? '⏳ طلبك عند الإدارة للمراجعة' : app['status'] == 'rejected' ? 'طلبك المرة دي ما اتقبلش، جرب تاني بعدين 💜' : '',
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
      const SectionTitle('التدريب', subtitle: 'اقرا الدليل وبعدين جاوب على 5 أسئلة'),
      ..._guide.map((g) => ListTile(contentPadding: EdgeInsets.zero, leading: Text(g.$1, style: const TextStyle(fontSize: 20)), title: Text(g.$2, style: const TextStyle(height: 1.5)))),
      const SizedBox(height: 12),
      if (asBool(el['not_kid']))
        ElevatedButton(
          onPressed: quiz.isEmpty ? null : () async {
            await pushPage(context, _QuizScreen(quiz: quiz));
            _load();
          },
          child: const Text('ابدأ الاختبار'),
        ),
    ];
  }

  Widget _req(String text, bool ok, String progress) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(ok ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: ok ? const Color(0xFF5CC28A) : AppColors.muted),
        title: Text(text),
        trailing: progress.isEmpty ? null : Text(progress, style: TextStyle(color: AppColors.muted)),
      );

  static const _guide = [
    ('👂', 'اسمع أكتر ما تتكلم. مش مطلوب منك تحل المشكلة، مطلوب تفهم.'),
    ('❓', 'اسأل أسئلة مفتوحة: "حاسس بإيه؟"، "إيه اللي حصل؟"'),
    ('🚫', 'متحكمش ومتقارنش: "في ناس عندها أسوأ" بيجرح.'),
    ('🔒', 'متطلبش ولا تدي أرقام أو حسابات أو أماكن. خليك جوه ونس.'),
    ('🆘', 'لو حد قال إنه ممكن يأذي نفسه: طمّنه، وابعتله أرقام المساعدة فوراً، وبلّغ الإدارة.'),
    ('🌿', 'خلي بالك من نفسك. لو الكلام تقيل عليك، قول بلطف إنك محتاج ترتاح.'),
  ];
}

class _QuizScreen extends StatefulWidget {
  final List<dynamic> quiz;
  const _QuizScreen({required this.quiz});

  @override
  State<_QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<_QuizScreen> {
  late final List<int?> _a = List.filled(widget.quiz.length, null);

  Future<void> _submit() async {
    if (_a.contains(null)) return showMsg(context, 'جاوب على كل الأسئلة');
    try {
      final r = await Api.instance.post('/trusted/apply', {'answers': _a});
      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${r['score']} / ${r['total']}'),
          content: Text('${r['message']}'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تمام'))],
        ),
      );
      if (mounted) Navigator.pop(context);
      Prefs2.instance.refresh();
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('اختبار الاستماع')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 30),
          children: [
            for (var i = 0; i < widget.quiz.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SoftCard(
                  color: AppColors.card,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${i + 1}. ${widget.quiz[i]['q']}', style: const TextStyle(fontWeight: FontWeight.w800, height: 1.5)),
                    ...List.generate((widget.quiz[i]['options'] as List).length, (j) => RadioListTile<int>(
                          contentPadding: EdgeInsets.zero,
                          value: j,
                          groupValue: _a[i],
                          activeColor: AppColors.primary,
                          onChanged: (v) => setState(() => _a[i] = v),
                          title: Text('${widget.quiz[i]['options'][j]}', style: const TextStyle(fontSize: 14.5)),
                        )),
                  ]),
                ),
              ),
            ElevatedButton(onPressed: _submit, child: const Text('سلّم')),
          ],
        ),
      );
}

// =====================================================================
//  المستخدم الجديد يطلب ونيس موثوق يسمعه
// =====================================================================
class RequestListenerScreen extends StatefulWidget {
  const RequestListenerScreen({super.key});

  @override
  State<RequestListenerScreen> createState() => _RequestListenerScreenState();
}

class _RequestListenerScreenState extends State<RequestListenerScreen> {
  final _note = TextEditingController();
  Map? _req;
  Timer? _poll;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    try {
      final r = await Api.instance.get('/listener/request');
      if (!mounted) return;
      setState(() => _req = r as Map?);
      if (r is Map && r['status'] == 'accepted' && r['conversation_id'] != null) {
        _poll?.cancel();
        await Api.instance.delete('/listener/request');
        if (!mounted) return;
        Navigator.pushReplacement(context,
            MaterialPageRoute(builder: (_) => PrivateChatScreen(conversationId: asInt(r['conversation_id']), justMatched: true)));
      } else if (r is Map && r['status'] == 'open') {
        _poll ??= Timer.periodic(const Duration(seconds: 5), (_) => _check());
      }
    } catch (_) {}
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    try {
      await Api.instance.post('/listener/request', {'note': _note.text.trim()});
      await _check();
    } catch (e) {
      if (mounted) showMsg(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    _poll?.cancel();
    _poll = null;
    await Api.instance.delete('/listener/request');
    if (mounted) setState(() => _req = null);
  }

  @override
  Widget build(BuildContext context) {
    final waiting = _req?['status'] == 'open';
    return Scaffold(
      appBar: AppBar(title: const Text('اطلب ونيس موثوق')),
      body: ListView(
        padding: const EdgeInsets.all(22),
        children: waiting
            ? [
                const SizedBox(height: 40),
                const Center(child: CircularProgressIndicator(color: AppColors.primary)),
                const SizedBox(height: 24),
                const Text('بندوّرلك على ونيس موثوق… 🎧', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text('أول ما حد يقبل، المحادثة هتفتح لوحدها. ممكن تقفل الشاشة وهنبعتلك إشعار.',
                    textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, height: 1.6)),
                const SizedBox(height: 24),
                OutlinedButton(onPressed: _cancel, child: const Text('إلغاء الطلب')),
                TextButton(onPressed: () => showHelpSheet(context), child: const Text('محتاج حد حالاً؟ 🆘')),
              ]
            : [
                const Text('🎧', textAlign: TextAlign.center, style: TextStyle(fontSize: 54)),
                const SizedBox(height: 10),
                const Text('حد متدرب على الاستماع هيكلمك', textAlign: TextAlign.center, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text('الونيس الموثوق مستخدم قديم في ونس، اتدرب يسمع من غير ما يحكم. ده متاح ليك وانت جديد حتى قبل ما تتكلم في الدواير.',
                    textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, height: 1.6)),
                const SizedBox(height: 18),
                TextField(controller: _note, maxLength: 200, minLines: 2, maxLines: 4, decoration: const InputDecoration(hintText: 'عايز تقول حاجة قبل ما تبدأ؟ (اختياري)')),
                const SizedBox(height: 8),
                ElevatedButton(onPressed: _busy ? null : _send, child: const Text('اطلب ونيس')),
              ],
      ),
    );
  }
}

// =====================================================================
//  ساعات المراقبة: متطوعين ومشرفين موجودين بالليل
// =====================================================================
class NightWatchCard extends StatefulWidget {
  const NightWatchCard({super.key});

  @override
  State<NightWatchCard> createState() => _NightWatchCardState();
}

class _NightWatchCardState extends State<NightWatchCard> {
  Map? _d;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Api.instance.get('/duty');
      if (mounted) setState(() => _d = r as Map);
    } catch (_) {}
  }

  Future<void> _talk() async {
    try {
      final r = await Api.instance.post('/duty/talk');
      if (mounted) pushPage(context, PrivateChatScreen(conversationId: asInt(r['conversation_id'])));
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  Future<void> _toggleDuty() async {
    try {
      if (asBool(_d?['me_on_duty'])) {
        await Api.instance.delete('/duty');
      } else {
        await Api.instance.post('/duty', {'hours': 2});
        if (mounted) showMsg(context, 'بدأت مناوبة ساعتين 🌙 شكراً إنك صاحي عشان الناس');
      }
      _load();
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) return const SizedBox();
    final onDuty = asInt(d['on_duty']);
    final role = Session.instance.me?['role'];
    final canVolunteer = Session.instance.isAdult &&
        (Prefs2.instance.isTrusted || asBool(d['me_on_duty']) || const ['admin', 'moderator', 'doctor'].contains(role));
    return SoftCard(
      color: const Color(0xFF2B2550),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('🌙', style: TextStyle(fontSize: 26)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              onDuty > 0 ? '$onDuty ${onDuty == 1 ? 'مشرف صاحي' : 'مشرفين صاحيين'} معاك دلوقتي' : 'مناوبة الليل',
              style: const TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w800),
            ),
          ),
        ]),
        const SizedBox(height: 6),
        Text(
          onDuty > 0 ? 'لو الليل تقيل عليك، في حد صاحي ومستعد يسمعك.' : 'المتطوعين بيبقوا موجودين في ساعات الليل. لو محتاج حد حالاً، أرقام المساعدة شغالة 24 ساعة.',
          style: const TextStyle(color: Colors.white70, height: 1.5, fontSize: 13.5),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (asBool(d['can_talk']))
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.peach, foregroundColor: const Color(0xFF343044)),
              onPressed: _talk,
              child: const Text('كلّم المناوب'),
            ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white38), minimumSize: const Size(0, 40)),
            onPressed: () => showHelpSheet(context),
            child: const Text('🆘 أرقام المساعدة'),
          ),
          if (canVolunteer)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              onPressed: _toggleDuty,
              child: Text(asBool(d['me_on_duty']) ? 'إنهاء مناوبتي' : 'ابدأ مناوبة'),
            ),
        ]),
      ]),
    );
  }
}
