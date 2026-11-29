import 'package:flutter/material.dart';

import '../core/theme.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fade = CurvedAnimation(parent: _c, curve: Curves.easeOut);
    return Scaffold(
      body: Center(
        child: FadeTransition(
          opacity: fade,
          child: ScaleTransition(
            scale: Tween(begin: .85, end: 1.0).animate(fade),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset('assets/images/logo_symbol.png', width: 170),
                const SizedBox(height: 18),
                const Text('ونس',
                    style: TextStyle(fontSize: 40, fontWeight: FontWeight.w800, color: AppColors.primary)),
                const SizedBox(height: 4),
                const Text('WANAS',
                    style: TextStyle(
                        fontSize: 16, letterSpacing: 6, fontWeight: FontWeight.w700, color: AppColors.primary)),
                const SizedBox(height: 12),
                Text('إنت عمرك ما هتكون لوحدك',
                    style: TextStyle(fontSize: 15, color: AppColors.muted)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
