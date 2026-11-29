import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/rules_sheet.dart';
import '../chat/private_chat_screen.dart';
import 'bookings_screen.dart';

class DoctorsScreen extends StatefulWidget {
  const DoctorsScreen({super.key});

  @override
  State<DoctorsScreen> createState() => _DoctorsScreenState();
}

class _DoctorsScreenState extends State<DoctorsScreen> {
  late Future<List<dynamic>> _future = _load();

  Future<List<dynamic>> _load() async => (await Api.instance.get('/doctors')) as List;

  Future<void> _chat(int doctorId) async {
    try {
      final r = await Api.instance.post('/doctors/$doctorId/chat');
      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(builder: (_) => PrivateChatScreen(conversationId: asInt(r['conversation_id']))));
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('دكتور نفسي'),
        actions: [
          IconButton(
            tooltip: 'مواعيدي',
            icon: const Icon(Icons.event_note_rounded),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyBookingsScreen())),
          ),
        ],
      ),
      body: FutureBuilder<List<dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return ErrorView(error: snap.error!, onRetry: () => setState(() => _future = _load()));
          if (!snap.hasData) return const LoadingView();
          final docs = snap.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            children: [
              SoftCard(
                color: AppColors.green.withOpacity(.4),
                child: const Text(
                  'إنك تطلب مساعدة من متخصص ده قوة مش ضعف 💚\nالكلام هنا سري، والدكتور مش هيعرف هويتك الحقيقية.',
                  style: TextStyle(height: 1.7, fontSize: 14.5),
                ),
              ),
              const SizedBox(height: 16),
              if (docs.isEmpty)
                const EmptyState(emoji: '🩺', title: 'مفيش دكاترة متاحين دلوقتي', subtitle: 'جرب تاني بعد شوية، أو كلم خط المساعدة لو محتاج حد حالاً'),
              ...docs.map((d) {
                final available = asBool(d['available']);
                final online = asBool(d['online']);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SoftCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            AvatarBubble(emoji: '🩺', color: '#A9C7B5', size: 54, online: online),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${d['full_name']}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                                  Text('${d['specialty']}', style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if ('${d['bio'] ?? ''}'.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text('${d['bio']}', style: TextStyle(color: AppColors.muted, height: 1.6)),
                        ],
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            _chip(asInt(d['session_price']) > 0 ? '💳 ${d['session_price']} جنيه' : '💚 جلسات مجانية'),
                            _chip('⏱️ ${asInt(d['session_minutes'])} دقيقة'),
                            if (asDate(d['next_slot']) != null) _chip('📅 أقرب ميعاد: ${slotLabel(asDate(d['next_slot']))}'),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: available ? () => _chat(asInt(d['user_id'])) : null,
                                icon: const Icon(Icons.chat_bubble_outline_rounded),
                                label: Text(available ? 'محادثة' : 'مش متاح'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => showBookingSheet(context, d as Map),
                                icon: const Icon(Icons.event_available_rounded),
                                label: const Text('احجز جلسة'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => showHelpSheet(context),
                icon: const Text('🆘'),
                label: const Text('محتاج حد حالاً؟ أرقام المساعدة', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _chip(String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: AppColors.lavender, borderRadius: BorderRadius.circular(10)),
        child: Text(t, style: TextStyle(fontSize: 12.5, color: AppColors.text)),
      );
}
