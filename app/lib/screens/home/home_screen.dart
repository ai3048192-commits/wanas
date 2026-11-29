import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../features/hub_screen.dart';
import '../../widgets/challenge_card.dart';
import '../../widgets/common.dart';
import '../../widgets/rules_sheet.dart';
import '../chat/match_screen.dart';
import '../doctors/bookings_screen.dart';
import '../doctors/doctors_screen.dart';
import '../home_shell.dart';
import '../journal/journal_screen.dart';
import '../meetups/meetups_screen.dart';
import '../quotes/quotes_screen.dart';
import 'breathing_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, dynamic>? _stats;
  Map<String, dynamic>? _quote;
  final _challengeKey = GlobalKey<ChallengeCardState>();

  static const moods = [('😢', 'وحش'), ('😔', 'مش تمام'), ('😐', 'عادي'), ('🙂', 'كويس'), ('😄', 'حلو')];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _challengeKey.currentState?.reload();
    try {
      final r = await Future.wait([Api.instance.get('/home'), Api.instance.get('/quotes/daily')]);
      if (!mounted) return;
      setState(() {
        _stats = Map<String, dynamic>.from(r[0] as Map);
        _quote = r[1] == null ? null : Map<String, dynamic>.from(r[1] as Map);
      });
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  Future<void> _setMood(int mood) async {
    setState(() => _stats = {...?_stats, 'today_mood': mood});
    try {
      await Api.instance.post('/moods', {'mood': mood});
      if (!mounted) return;
      if (mood <= 2) {
        showMsg(context, 'معلش… إنت مش لوحدك. جرب تكلم حد دلوقتي 💜');
      } else {
        showMsg(context, 'حلو إننا نعرف 💜');
      }
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'صباح الخير';
    if (h < 18) return 'نهارك سعيد';
    return 'مساء النور';
  }

  @override
  Widget build(BuildContext context) {
    final s = Session.instance;
    final todayMood = _stats?['today_mood'];

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              // ----- Header -----
              Row(
                children: [
                  AvatarBubble(emoji: s.avatar, color: s.me?['avatar_color'] as String?, size: 50),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$_greeting 👋', style: TextStyle(color: AppColors.muted, fontSize: 14)),
                        Text(s.nickname,
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                            overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    style: IconButton.styleFrom(backgroundColor: AppColors.peach.withOpacity(.25)),
                    tooltip: 'محتاج مساعدة فوراً',
                    onPressed: () => showHelpSheet(context),
                    icon: const Text('🆘', style: TextStyle(fontSize: 20)),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // ----- Daily quote -----
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.primary, Color(0xFF8574C9)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [BoxShadow(color: AppColors.primary.withOpacity(.3), blurRadius: 18, offset: const Offset(0, 8))],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('✨ مقولة النهارده', style: TextStyle(color: Colors.white70, fontSize: 13.5)),
                    const SizedBox(height: 10),
                    Text(
                      (_quote?['body'] as String?) ?? 'الوحدة مش عيب… العيب إنك تفضل لوحدك.',
                      style: const TextStyle(color: Colors.white, fontSize: 21, height: 1.55, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton(
                        style: TextButton.styleFrom(foregroundColor: Colors.white),
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const QuotesScreen())),
                        child: const Text('كل المقولات ←', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // ----- Mood -----
              SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(todayMood == null ? 'حاسس بإيه النهارده؟' : 'شكراً إنك شاركتنا مزاجك 💜',
                        style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: List.generate(moods.length, (i) {
                        final selected = asInt(todayMood) == i + 1;
                        return GestureDetector(
                          onTap: () => _setMood(i + 1),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                            decoration: BoxDecoration(
                              color: selected ? AppColors.lavender : Colors.transparent,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              children: [
                                Text(moods[i].$1, style: TextStyle(fontSize: selected ? 34 : 28)),
                                const SizedBox(height: 4),
                                Text(moods[i].$2, style: TextStyle(fontSize: 12, color: AppColors.muted)),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // ----- تحدي النهارده -----
              ChallengeCard(key: _challengeKey),
              const SizedBox(height: 20),

              // ----- ساعة ونس + رسايل وصلت + "أنا كمان" + التقرير الشهري -----
              const HomeExtras(),

              // ----- Main CTA: find someone (مش للأطفال: مفيش رسايل خاصة ليهم) -----
              if (!s.isKid) Material(
                color: AppColors.peach,
                borderRadius: BorderRadius.circular(26),
                child: InkWell(
                  borderRadius: BorderRadius.circular(26),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MatchScreen())),
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('دوّرلي على حد يونسني',
                                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.ink)),
                              SizedBox(height: 6),
                              Text('هنوصلك بحد حاسس بنفس إحساسك… من غير ما حد يعرف التاني',
                                  style: TextStyle(fontSize: 14, height: 1.5, color: AppColors.ink)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          width: 58,
                          height: 58,
                          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                          child: const Icon(Icons.favorite_rounded, color: AppColors.primary, size: 30),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (!s.isKid) const SizedBox(height: 14),

              // ----- Stats -----
              Row(
                children: [
                  Expanded(child: _stat('🟢', '${_stats?['online_now'] ?? '—'}', 'موجودين دلوقتي')),
                  const SizedBox(width: 12),
                  Expanded(child: _stat('🤝', '${_stats?['similar_people'] ?? '—'}', 'حاسين زيك')),
                ],
              ),
              const SizedBox(height: 22),

              const Text('ونس معاك', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.35,
                children: [
                  _tile('👥', 'الدواير', 'اتكلم مع ناس زيك', AppColors.lavender, () => HomeShell.goTo(context, 1)),
                  _tile('🩺', 'دكتور نفسي', 'كلم متخصص', AppColors.green.withOpacity(.45),
                      () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DoctorsScreen()))),
                  _tile('🌬️', 'اهدى شوية', 'تمرين تنفس', AppColors.peach.withOpacity(.35),
                      () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BreathingScreen()))),
                  _tile('📔', 'يومياتي', 'اكتب لنفسك بس', AppColors.green.withOpacity(AppColors.dark ? .22 : .3),
                      () => Navigator.push(context, MaterialPageRoute(builder: (_) => const JournalScreen()))),
                  if (s.isKid)
                    _tile('✨', 'مقولات', 'كلام يطبطب عليك', AppColors.peach.withOpacity(AppColors.dark ? .18 : .22),
                        () => Navigator.push(context, MaterialPageRoute(builder: (_) => const QuotesScreen())))
                  else
                    _tile('📍', 'خروجات', 'اتفقوا تتقابلوا', AppColors.peach.withOpacity(AppColors.dark ? .18 : .22),
                        () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MeetupsScreen()))),
                  _tile('📅', 'مواعيدي', 'جلساتك مع الدكاترة', AppColors.lavender,
                      () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyBookingsScreen()))),
                ],
              ),
              if (asInt(_stats?['unread']) > 0) ...[
                const SizedBox(height: 16),
                SoftCard(
                  color: AppColors.lavender,
                  onTap: () => HomeShell.goTo(context, 2),
                  child: Row(
                    children: [
                      const Text('💌', style: TextStyle(fontSize: 24)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text('عندك ${_stats!['unread']} رسالة جديدة',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
                      ),
                      const Icon(Icons.arrow_back_ios_new_rounded, size: 16),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(String icon, String value, String label) => SoftCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Text(icon, style: const TextStyle(fontSize: 20)),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.primary)),
                Text(label, style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
              ],
            ),
          ],
        ),
      );

  Widget _tile(String icon, String title, String sub, Color color, VoidCallback onTap) => SoftCard(
        color: color,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(icon, style: const TextStyle(fontSize: 28)),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                Text(sub, style: TextStyle(fontSize: 12.5, color: AppColors.text)),
              ],
            ),
          ],
        ),
      );
}
