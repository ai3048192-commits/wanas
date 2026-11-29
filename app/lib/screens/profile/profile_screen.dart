import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../features/hub_screen.dart';
import '../../widgets/common.dart';
import '../../widgets/rules_sheet.dart';
import '../doctors/bookings_screen.dart';
import '../journal/journal_screen.dart';
import '../quotes/quotes_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  List<dynamic> _moods = [];

  static const _moodEmoji = ['😢', '😔', '😐', '🙂', '😄'];

  @override
  void initState() {
    super.initState();
    _loadMoods();
  }

  Future<void> _loadMoods() async {
    try {
      final r = (await Api.instance.get('/moods')) as List;
      if (mounted) setState(() => _moods = r);
    } catch (_) {}
  }

  Future<void> _pickAvatar() async {
    try {
      final avatars = (await Api.instance.get('/meta/avatars')) as List;
      if (!mounted) return;
      final picked = await showModalBottomSheet<String>(
        context: context,
        backgroundColor: AppColors.background,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        builder: (ctx) => Padding(
          padding: const EdgeInsets.all(24),
          child: Wrap(
            spacing: 14,
            runSpacing: 14,
            alignment: WrapAlignment.center,
            children: avatars
                .map((a) => GestureDetector(
                      onTap: () => Navigator.pop(ctx, '$a'),
                      child: AvatarBubble(emoji: '$a', color: Session.instance.me?['avatar_color'] as String?, size: 60),
                    ))
                .toList(),
          ),
        ),
      );
      if (picked == null) return;
      await Api.instance.put('/me', {'avatar': picked});
      await Session.instance.refreshMe();
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  Future<void> _editReasons() async {
    try {
      final all = (await Api.instance.get('/reasons')) as List;
      final selected = ((Session.instance.me?['reasons'] as List?) ?? []).map((r) => asInt(r['id'])).toSet();
      if (!mounted) return;
      final ok = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppColors.background,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setSheet) => Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('أسبابك', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: all.map((r) {
                    final id = asInt(r['id']);
                    final sel = selected.contains(id);
                    return FilterChip(
                      selected: sel,
                      showCheckmark: false,
                      selectedColor: AppColors.primary,
                      labelStyle: TextStyle(color: sel ? Colors.white : AppColors.text),
                      label: Text('${r['icon']} ${r['title_ar']}'),
                      onSelected: (v) => setSheet(() {
                        if (v && selected.length < 5) {
                          selected.add(id);
                        } else {
                          selected.remove(id);
                        }
                      }),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
              ],
            ),
          ),
        ),
      );
      if (ok != true) return;
      await Api.instance.put('/me', {'reason_ids': selected.toList()});
      await Session.instance.refreshMe();
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  Future<void> _deleteAccount() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تمسح حسابك؟'),
        content: const Text('كل رسايلك ومحادثاتك ويومياتك هتتمسح نهائياً ومش هينفع ترجعها.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لا')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('امسح', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.instance.delete('/me');
      await JournalStore.clear(); // اليوميات على الموبايل بتتمسح كمان
      await Session.instance.logout();
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = Session.instance.me ?? {};
    final reasons = (me['reasons'] as List?) ?? [];
    const groupLabel = {'kids': 'أطفال (8-12)', 'teens': 'شباب (13-17)', 'adults': 'كبار (18-50)'};
    final last14 = _moods.length > 14 ? _moods.sublist(_moods.length - 14) : _moods;

    return Scaffold(
      appBar: AppBar(title: const Text('حسابي')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          await Session.instance.refreshMe();
          await _loadMoods();
          if (mounted) setState(() {});
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            Center(
              child: GestureDetector(
                onTap: _pickAvatar,
                child: Stack(
                  children: [
                    AvatarBubble(emoji: Session.instance.avatar, color: me['avatar_color'] as String?, size: 96),
                    const Positioned(
                      bottom: 0,
                      right: 0,
                      child: CircleAvatar(
                        radius: 15,
                        backgroundColor: AppColors.primary,
                        child: Icon(Icons.edit, size: 15, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(Session.instance.nickname,
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            Text(groupLabel[Session.instance.ageGroup] ?? '',
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
            // "شكراً إنك سمعتني": عدد الناس اللي شكروك + الشارة
            if (asInt(me['thanks_count']) > 0) ...[
              const SizedBox(height: 10),
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(color: AppColors.lavender, borderRadius: BorderRadius.circular(14)),
                  child: Text(
                    [if (me['badge'] != null) '${me['badge']}', '💜 ${me['thanks_count']} شكروك إنك سمعتهم'].join(' • '),
                    style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.text),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 22),

            // ----- Mood history -----
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('مزاجك آخر أيام', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 14),
                  if (last14.isEmpty)
                    Text('لسه مسجلتش مزاجك. سجله كل يوم من الرئيسية 💜', style: TextStyle(color: AppColors.muted))
                  else
                    SizedBox(
                      height: 110,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: last14.map((m) {
                          final v = asInt(m['mood']).clamp(1, 5).toInt();
                          return Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 2),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Text(_moodEmoji[v - 1], style: const TextStyle(fontSize: 12)),
                                  const SizedBox(height: 3),
                                  Container(
                                    height: 14.0 * v,
                                    decoration: BoxDecoration(
                                      color: Color.lerp(AppColors.peach, AppColors.primary, (v - 1) / 4),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // ----- Reasons -----
            SoftCard(
              onTap: _editReasons,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Expanded(child: Text('أسبابي (سرية)', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800))),
                      Icon(Icons.edit_outlined, size: 18, color: AppColors.primary),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: reasons
                        .map((r) => Chip(
                              label: Text('${r['icon']} ${r['title_ar']}'),
                              backgroundColor: AppColors.lavender,
                              side: BorderSide.none,
                            ))
                        .toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // ----- الوضع الليلي + تذكير الليل -----
            ListenableBuilder(
              listenable: ThemeController.instance,
              builder: (context, _) {
                final t = ThemeController.instance;
                return SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('🌙 الشكل', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: AppColors.text)),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: AppThemeChoice.values.map((c) {
                          final sel = t.choice == c;
                          return ChoiceChip(
                            selected: sel,
                            showCheckmark: false,
                            selectedColor: AppColors.primary,
                            labelStyle: TextStyle(color: sel ? Colors.white : AppColors.text, fontWeight: FontWeight.w600),
                            label: Text(ThemeController.labels[c]!),
                            onSelected: (_) => t.setChoice(c),
                          );
                        }).toList(),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: t.nightReminder,
                        activeColor: AppColors.primary,
                        title: Text('تذكير لطيف لو سهرت', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.text)),
                        subtitle: Text('بعد 12 بالليل نفكرك ترتاح', style: TextStyle(color: AppColors.muted)),
                        onChanged: t.setNightReminder,
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 14),

            // القفل، خطة الأمان، التقرير الشهري، اللهجة، ونس+، ادعي صاحبك
            const ProfileExtrasSection(),
            const SizedBox(height: 14),

            SoftCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _tile(Icons.menu_book_rounded, 'يومياتي (ليك بس)',
                      () => Navigator.push(context, MaterialPageRoute(builder: (_) => const JournalScreen()))),
                  _tile(Icons.event_note_rounded, 'مواعيدي مع الدكاترة',
                      () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyBookingsScreen()))),
                  if (Session.instance.isDoctor)
                    _tile(Icons.medical_services_outlined, 'أدوات الدكتور (مواعيدي وسعري)',
                        () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DoctorToolsScreen()))),
                  _tile(Icons.format_quote_rounded, 'مقولات ونس',
                      () => Navigator.push(context, MaterialPageRoute(builder: (_) => const QuotesScreen()))),
                  _tile(Icons.shield_outlined, 'قواعد ونس', () => _showRules(context)),
                  _tile(Icons.sos_outlined, 'أرقام المساعدة', () => showHelpSheet(context)),
                  _tile(Icons.logout_rounded, 'تسجيل خروج', () => Session.instance.logout()),
                  _tile(Icons.delete_outline_rounded, 'امسح حسابي', _deleteAccount, danger: true),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text('ونس • You are never truly alone 💜',
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontSize: 13)),
          ],
        ),
      ),
    );
  }

  Widget _tile(IconData icon, String title, VoidCallback onTap, {bool danger = false}) => ListTile(
        leading: Icon(icon, color: danger ? Colors.redAccent : AppColors.primary),
        title: Text(title,
            style: TextStyle(fontWeight: FontWeight.w600, color: danger ? Colors.redAccent : AppColors.text)),
        trailing: const Icon(Icons.chevron_left_rounded),
        onTap: onTap,
      );

  void _showRules(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(24),
          children: [
            const Text('قواعد ونس 🤍', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            ...communityRules.map((r) => ListTile(
                  leading: Text(r.$1, style: const TextStyle(fontSize: 22)),
                  title: Text(r.$2, style: const TextStyle(height: 1.5)),
                )),
          ],
        ),
      ),
    );
  }
}
