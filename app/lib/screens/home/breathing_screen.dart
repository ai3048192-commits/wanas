import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// تمرين تنفس 4-4-4: شهيق، اكتم، زفير
class BreathingScreen extends StatefulWidget {
  const BreathingScreen({super.key});

  @override
  State<BreathingScreen> createState() => _BreathingScreenState();
}

class _BreathingScreenState extends State<BreathingScreen> {
  static const _phases = [('خد نفس من مناخيرك', 1.0), ('اكتم نفسك', 1.0), ('طلّع نفسك بهدوء', 0.55)];
  int _phase = 2;
  int _seconds = 4;
  int _cycles = 0;
  Timer? _timer;
  bool _running = false;

  void _toggle() {
    if (_running) {
      _timer?.cancel();
      setState(() => _running = false);
      return;
    }
    setState(() {
      _running = true;
      _phase = 0;
      _seconds = 4;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() {
        _seconds--;
        if (_seconds == 0) {
          _phase = (_phase + 1) % 3;
          _seconds = 4;
          if (_phase == 0) _cycles++;
        }
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = _running ? _phases[_phase].$2 : 0.55;
    return Scaffold(
      appBar: AppBar(title: const Text('اهدى شوية')),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 12),
            Text('٤ ثواني شهيق • ٤ اكتم • ٤ زفير',
                style: TextStyle(color: AppColors.muted, fontSize: 15)),
            Expanded(
              child: Center(
                child: AnimatedScale(
                  scale: scale,
                  duration: const Duration(seconds: 4),
                  curve: Curves.easeInOut,
                  child: Container(
                    width: 280,
                    height: 280,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [AppColors.lavender, AppColors.primary.withOpacity(.75)]),
                      boxShadow: [BoxShadow(color: AppColors.primary.withOpacity(.25), blurRadius: 40)],
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      _running ? '$_seconds' : '🌬️',
                      style: const TextStyle(fontSize: 64, color: Colors.white, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ),
            ),
            Text(_running ? _phases[_phase].$1 : 'لما تكون جاهز، دوس ابدأ',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text('عدد الدورات: $_cycles', style: TextStyle(color: AppColors.muted)),
            Padding(
              padding: const EdgeInsets.all(24),
              child: ElevatedButton(onPressed: _toggle, child: Text(_running ? 'وقّف' : 'ابدأ')),
            ),
          ],
        ),
      ),
    );
  }
}
