import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'private_chat_screen.dart';

/// "دوّرلي على حد" — بيدور على حد في نفس السن وعنده أسباب شبهك
class MatchScreen extends StatefulWidget {
  const MatchScreen({super.key});

  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();
  Timer? _timer;
  bool _done = false;
  int _seconds = 0;

  static const _waitingLines = [
    'بندوّر على حد حاسس زيك…',
    'في ناس كتير شبهك، استنى ثواني…',
    'خد نفس عميق… قربنا 💜',
    'الوحدة مش عيب، وإنت جيت المكان الصح',
  ];

  @override
  void initState() {
    super.initState();
    _tryMatch();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      _seconds += 3;
      _tryMatch();
      if (mounted) setState(() {});
    });
  }

  Future<void> _tryMatch() async {
    if (_done) return;
    try {
      final r = await Api.instance.post('/match');
      if (!mounted || _done) return;
      if (asBool(r['matched'])) {
        _done = true;
        _timer?.cancel();
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => PrivateChatScreen(conversationId: asInt(r['conversation_id']), justMatched: true)),
        );
      }
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulse.dispose();
    if (!_done) Api.instance.delete('/match').catchError((_) => null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final line = _waitingLines[(_seconds ~/ 6) % _waitingLines.length];
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              SizedBox(
                width: 260,
                height: 260,
                child: AnimatedBuilder(
                  animation: _pulse,
                  builder: (_, __) => Stack(
                    alignment: Alignment.center,
                    children: [
                      for (var k = 0; k < 3; k++)
                        Builder(builder: (_) {
                          final t = (_pulse.value + k / 3) % 1;
                          return Container(
                            width: 120 + 140 * t,
                            height: 120 + 140 * t,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.primary.withOpacity(.18 * (1 - t)),
                            ),
                          );
                        }),
                      Container(
                        width: 130,
                        height: 130,
                        padding: const EdgeInsets.all(18),
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                        child: Image.asset('assets/images/logo_symbol.png'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 32),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 400),
                child: Text(line,
                    key: ValueKey(line),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 10),
              Text('هنوصلك بحد في سنك وعنده أسباب شبه أسبابك.\nمحدش فيكم هيعرف التاني.',
                  textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, height: 1.7)),
              if (_seconds >= 45) ...[
                const SizedBox(height: 20),
                SoftCard(
                  color: AppColors.lavender,
                  child: const Text(
                    'الدنيا هادية شوية دلوقتي 🌙 ممكن تستنى، أو تدخل دايرة من الدواير وتتكلم مع الناس هناك.',
                    textAlign: TextAlign.center,
                    style: TextStyle(height: 1.6),
                  ),
                ),
              ],
              const Spacer(),
              OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
            ],
          ),
        ),
      ),
    );
  }
}
