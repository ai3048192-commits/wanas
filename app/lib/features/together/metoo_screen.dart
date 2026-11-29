import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../growth/share_card.dart';
import '../shared.dart';

/// "أنا كمان 🤍": جملة قصيرة من غير اسم، والناس تدوس "أنا كمان"
class MeTooScreen extends StatefulWidget {
  const MeTooScreen({super.key});

  @override
  State<MeTooScreen> createState() => _MeTooScreenState();
}

class _MeTooScreenState extends State<MeTooScreen> {
  final List<Map<String, dynamic>> _posts = [];
  bool _loading = true;
  bool _more = true;
  final _scroll = ScrollController();

  static const _examples = ['النهارده محدش سأل عليا', 'حاسس إني بتكلم ومحدش سامعني', 'وحشني حد مش هيرجع'];

  @override
  void initState() {
    super.initState();
    _load(reset: true);
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300) _load();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (!reset && (!_more || _loading && _posts.isNotEmpty)) return;
    _loading = true;
    try {
      final before = reset || _posts.isEmpty ? 0 : asInt(_posts.last['id']);
      final rows = (await Api.instance.get('/metoo', {'before': before})) as List;
      if (!mounted) return;
      setState(() {
        if (reset) _posts.clear();
        _posts.addAll(rows.map((e) => Map<String, dynamic>.from(e as Map)));
        _more = rows.length >= 30;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showMsg(context, e);
      }
    }
  }

  Future<void> _write() async {
    final text = await askText(context,
        title: 'إيه اللي حاسس بيه؟',
        hint: _examples[DateTime.now().second % _examples.length],
        maxLength: 140,
        minLines: 2,
        note: 'من غير اسم. الناس هتشوف الجملة بس، ويقولولك "أنا كمان".');
    if (text == null || text.isEmpty) return;
    try {
      final r = await Api.instance.post('/metoo', {'body': text});
      if (!mounted) return;
      handleCrisis(context, r);
      showMsg(context, 'اتنشرت 🤍 هتعرف قريب إنك مش لوحدك');
      _load(reset: true);
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  Future<void> _react(Map<String, dynamic> p) async {
    final felt = asBool(p['felt']);
    setState(() {
      p['felt'] = !felt;
      p['count'] = asInt(p['count']) + (felt ? -1 : 1);
    });
    try {
      final r = await Api.instance.post('/metoo/${p['id']}/react');
      if (mounted) setState(() {
        p['felt'] = r['felt'];
        p['count'] = r['count'];
      });
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  Future<void> _more_(Map<String, dynamic> p) async {
    final mine = asBool(p['mine']);
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.background,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.ios_share_rounded),
            title: const Text('شاركها كصورة'),
            onTap: () => Navigator.pop(ctx, 'share'),
          ),
          if (mine)
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
              title: const Text('امسحها'),
              onTap: () => Navigator.pop(ctx, 'delete'),
            )
          else
            ListTile(
              leading: const Icon(Icons.flag_outlined, color: AppColors.peach),
              title: const Text('بلّغ عنها'),
              onTap: () => Navigator.pop(ctx, 'report'),
            ),
        ]),
      ),
    );
    if (action == null || !mounted) return;
    try {
      if (action == 'share') {
        await showShareCard(context, text: '${p['body']}', footer: '🤍 ${p['count']} شخص قالوا "أنا كمان"');
      } else if (action == 'delete') {
        await Api.instance.delete('/metoo/${p['id']}');
        setState(() => _posts.remove(p));
      } else {
        await Api.instance.post('/metoo/${p['id']}/report');
        setState(() => _posts.remove(p));
        if (mounted) showMsg(context, 'شكراً 💜 هنراجعها');
      }
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('أنا كمان 🤍')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _write,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.edit_rounded),
        label: const Text('قول اللي حاسس بيه', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => _load(reset: true),
        child: _loading && _posts.isEmpty
            ? const LoadingView()
            : ListView.separated(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 100),
                itemCount: _posts.length + 1,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return Text(
                      _posts.isEmpty
                          ? 'لسه محدش كتب حاجة… ابدأ إنت، وهتلاقي ناس حاسة زيك.'
                          : 'جمل من ناس زيك، من غير أسماء. لو حاسس نفس الإحساس دوس "أنا كمان".',
                      style: TextStyle(color: AppColors.muted, height: 1.6),
                    );
                  }
                  final p = _posts[i - 1];
                  final felt = asBool(p['felt']);
                  final count = asInt(p['count']);
                  return SoftCard(
                    color: AppColors.card,
                    padding: const EdgeInsets.fromLTRB(18, 16, 10, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text('"${p['body']}"',
                                  style: const TextStyle(fontSize: 18, height: 1.6, fontWeight: FontWeight.w700)),
                            ),
                            IconButton(
                              icon: Icon(Icons.more_horiz_rounded, color: AppColors.muted),
                              onPressed: () => _more_(p),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text(timeAgo(asDate(p['created_at'])), style: TextStyle(fontSize: 12, color: AppColors.muted)),
                            const Spacer(),
                            if (count > 0)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(end: 8),
                                child: Text('$count حاسين زيك',
                                    style: const TextStyle(fontSize: 12.5, color: AppColors.primary, fontWeight: FontWeight.w700)),
                              ),
                            FilledButton.tonal(
                              style: FilledButton.styleFrom(
                                backgroundColor: felt ? AppColors.primary : AppColors.lavender,
                                foregroundColor: felt ? Colors.white : AppColors.text,
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                              ),
                              onPressed: asBool(p['mine']) ? null : () => _react(p),
                              child: Text(asBool(p['mine']) ? 'جملتك 🤍' : 'أنا كمان 🤍',
                                  style: const TextStyle(fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}
