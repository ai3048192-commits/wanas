import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'login_screen.dart';
import 'register_screen.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  children: [
              const Spacer(),
              Image.asset('assets/images/logo_mark.png', width: 230),
              const SizedBox(height: 28),
              Text(
                'الوحدة مش عيب…\nالعيب إنك تفضل لوحدك',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 26, height: 1.5, fontWeight: FontWeight.w800, color: AppColors.text),
              ),
              const SizedBox(height: 14),
              Text(
                'ونس بيجمعك بناس حاسة باللي انت حاسس بيه،\nتتكلموا براحتكم ومن غير ما حد يعرف التاني.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15.5, height: 1.7, color: AppColors.muted),
              ),
              const Spacer(),
              _Feature(icon: '🎭', text: 'هويتك مخفية — اسم مستعار بس'),
              _Feature(icon: '🤝', text: 'ناس عندها نفس أسبابك'),
              _Feature(icon: '🩺', text: 'دكاترة نفسيين لو محتاج'),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen())),
                child: const Text('يلا نبدأ'),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen())),
                child: const Text('عندي حساب بالفعل', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  final String icon;
  final String text;
  const _Feature({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.lavender, borderRadius: BorderRadius.circular(12)),
              child: Text(icon, style: const TextStyle(fontSize: 18)),
            ),
            const SizedBox(width: 12),
            Text(text, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
          ],
        ),
      );
}
