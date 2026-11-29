import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../shared.dart';

/// مكتبة محتوى: مقالات وفيديوهات قصيرة عن الوحدة والقلق وإزاي تكوّن صحاب
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String _topic = '';
  late Future<List<dynamic>> _future = _load();

  static const topics = [('', '✨ الكل'), ('loneliness', '🫂 الوحدة'), ('anxiety', '🌀 القلق'), ('friends', '🤝 تكوين صحاب'), ('sleep', '🌙 النوم')];

  Future<List<dynamic>> _load() async => (await Api.instance.get('/content', {'topic': _topic})) as List;

  void _open(Map item) {
    final url = item['url'] as String?;
    if (item['kind'] != 'article' && url != null && url.isNotEmpty) {
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      return;
    }
    pushPage(
      context,
      Scaffold(
        appBar: AppBar(),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 40),
          children: [
            Text('${item['title']}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, height: 1.4)),
            const SizedBox(height: 6),
            Text('⏱️ ${item['minutes']} دقايق قراية', style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 18),
            Text('${item['body']}', style: const TextStyle(fontSize: 17, height: 1.9)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const kindIcon = {'article': '📄', 'video': '🎬', 'audio': '🎧'};
    return Scaffold(
      appBar: AppBar(title: const Text('مكتبة ونس')),
      body: Column(children: [
        SizedBox(
          height: 50,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            children: topics
                .map((t) => Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(t.$2),
                        selected: _topic == t.$1,
                        selectedColor: AppColors.lavender,
                        onSelected: (_) => setState(() {
                          _topic = t.$1;
                          _future = _load();
                        }),
                      ),
                    ))
                .toList(),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<dynamic>>(
            future: _future,
            builder: (context, snap) {
              if (snap.hasError) return ErrorView(error: snap.error!, onRetry: () => setState(() => _future = _load()));
              if (!snap.hasData) return const LoadingView();
              final items = snap.data!;
              if (items.isEmpty) return const EmptyState(emoji: '📚', title: 'لسه مفيش محتوى هنا');
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final it = items[i] as Map;
                  return SoftCard(
                    color: AppColors.card,
                    onTap: () => _open(it),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(kindIcon[it['kind']] ?? '📄', style: const TextStyle(fontSize: 26)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${it['title']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          Text('${it['summary']}', style: TextStyle(color: AppColors.muted, height: 1.5, fontSize: 13.5)),
                          const SizedBox(height: 4),
                          Text('⏱️ ${it['minutes']} د', style: const TextStyle(fontSize: 12, color: AppColors.primary)),
                        ]),
                      ),
                    ]),
                  );
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}
