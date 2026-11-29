import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../home/breathing_screen.dart';
import '../journal/journal_screen.dart';
import '../quotes/quotes_screen.dart';

/// الأطفال (8-12): قبل ما يكلموا حد لازم ولي الأمر يفتح اللينك ويوافق.
/// لحد ما ده يحصل، يقدر يستخدم الحاجات اللي لنفسه بس (يومياته، التنفس، المقولات).
class ParentConsentScreen extends StatefulWidget {
  const ParentConsentScreen({super.key});

  @override
  State<ParentConsentScreen> createState() => _ParentConsentScreenState();
}

class _ParentConsentScreenState extends State<ParentConsentScreen> {
  bool _checking = false;

  Future<void> _check() async {
    setState(() => _checking = true);
    try {
      await Session.instance.refreshMe();
      if (!mounted) return;
      if (Session.instance.needsParentConsent) {
        showMsg(context, 'لسه ولي أمرك موافقش. خليه يفتح اللينك 💜');
      }
    } catch (e) {
      if (mounted) showMsg(context, e);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = Session.instance.me ?? {};
    final url = '${me['consent_url'] ?? ''}';
    final code = '${me['consent_code'] ?? ''}';

    return Scaffold(
      appBar: AppBar(
        title: const Text('خطوة أخيرة 🧸'),
        actions: [
          IconButton(
            tooltip: 'تسجيل خروج',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => Session.instance.logout(),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _check,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Text('👨‍👩‍👧', textAlign: TextAlign.center, style: TextStyle(fontSize: 64)),
            const SizedBox(height: 12),
            Text('محتاجين موافقة بابا أو ماما',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.text)),
            const SizedBox(height: 8),
            Text(
              'عشان أمانك، قبل ما تتكلم مع حد في ونس لازم ولي أمرك يعرف ويوافق. ورّيه الشاشة دي وخليه يفتح اللينك ده من موبايله:',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, height: 1.7),
            ),
            const SizedBox(height: 18),
            SoftCard(
              color: AppColors.lavender,
              onTap: () {
                Clipboard.setData(ClipboardData(text: url));
                showMsg(context, 'اتنسخ اللينك 📋');
              },
              child: Column(
                children: [
                  SelectableText(url,
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.primary)),
                  const SizedBox(height: 8),
                  Text('كود: $code  •  دوس عشان تنسخ', style: TextStyle(fontSize: 13, color: AppColors.muted)),
                ],
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _checking ? null : _check,
              child: _checking
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : const Text('ولي أمري وافق ✅'),
            ),
            const SizedBox(height: 28),
            Text('لحد ما يوافق، تقدر:', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.text)),
            const SizedBox(height: 10),
            _tile('📔', 'تكتب في يومياتك', () => const JournalScreen()),
            _tile('🌬️', 'تعمل تمرين تنفس', () => const BreathingScreen()),
            _tile('✨', 'تقرا مقولات حلوة', () => const QuotesScreen()),
          ],
        ),
      ),
    );
  }

  Widget _tile(String icon, String title, Widget Function() page) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: SoftCard(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page())),
          child: Row(
            children: [
              Text(icon, style: const TextStyle(fontSize: 24)),
              const SizedBox(width: 12),
              Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5))),
              const Icon(Icons.chevron_left_rounded),
            ],
          ),
        ),
      );
}
