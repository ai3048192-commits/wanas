import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

class QuotesScreen extends StatefulWidget {
  const QuotesScreen({super.key});

  @override
  State<QuotesScreen> createState() => _QuotesScreenState();
}

class _QuotesScreenState extends State<QuotesScreen> {
  late Future<List<dynamic>> _future = _load();

  Future<List<dynamic>> _load() async => (await Api.instance.get('/quotes')) as List;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('مقولات ونس'),
          bottom: TabBar(
            labelColor: AppColors.primary,
            unselectedLabelColor: AppColors.muted,
            indicatorColor: AppColors.primary,
            labelStyle: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
            tabs: [Tab(text: '💬 كلام يطبطب'), Tab(text: '⚠️ ٣ قرارات أوعى تاخدها')],
          ),
        ),
        body: FutureBuilder<List<dynamic>>(
          future: _future,
          builder: (context, snap) {
            if (snap.hasError) return ErrorView(error: snap.error!, onRetry: () => setState(() => _future = _load()));
            if (!snap.hasData) return const LoadingView();
            final general = snap.data!.where((q) => q['category'] != 'decisions').toList();
            final decisions = snap.data!.where((q) => q['category'] == 'decisions').toList();
            return TabBarView(children: [_quotesList(general), _decisions(decisions)]);
          },
        ),
      ),
    );
  }

  // ألوان الكروت الفاتحة، وبديلها الغامق في الوضع الليلي
  Color get _peachTint => AppColors.dark ? const Color(0xFF3A2A30) : const Color(0xFFFCE3DA);
  Color get _greenTint => AppColors.dark ? const Color(0xFF22332D) : const Color(0xFFDCEBE2);

  Widget _quotesList(List<dynamic> items) {
    final colors = [AppColors.lavender, _peachTint, _greenTint];
    return ListView.separated(
      padding: const EdgeInsets.all(20),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 14),
      itemBuilder: (context, i) => SoftCard(
        color: colors[i % colors.length],
        padding: const EdgeInsets.all(22),
        onTap: () {
          Clipboard.setData(ClipboardData(text: '${items[i]['body']}\n— ونس WANAS'));
          showMsg(context, 'اتنسخت 📋 ابعتها لحد محتاجها');
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('❝', style: TextStyle(fontSize: 30, color: AppColors.primary, height: 1)),
            Text('${items[i]['body']}', style: const TextStyle(fontSize: 19, height: 1.6, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }

  Widget _decisions(List<dynamic> items) {
    final meta = [('😠', 'وإنت متعصب', _peachTint), ('😢', 'وإنت حزين', AppColors.lavender), ('😄', 'وإنت فرحان أوي', _greenTint)];
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('٣ قرارات أوعى تاخدها',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.primary)),
        const SizedBox(height: 6),
        Text('المشاعر القوية بتتغير… لكن القرار ممكن يفضل',
            textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
        const SizedBox(height: 20),
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: SoftCard(
              color: meta[i % 3].$3,
              padding: const EdgeInsets.all(20),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: AppColors.primary,
                        child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
                      ),
                      const SizedBox(height: 8),
                      Text(meta[i % 3].$1, style: const TextStyle(fontSize: 30)),
                    ],
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('قرار ${meta[i % 3].$2}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 6),
                        Text('${items[i]['body']}', style: const TextStyle(fontSize: 15, height: 1.7)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 6),
        SoftCard(
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('🧭 القاعدة الذهبية', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              SizedBox(height: 8),
              Text(
                '• استنى 24 ساعة قبل أي قرار كبير.\n'
                '• اكتب القرار على ورقة واقراه تاني لما تهدى.\n'
                '• اسأل نفسك: هل هقبل بالقرار ده بعد أسبوع؟\n'
                '• احكي لحد تثق فيه… أو لحد في ونس 💜',
                style: TextStyle(height: 1.9, fontSize: 14.5),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
