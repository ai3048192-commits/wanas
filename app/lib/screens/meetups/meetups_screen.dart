import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'create_meetup_screen.dart';

class MeetupsScreen extends StatefulWidget {
  const MeetupsScreen({super.key});

  @override
  State<MeetupsScreen> createState() => _MeetupsScreenState();
}

class _MeetupsScreenState extends State<MeetupsScreen> {
  late Future<List<dynamic>> _future = _load();

  Future<List<dynamic>> _load() async => (await Api.instance.get('/meetups')) as List;

  Future<void> _refresh() async {
    final f = _load();
    setState(() => _future = f);
    await f;
  }

  Future<void> _toggleJoin(Map m) async {
    final joined = asBool(m['joined']);
    try {
      if (joined) {
        await Api.instance.delete('/meetups/${m['id']}/join');
      } else {
        await Api.instance.post('/meetups/${m['id']}/join');
        if (mounted) showMsg(context, 'انضميت 🎉 افتكر: قابلوا بعض في مكان عام');
      }
      await _refresh();
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final adult = Session.instance.isAdult;
    return Scaffold(
      appBar: AppBar(title: const Text('خروجات')),
      floatingActionButton: adult
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_location_alt_rounded),
              label: const Text('اعمل خروجة', style: TextStyle(fontWeight: FontWeight.w800)),
              onPressed: () async {
                final created = await Navigator.push<bool>(
                    context, MaterialPageRoute(builder: (_) => const CreateMeetupScreen()));
                if (created == true) _refresh();
              },
            )
          : null,
      body: !adult
          ? const EmptyState(
              emoji: '🛡️',
              title: 'الخروجات للكبار بس',
              subtitle: 'عشان أمانك، الخروجات متاحة من سن 18.\nلكن تقدر تتكلم مع ناس في سنك في الدواير والرسايل 💜',
            )
          : FutureBuilder<List<dynamic>>(
              future: _future,
              builder: (context, snap) {
                if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _refresh);
                if (!snap.hasData) return const LoadingView();
                final items = snap.data!;
                return RefreshIndicator(
                  onRefresh: _refresh,
                  color: AppColors.primary,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
                    children: [
                      SoftCard(
                        color: AppColors.peach.withOpacity(.3),
                        child: const Text(
                          '☕ اتفقوا تخرجوا سوا: قهوة، تمشية، جيم، مكتبة…\n🛡️ دايماً في مكان عام، وبلّغ حد من أهلك أو صحابك إنت رايح فين.',
                          style: TextStyle(height: 1.7, fontSize: 14),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (items.isEmpty)
                        const EmptyState(emoji: '📍', title: 'مفيش خروجات قريبة', subtitle: 'اعمل أول خروجة واعزم الناس'),
                      ...items.map((m) => Padding(padding: const EdgeInsets.only(bottom: 12), child: _card(m as Map))),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Widget _card(Map m) {
    final date = asDate(m['meet_at']);
    final count = asInt(m['members_count']);
    final max = asInt(m['max_people']);
    final joined = asBool(m['joined']);
    final mine = asInt(m['creator_id']) == Session.instance.userId;
    final full = count >= max && !joined;

    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 56,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(color: AppColors.lavender, borderRadius: BorderRadius.circular(14)),
                child: Column(
                  children: [
                    Text(date == null ? '' : '${date.day}',
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.primary)),
                    Text(date == null ? '' : DateFormat.MMM('ar').format(date), style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${m['title']}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text('📍 ${m['place']} — ${m['city']}', style: TextStyle(color: AppColors.muted, fontSize: 13.5)),
                    Text('🕐 ${date == null ? '' : DateFormat.EEEE('ar').format(date)} ${hhmm(date)}',
                        style: TextStyle(color: AppColors.muted, fontSize: 13.5)),
                  ],
                ),
              ),
            ],
          ),
          if ('${m['description'] ?? ''}'.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('${m['description']}', style: const TextStyle(height: 1.6)),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Text('${m['creator_avatar']} ${m['creator_nickname']}', style: TextStyle(fontSize: 13, color: AppColors.muted)),
              const Spacer(),
              Text('👥 $count / $max', style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: max == 0 ? 0 : count / max,
              minHeight: 6,
              color: AppColors.green,
              backgroundColor: AppColors.background,
            ),
          ),
          if (!mine) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: joined
                  ? OutlinedButton(onPressed: () => _toggleJoin(m), child: const Text('إلغاء الانضمام'))
                  : ElevatedButton(onPressed: full ? null : () => _toggleJoin(m), child: Text(full ? 'العدد اكتمل' : 'أنا جاي 🙋')),
            ),
          ],
        ],
      ),
    );
  }
}
