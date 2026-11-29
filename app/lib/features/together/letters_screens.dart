import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../shared.dart';

// =====================================================================
//  رسالة لحد غريب: تكتب رسالة دعم، والتطبيق يوصلها لحد مزاجه وحش النهارده
// =====================================================================
class KindLettersScreen extends StatefulWidget {
  const KindLettersScreen({super.key});

  @override
  State<KindLettersScreen> createState() => _KindLettersScreenState();
}

class _KindLettersScreenState extends State<KindLettersScreen> {
  List<dynamic>? _inbox;
  List<dynamic>? _sent;

  static const _starters = [
    'مش عارفك، بس عارف إن النهارده كان صعب عليك… ',
    'إنت أقوى مما انت فاكر، والدليل إنك لسه بتحاول. ',
    'لو محدش قالهالك النهارده: وجودك فارق 🤍 ',
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([Api.instance.get('/kind-letters/inbox'), Api.instance.get('/kind-letters/sent')]);
      if (mounted) setState(() {
        _inbox = r[0] as List;
        _sent = r[1] as List;
      });
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  Future<void> _write() async {
    final text = await askText(context,
        title: 'اكتب لحد غريب 💌',
        hint: _starters[DateTime.now().second % _starters.length],
        note: 'الرسالة هتوصل لحد في سنك مزاجه وحش النهارده، من غير اسمك. اكتب الكلام اللي كنت تحب حد يقولهولك.');
    if (text == null || text.isEmpty) return;
    try {
      final r = await Api.instance.post('/kind-letters', {'body': text});
      if (!mounted) return;
      handleCrisis(context, r);
      showMsg(context, 'رسالتك في الطريق 💌 هنقولك لما توصل وتفرق مع حد');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  Future<void> _felt(Map l) async {
    try {
      await Api.instance.post('/kind-letters/${l['id']}/felt');
      setState(() => l['felt'] = true);
      if (mounted) showMsg(context, 'هنقول لصاحب الرسالة إنها وصلت 🤍');
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  Future<void> _report(Map l) async {
    try {
      await Api.instance.post('/kind-letters/${l['id']}/report');
      setState(() => _inbox?.remove(l));
      if (mounted) showMsg(context, 'آسفين إن ده حصل 💜 هنراجع الموضوع');
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    const status = {'waiting': '⏳ مستنية حد محتاجها', 'delivered': '📬 وصلت', 'felt': '🤍 وصلت وفرقت معاه'};
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('رسالة لحد غريب'),
          bottom: TabBar(
            labelColor: AppColors.primary,
            unselectedLabelColor: AppColors.muted,
            indicatorColor: AppColors.primary,
            tabs: const [Tab(text: '📬 وصلتلي'), Tab(text: '✉️ بعتها')],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _write,
          backgroundColor: AppColors.peach,
          foregroundColor: AppColors.text,
          icon: const Icon(Icons.mail_outline_rounded),
          label: const Text('اكتب رسالة', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: _inbox == null
            ? const LoadingView()
            : TabBarView(children: [
                RefreshIndicator(
                  onRefresh: _load,
                  child: _inbox!.isEmpty
                      ? ListView(children: const [
                          SizedBox(height: 60),
                          EmptyState(
                            emoji: '📭',
                            title: 'مفيش رسايل لسه',
                            subtitle: 'لو يومك كان صعب، سجّل مزاجك في الرئيسية… وممكن توصلك رسالة من حد غريب بيفكر فيك',
                          ),
                        ])
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(18, 14, 18, 100),
                          itemCount: _inbox!.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 12),
                          itemBuilder: (_, i) {
                            final l = _inbox![i] as Map;
                            return SoftCard(
                              color: const Color(0xFFFCE9D9),
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('💌 من حد غريب بيفكر فيك', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF343044))),
                                  const SizedBox(height: 10),
                                  Text('${l['body']}', style: const TextStyle(fontSize: 16.5, height: 1.7, color: Color(0xFF343044))),
                                  const SizedBox(height: 12),
                                  Row(children: [
                                    Text(timeAgo(asDate(l['delivered_at'])), style: const TextStyle(fontSize: 12, color: Color(0xFF8A8599))),
                                    const Spacer(),
                                    IconButton(
                                      tooltip: 'بلّغ',
                                      onPressed: () => _report(l),
                                      icon: const Icon(Icons.flag_outlined, size: 20, color: Color(0xFF8A8599)),
                                    ),
                                    FilledButton(
                                      onPressed: asBool(l['felt']) ? null : () => _felt(l),
                                      child: Text(asBool(l['felt']) ? 'قلتله 🤍' : 'وصلتني 🤍'),
                                    ),
                                  ]),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                RefreshIndicator(
                  onRefresh: _load,
                  child: (_sent ?? []).isEmpty
                      ? ListView(children: const [
                          SizedBox(height: 60),
                          EmptyState(emoji: '✉️', title: 'لسه ما بعتش رسايل', subtitle: 'كلمة منك ممكن تغيّر يوم حد'),
                        ])
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(18, 14, 18, 100),
                          itemCount: _sent!.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (_, i) {
                            final l = _sent![i] as Map;
                            return SoftCard(
                              color: AppColors.card,
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${l['body']}', maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.6)),
                                const SizedBox(height: 8),
                                Text(status[l['status']] ?? '', style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
                              ]),
                            );
                          },
                        ),
                ),
              ]),
      ),
    );
  }
}

// =====================================================================
//  رسالة لنفسك بعد شهر: تكتب وانت تعبان، وبعد شهر توصلك وتشوف إنك عدّيت
// =====================================================================
class FutureLettersScreen extends StatefulWidget {
  const FutureLettersScreen({super.key});

  @override
  State<FutureLettersScreen> createState() => _FutureLettersScreenState();
}

class _FutureLettersScreenState extends State<FutureLettersScreen> {
  List<dynamic>? _items;
  static const _moodEmoji = ['😢', '😔', '😐', '🙂', '😄'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = (await Api.instance.get('/future-letters')) as List;
      if (mounted) setState(() => _items = r);
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  Future<void> _write() async {
    final c = TextEditingController();
    int days = 30;
    int mood = 0;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(22, 20, 22, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('رسالة لنفسك 🕊️', textAlign: TextAlign.center, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text('اكتب إنت حاسس بإيه دلوقتي، ولما الرسالة توصلك هتشوف قد إيه عدّيت.',
                  textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, height: 1.5)),
              const SizedBox(height: 14),
              Text('مزاجك دلوقتي:', style: TextStyle(color: AppColors.muted)),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: List.generate(5, (i) => GestureDetector(
                      onTap: () => set(() => mood = i + 1),
                      child: Text(_moodEmoji[i], style: TextStyle(fontSize: mood == i + 1 ? 34 : 26)),
                    )),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: c,
                minLines: 4,
                maxLines: 10,
                maxLength: 3000,
                decoration: const InputDecoration(hintText: 'عزيزي أنا بعد شهر…'),
              ),
              Wrap(
                spacing: 8,
                alignment: WrapAlignment.center,
                children: [(7, 'بعد أسبوع'), (30, 'بعد شهر'), (90, 'بعد 3 شهور')]
                    .map((d) => ChoiceChip(
                          label: Text(d.$2),
                          selected: days == d.$1,
                          selectedColor: AppColors.lavender,
                          onSelected: (_) => set(() => days = d.$1),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 10),
              ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('اقفلها وابعتها للمستقبل 🔒')),
            ],
          ),
        ),
      ),
    );
    if (ok != true || c.text.trim().isEmpty) return;
    try {
      final r = await Api.instance.post('/future-letters', {'body': c.text.trim(), 'days': days, if (mood > 0) 'mood': mood});
      if (!mounted) return;
      handleCrisis(context, r);
      showMsg(context, 'اتقفلت 🔒 هتوصلك بعد $days يوم');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  Future<void> _open(Map l) async {
    try {
      final r = Map<String, dynamic>.from(await Api.instance.post('/future-letters/${l['id']}/open') as Map);
      if (!mounted) return;
      _load();
      final then = asInt(r['mood']);
      final now = asInt(r['mood_now']);
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('رسالة منك، من ${timeAgo(asDate(r['created_at']))} 🕊️'),
          content: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('${r['body']}', style: const TextStyle(fontSize: 16, height: 1.7)),
              if (then > 0) ...[
                const SizedBox(height: 16),
                Text('وقتها كان مزاجك ${_moodEmoji[then - 1]}${now > 0 ? '  والنهارده ${_moodEmoji[now - 1]}' : ''}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                if (now > then) const Text('شايف؟ إنت عدّيت 🎉', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w800)),
              ],
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('🤍'))],
        ),
      );
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('رسالة لنفسك')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _write,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.edit_note_rounded),
        label: const Text('اكتب لنفسك', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: _items == null
          ? const LoadingView()
          : _items!.isEmpty
              ? const EmptyState(
                  emoji: '🕊️',
                  title: 'اكتب لنفسك وانت تعبان',
                  subtitle: 'الرسالة هتتقفل وتوصلك بعد شهر… وساعتها هتشوف إنك عدّيت.')
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 100),
                  itemCount: _items!.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final l = _items![i] as Map;
                    final arrived = asBool(l['arrived']);
                    final opened = l['opened_at'] != null;
                    final at = asDate(l['deliver_at']);
                    return SoftCard(
                      color: arrived && !opened ? AppColors.lavender : AppColors.card,
                      onTap: arrived ? () => _open(l) : null,
                      child: Row(children: [
                        Text(arrived ? (opened ? '📖' : '💌') : '🔒', style: const TextStyle(fontSize: 28)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(arrived ? (opened ? 'رسالة اتفتحت' : 'وصلتلك رسالة من نفسك!') : 'مقفولة',
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                            Text(
                              arrived
                                  ? 'اتكتبت ${timeAgo(asDate(l['created_at']))}'
                                  : 'هتتفتح يوم ${at == null ? '' : '${at.day}/${at.month}/${at.year}'}',
                              style: TextStyle(color: AppColors.muted, fontSize: 13),
                            ),
                          ]),
                        ),
                        if (!arrived)
                          IconButton(
                            icon: Icon(Icons.delete_outline, color: AppColors.muted),
                            onPressed: () async {
                              await Api.instance.delete('/future-letters/${l['id']}');
                              _load();
                            },
                          ),
                      ]),
                    );
                  },
                ),
    );
  }
}
