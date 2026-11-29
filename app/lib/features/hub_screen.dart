import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/config.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../screens/meetups/meetups_screen.dart';
import '../screens/rooms/room_chat_screen.dart';
import '../widgets/common.dart';
import 'growth/growth_screens.dart';
import 'growth/share_card.dart';
import 'safety/app_lock.dart';
import 'safety/trusted_screens.dart';
import 'shared.dart';
import 'together/letters_screens.dart';
import 'together/metoo_screen.dart';
import 'together/stories_screen.dart';
import 'together/weekly_challenge_screen.dart';
import 'wellbeing/assessment_screen.dart';
import 'wellbeing/calm_screen.dart';
import 'wellbeing/library_screen.dart';
import 'wellbeing/monthly_report_screen.dart';
import 'wellbeing/safety_plan_screen.dart';

/// "اكتشف": كل مميزات ونس متنظمة في 4 أقسام
class HubScreen extends StatefulWidget {
  const HubScreen({super.key});

  @override
  State<HubScreen> createState() => _HubScreenState();
}

class _HubScreenState extends State<HubScreen> {
  @override
  void initState() {
    super.initState();
    Prefs2.instance.addListener(_changed);
    Prefs2.instance.refresh();
  }

  @override
  void dispose() {
    Prefs2.instance.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = Session.instance;
    final p = Prefs2.instance;
    final isStaff = const ['admin', 'moderator'].contains(s.me?['role']);
    final newcomer = asBool(p.cooldown['active']) || _isNew(p.data['created_at']);
    return Scaffold(
      appBar: AppBar(title: const Text('اكتشف ونس')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: p.refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 30),
          children: [
            // ---------------- 1) مش لوحدك ----------------
            const SectionTitle('🤍 مش لوحدك', subtitle: 'حاجات تحسسك إن في ناس حاسة زيك'),
            const WanasHourCard(),
            const SizedBox(height: 10),
            _grid([
              _Tile('🤍', 'أنا كمان', 'قول إحساسك من غير اسم', AppColors.lavender, () => pushPage(context, const MeTooScreen())),
              _Tile('💌', 'رسالة لحد غريب', 'كلمة حلوة لحد يومه وحش', const Color(0xFFFCE9D9), () => pushPage(context, const KindLettersScreen())),
              _Tile('🕊️', 'رسالة لنفسك', 'افتحها بعد شهر', const Color(0xFFDCEBE2), () => pushPage(context, const FutureLettersScreen())),
              _Tile('🌱', 'قصص نجاة', 'ناس كانت زيك وعدّت', const Color(0xFFE6F0E9), () => pushPage(context, const StoriesScreen())),
              _Tile('📸', 'تحدي الأسبوع', 'الكل بيشارك', const Color(0xFFFBE3D9), () => pushPage(context, const WeeklyChallengeScreen())),
              if (s.isAdult) _Tile('📍', 'خروجات', 'اتفقوا تتقابلوا', const Color(0xFFFCE9D9), () => pushPage(context, const MeetupsScreen())),
            ]),

            // ---------------- 2) دعم نفسي أعمق ----------------
            const SectionTitle('🌿 دعم نفسي أعمق'),
            _grid([
              _Tile('🧭', 'اعرف نفسك', 'مقياس الوحدة والقلق', AppColors.lavender, () => pushPage(context, const AssessmentsScreen())),
              _Tile('📚', 'مكتبة ونس', 'مقالات وفيديوهات قصيرة', const Color(0xFFDCEBE2), () => pushPage(context, const LibraryScreen())),
              _Tile('🌧️', 'أصوات هادية', 'مطر وبحر وتأملات للنوم', const Color(0xFFE3E0F3), () => pushPage(context, const CalmScreen())),
              _Tile('🛟', 'خطة الأمان', 'محفوظة عندك بس', const Color(0xFFFCE3DA), () => pushPage(context, const SafetyPlanScreen())),
              _Tile('📊', 'تقريرك الشهري', 'شوف عدّيت قد إيه', const Color(0xFFFCE9D9), () => pushPage(context, const MonthlyReportScreen())),
            ]),

            // ---------------- 3) أمان وثقة ----------------
            const SectionTitle('🛡️ أمان وثقة'),
            const NightWatchCard(),
            const SizedBox(height: 10),
            _grid([
              if (!s.isKid)
                p.isTrusted
                    ? _Tile('🎧', 'ناس محتاجاك', 'إنت ونيس موثوق', AppColors.lavender, () => pushPage(context, const TrustedListenerScreen()))
                    : newcomer
                        ? _Tile('🎧', 'اطلب ونيس موثوق', 'حد متدرب يسمعك', AppColors.lavender, () => pushPage(context, const RequestListenerScreen()))
                        : _Tile('🎧', 'بقى ونيس موثوق', 'ساعد الناس الجديدة', AppColors.lavender, () => pushPage(context, const TrustedListenerScreen())),
              _Tile('🔒', 'القفل والهروب', 'PIN وبصمة وآلة حاسبة', const Color(0xFFE3E0F3), () => pushPage(context, const PrivacySettingsScreen())),
            ]),
            if (!s.isKid && !p.isTrusted && newcomer)
              TextButton(
                onPressed: () => pushPage(context, const TrustedListenerScreen()),
                child: const Text('عايز تبقى ونيس موثوق بعدين؟ اعرف الشروط'),
              ),

            // ---------------- 4) انتشار واستمرارية ----------------
            const SectionTitle('🌱 ونس بيكبر بيك'),
            _grid([
              _Tile('💌', 'ادعي صاحبك', 'من غير ما تكشف نفسك', const Color(0xFFFCE9D9), () => inviteFriend(context)),
              _Tile('🤝', 'شركاء ونس', 'جمعيات وخصومات', const Color(0xFFDCEBE2), () => pushPage(context, const PartnersScreen())),
              _Tile('✨', p.isPlus ? 'ونس+ ✓' : 'ونس+', 'أفاتارات وجلسات وتبرع', AppColors.lavender, () => pushPage(context, const PlusScreen())),
              _Tile('🗣️', 'لهجتك', dialectLabels[p.dialect] ?? '', const Color(0xFFE3E0F3), () => pickDialect(context)),
            ]),

            if (isStaff) ...[
              const SectionTitle('🛠️ للإدارة'),
              SoftCard(
                color: AppColors.card,
                // لوحة الإدارة بقت موقع بس — بتفتح في المتصفح
                onTap: () => launchUrl(Uri.parse('${AppConfig.apiBase}/admin/'), mode: LaunchMode.externalApplication),
                child: const Row(children: [
                  Text('🖥️', style: TextStyle(fontSize: 24)),
                  SizedBox(width: 12),
                  Expanded(child: Text('لوحة التحكم (الموقع)', style: TextStyle(fontWeight: FontWeight.w800))),
                  Icon(Icons.open_in_new_rounded),
                ]),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool _isNew(dynamic createdAt) {
    final d = asDate(createdAt);
    return d != null && DateTime.now().difference(d).inDays < 14;
  }

  Widget _grid(List<_Tile> tiles) => GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.45,
        children: tiles
            .map((t) => SoftCard(
                  color: t.color,
                  onTap: t.onTap,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(t.icon, style: const TextStyle(fontSize: 26)),
                      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(t.title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: Color(0xFF343044))),
                        Text(t.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Color(0xFF343044))),
                      ]),
                    ],
                  ),
                ))
            .toList(),
      );
}

class _Tile {
  final String icon, title, sub;
  final Color color;
  final VoidCallback onTap;
  const _Tile(this.icon, this.title, this.sub, this.color, this.onTap);
}

// =====================================================================
//  "ساعة ونس": ميعاد ثابت كل يوم، والكل يدخل يتكلم في نفس الوقت
// =====================================================================
class WanasHourCard extends StatefulWidget {
  final Map? initial;
  const WanasHourCard({super.key, this.initial});

  @override
  State<WanasHourCard> createState() => _WanasHourCardState();
}

class _WanasHourCardState extends State<WanasHourCard> {
  Map? _h;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _h = widget.initial;
    if (_h == null) _load();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(WanasHourCard old) {
    super.didUpdateWidget(old);
    if (widget.initial != null) _h = widget.initial;
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Api.instance.get('/wanas-hour');
      if (mounted) setState(() => _h = r as Map);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final h = _h;
    if (h == null) return const SizedBox();
    final start = asDate(h['starts_at']);
    final end = asDate(h['ends_at']);
    final now = DateTime.now();
    final open = start != null && end != null && now.isAfter(start) && now.isBefore(end);
    String sub;
    if (open) {
      sub = '🟢 مفتوحة دلوقتي${asInt(h['active_now']) > 0 ? ' • ${h['active_now']} بيتكلموا' : ''} • لحد ${hhmm(end)}';
    } else if (start != null) {
      final left = start.difference(now);
      sub = left.inHours >= 1 ? 'بتبدأ الساعة ${hhmm(start)} • فاضل ${left.inHours} ساعة' : 'بتبدأ كمان ${left.inMinutes + 1} دقيقة ⏳';
    } else {
      sub = '';
    }
    return Material(
      color: open ? AppColors.primary : const Color(0xFF2B2550),
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: h['room_id'] == null
            ? null
            : () async {
                if (end != null && now.isAfter(end)) await _load();
                if (!context.mounted) return;
                if (!open) {
                  showMsg(context, 'ساعة ونس بتفتح كل يوم الساعة ${h['label']} 🕙 تقدر تقرا اللي اتقال وتستنانا');
                }
                pushPage(context, RoomChatScreen(roomId: asInt(h['room_id']), title: '${h['title']}'));
              },
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(children: [
            const Text('🕙', style: TextStyle(fontSize: 32)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('ساعة ونس', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 13)),
              ]),
            ),
            if (open)
              const Chip(label: Text('ادخل'), backgroundColor: Colors.white, side: BorderSide.none)
            else
              const Icon(Icons.chevron_left_rounded, color: Colors.white70),
          ]),
        ),
      ),
    );
  }
}

// =====================================================================
//  كروت للرئيسية: ساعة ونس، رسايل وصلت، "أنا كمان"، التقرير الشهري، فترة التهدئة
// =====================================================================
class HomeExtras extends StatefulWidget {
  const HomeExtras({super.key});

  @override
  State<HomeExtras> createState() => HomeExtrasState();
}

class HomeExtrasState extends State<HomeExtras> {
  Map? _x;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final r = await Api.instance.get('/home/extras');
      if (mounted) setState(() => _x = r as Map);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final x = _x;
    if (x == null) return const SizedBox();
    final cards = <Widget>[
      WanasHourCard(initial: x['wanas_hour'] as Map?),
      if (asInt(x['letters_arrived']) > 0)
        _banner('🕊️', 'وصلتلك رسالة من نفسك!', 'كتبتها من فترة… افتحها وشوف عدّيت قد إيه',
            () => pushPage(context, const FutureLettersScreen()).then((_) => reload())),
      if (asInt(x['kind_unread']) > 0)
        _banner('💌', 'حد غريب كتبلك رسالة', 'كلمة حلوة من حد بيفكر فيك النهارده',
            () => pushPage(context, const KindLettersScreen()).then((_) => reload())),
      if (asInt(x['metoo_today']) > 0)
        _banner('🤍', '${x['metoo_today']} شخص قالوا "أنا كمان"', 'على كلامك النهارده. إنت مش لوحدك',
            () => pushPage(context, const MeTooScreen())),
      if (asBool((x['cooldown'] as Map?)?['active']) && !Session.instance.isKid)
        _banner('🌱', 'أهلاً بيك في ونس', 'اتكلم في الدواير الأول، أو اطلب ونيس موثوق يسمعك دلوقتي',
            () => pushPage(context, const RequestListenerScreen())),
      if (asBool((x['night'] as Map?)?['is_night'])) const NightWatchCard(),
      if (asBool(x['show_monthly']))
        _banner('📊', 'تقرير الشهر اللي فات جاهز', 'شوف اتكلمت مع كام حد ومزاجك اتغير إزاي',
            () => pushPage(context, const MonthlyReportScreen())),
    ];
    return Column(children: [
      for (final c in cards) Padding(padding: const EdgeInsets.only(bottom: 12), child: c),
    ]);
  }

  Widget _banner(String icon, String title, String sub, VoidCallback onTap) => SoftCard(
        color: AppColors.lavender,
        onTap: onTap,
        child: Row(children: [
          Text(icon, style: const TextStyle(fontSize: 26)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: Color(0xFF343044))),
              Text(sub, style: const TextStyle(fontSize: 12.5, color: Color(0xFF343044))),
            ]),
          ),
          const Icon(Icons.chevron_left_rounded, color: Color(0xFF343044)),
        ]),
      );
}

/// بلوك إعدادات يتحط في صفحة "حسابي"
class ProfileExtrasSection extends StatelessWidget {
  const ProfileExtrasSection({super.key});

  @override
  Widget build(BuildContext context) {
    Widget tile(IconData icon, String title, VoidCallback onTap) => ListTile(
          leading: Icon(icon, color: AppColors.primary),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          trailing: const Icon(Icons.chevron_left_rounded),
          onTap: onTap,
        );
    return SoftCard(
      color: AppColors.card,
      padding: EdgeInsets.zero,
      child: Column(children: [
        tile(Icons.lock_outline_rounded, 'القفل وزر الهروب', () => pushPage(context, const PrivacySettingsScreen())),
        tile(Icons.health_and_safety_outlined, 'خطة الأمان بتاعتي', () => pushPage(context, const SafetyPlanScreen())),
        tile(Icons.insights_rounded, 'تقريري الشهري', () => pushPage(context, const MonthlyReportScreen())),
        tile(Icons.translate_rounded, 'لهجتي / لغتي', () => pickDialect(context)),
        tile(Icons.auto_awesome_rounded, 'ونس+', () => pushPage(context, const PlusScreen())),
        tile(Icons.share_rounded, 'ادعي صاحبك', () => inviteFriend(context)),
      ]),
    );
  }
}
