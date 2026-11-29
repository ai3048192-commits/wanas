import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme.dart';
import '../screens/home/breathing_screen.dart';
import 'rules_sheet.dart';

/// تذكير لطيف لما المستخدم يكون فاتح التطبيق متأخر (من 12 بالليل لـ 5 الصبح).
/// بيظهر مرة واحدة في الليلة، ويتقفل من "حسابي".
class NightReminder extends StatefulWidget {
  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;
  final bool enabled;

  const NightReminder({super.key, required this.child, required this.navigatorKey, required this.enabled});

  static bool isSleepTime([DateTime? now]) {
    final h = (now ?? DateTime.now()).hour;
    return h < 5;
  }

  @override
  State<NightReminder> createState() => _NightReminderState();
}

class _NightReminderState extends State<NightReminder> with WidgetsBindingObserver {
  static const _key = 'wanas_night_reminder_shown';
  Timer? _timer;
  bool _showing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(minutes: 10), (_) => _check());
    Future.delayed(const Duration(seconds: 4), _check);
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) Future.delayed(const Duration(seconds: 2), _check);
  }

  Future<void> _check() async {
    if (!mounted || !widget.enabled || _showing || !NightReminder.isSleepTime()) return;
    final prefs = await SharedPreferences.getInstance();
    // "الليلة" = تاريخ اليوم اللي بدأ فيه السهر
    final night = DateTime.now().subtract(const Duration(hours: 6));
    final tag = '${night.year}-${night.month}-${night.day}';
    if (prefs.getString(_key) == tag) return;
    final ctx = widget.navigatorKey.currentContext;
    if (ctx == null || !ctx.mounted) return;
    await prefs.setString(_key, tag);
    _showing = true;
    await showModalBottomSheet(
      context: ctx,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('🌙', textAlign: TextAlign.center, style: TextStyle(fontSize: 44)),
              const SizedBox(height: 8),
              Text('الوقت اتأخر شوية…',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: AppColors.text)),
              const SizedBox(height: 8),
              Text(
                'السهر بيخلّي التفكير أتقل والإحساس بالوحدة أكبر. جسمك يستاهل يرتاح 💜\nلو مش عارف تنام، جرب تمرين التنفس، أو كلم حد لو محتاج.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, height: 1.7),
              ),
              const SizedBox(height: 18),
              ElevatedButton(
                onPressed: () => Navigator.pop(sheet),
                child: const Text('تمام، هنام دلوقتي 😴'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () {
                  Navigator.pop(sheet);
                  Navigator.push(ctx, MaterialPageRoute(builder: (_) => const BreathingScreen()));
                },
                child: const Text('🌬️ تمرين تنفس يهديني'),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(sheet);
                  showHelpSheet(ctx);
                },
                child: const Text('محتاج حد أكلمه دلوقتي'),
              ),
            ],
          ),
        ),
      ),
    );
    _showing = false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
