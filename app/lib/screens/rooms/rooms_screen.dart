import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'room_chat_screen.dart';

class RoomsScreen extends StatefulWidget {
  const RoomsScreen({super.key});

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
  late Future<List<dynamic>> _future = _load();

  Future<List<dynamic>> _load() async => (await Api.instance.get('/rooms')) as List;

  Future<void> _refresh() async {
    final f = _load();
    setState(() => _future = f);
    await f;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الدواير')),
      body: FutureBuilder<List<dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _refresh);
          if (!snap.hasData) return const LoadingView();
          // دايرة "ساعة ونس" بتظهر في الرئيسية و"اكتشف" بس، في ميعادها
          final rooms = snap.data!.where((r) => r['kind'] != 'hour').toList();
          return RefreshIndicator(
            onRefresh: _refresh,
            color: AppColors.primary,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              itemCount: rooms.length + 1,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Padding(
                    padding: EdgeInsets.only(bottom: 4),
                    child: Text('كل دايرة فيها ناس عدّت بنفس اللي انت فيه. ادخل واتكلم أو حتى اسمع بس 🤍',
                        style: TextStyle(color: AppColors.muted, height: 1.6)),
                  );
                }
                final r = rooms[i - 1];
                final mine = asBool(r['is_mine']);
                final active = asInt(r['active_today']);
                return SoftCard(
                  color: mine ? AppColors.lavender : AppColors.card,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => RoomChatScreen(roomId: asInt(r['id']), title: '${r['title']}')),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: mine ? AppColors.card : AppColors.background,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Text('${r['icon'] ?? '💬'}', style: const TextStyle(fontSize: 26)),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${r['title']}'.replaceFirst('${r['icon']} ', ''),
                                style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 4),
                            Text(
                              active > 0 ? '$active شخص اتكلموا النهارده' : 'كن أول واحد يكسر الصمت',
                              style: TextStyle(color: AppColors.muted, fontSize: 13),
                            ),
                            // دواير الأطفال: فيها مشرف، وبتتقفل لو مفيش مشرف موجود
                            if (r['age_group'] == 'kids') ...[
                              const SizedBox(height: 3),
                              Text(
                                [
                                  if (Session.instance.isStaff && !Session.instance.isKid) '🧸 دايرة أطفال',
                                  asBool(r['locked'])
                                      ? '🔒 مقفولة لحد ما المشرف يرجع'
                                      : asBool(r['moderator_online'])
                                          ? '🛡️ المشرف موجود'
                                          : '🛡️ في مشرف بيتابع',
                                ].join(' • '),
                                style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: asBool(r['locked']) ? AppColors.muted : AppColors.primary),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (mine)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(10)),
                          child: const Text('ليك', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
