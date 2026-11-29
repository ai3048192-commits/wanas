import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../shared.dart';

/// قصص نجاة: ناس كانت حاسة بالوحدة وعدّت، بتحكي إزاي (بعد مراجعة الإدارة)
class StoriesScreen extends StatefulWidget {
  const StoriesScreen({super.key});

  @override
  State<StoriesScreen> createState() => _StoriesScreenState();
}

class _StoriesScreenState extends State<StoriesScreen> {
  late Future<List<dynamic>> _future = _load();

  Future<List<dynamic>> _load() async => (await Api.instance.get('/stories')) as List;

  Future<void> _write() async {
    final title = TextEditingController();
    final body = TextEditingController();
    bool showName = false;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(22, 20, 22, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('احكي إزاي عدّيت 🌱', textAlign: TextAlign.center, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text('قصتك ممكن تكون الأمل لحد لسه في نص الطريق. الإدارة هتراجعها قبل ما تتنشر.',
                    textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, height: 1.5)),
                const SizedBox(height: 14),
                TextField(controller: title, maxLength: 80, decoration: const InputDecoration(hintText: 'عنوان، مثلاً: أول سنة في الغربة')),
                TextField(
                  controller: body,
                  minLines: 6,
                  maxLines: 14,
                  maxLength: 4000,
                  decoration: const InputDecoration(hintText: 'كنت حاسس بإيه؟ إيه اللي ساعدك؟ تقول إيه لحد حاسس زيك دلوقتي؟'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: showName,
                  activeColor: AppColors.primary,
                  onChanged: (v) => set(() => showName = v),
                  title: const Text('اظهر اسمي المستعار'),
                  subtitle: const Text('لو قفلته، القصة هتتنشر من غير أي اسم'),
                ),
                ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ابعتها للمراجعة')),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok != true) return;
    try {
      final r = await Api.instance.post('/stories', {'title': title.text.trim(), 'body': body.text.trim(), 'show_nickname': showName});
      if (!mounted) return;
      handleCrisis(context, r);
      showMsg(context, 'شكراً إنك شاركت 💜 هنقولك لما تتنشر');
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  void _read(Map s) => pushPage(
        context,
        Scaffold(
          appBar: AppBar(),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 40),
            children: [
              const Text('🌱', style: TextStyle(fontSize: 40)),
              const SizedBox(height: 8),
              Text('${s['title']}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, height: 1.4)),
              const SizedBox(height: 6),
              Text(s['nickname'] == null ? 'من حد عدّى' : 'بقلم ${s['nickname']}', style: TextStyle(color: AppColors.muted)),
              const SizedBox(height: 20),
              Text('${s['body']}', style: const TextStyle(fontSize: 17, height: 1.9)),
              const SizedBox(height: 30),
              SoftCard(
                color: AppColors.lavender,
                child: const Text('لو حاسس زي ما كان حاسس، افتكر: هو عدّى، وإنت كمان هتعدّي 💜',
                    style: TextStyle(height: 1.6, fontWeight: FontWeight.w700, color: Color(0xFF343044))),
              ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('قصص نجاة 🌱')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _write,
        backgroundColor: AppColors.green,
        foregroundColor: const Color(0xFF343044),
        icon: const Icon(Icons.auto_stories_outlined),
        label: const Text('احكي قصتك', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: FutureBuilder<List<dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return ErrorView(error: snap.error!, onRetry: () => setState(() => _future = _load()));
          if (!snap.hasData) return const LoadingView();
          final items = snap.data!;
          if (items.isEmpty) {
            return const EmptyState(emoji: '🌱', title: 'لسه مفيش قصص', subtitle: 'لو كنت حاسس بالوحدة وعدّيت، قصتك ممكن تنوّر طريق حد');
          }
          return RefreshIndicator(
            onRefresh: () async => setState(() => _future = _load()),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 100),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) {
                final s = items[i] as Map;
                return SoftCard(
                  color: AppColors.card,
                  onTap: () => _read(s),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${s['title']}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text('${s['body']}', maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.muted, height: 1.6)),
                    const SizedBox(height: 6),
                    const Text('اقرا القصة ←', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
                  ]),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
