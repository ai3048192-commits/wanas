import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../shared.dart';

/// تأملات صوتية وأصوات هادية: مطر وبحر، تساعد على النوم للي بيسهر لوحده
class CalmScreen extends StatefulWidget {
  const CalmScreen({super.key});

  @override
  State<CalmScreen> createState() => _CalmScreenState();
}

class _CalmScreenState extends State<CalmScreen> {
  final _player = AudioPlayer();
  String? _playing;
  double _volume = .7;
  Timer? _sleepTimer;
  int _sleepMinutes = 0;

  static const sounds = [('rain', '🌧️', 'مطر'), ('sea', '🌊', 'بحر'), ('wind', '🍃', 'هوا هادي')];

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle(String key) async {
    try {
      if (_playing == key) {
        await _player.pause();
        setState(() => _playing = null);
        return;
      }
      await _player.setAsset('assets/sounds/$key.wav');
      await _player.setLoopMode(LoopMode.one);
      await _player.setVolume(_volume);
      setState(() => _playing = key);
      _player.play();
    } catch (e) {
      if (mounted) showMsg(context, 'الصوت مش شغال دلوقتي');
    }
  }

  void _setSleep(int minutes) {
    _sleepTimer?.cancel();
    setState(() => _sleepMinutes = minutes);
    if (minutes == 0) return;
    _sleepTimer = Timer(Duration(minutes: minutes), () async {
      // نوطّي الصوت بالراحة قبل ما نقفله
      for (var v = _volume; v > 0; v -= .05) {
        await _player.setVolume(v.clamp(0, 1).toDouble());
        await Future.delayed(const Duration(milliseconds: 300));
      }
      await _player.pause();
      if (mounted) setState(() {
        _playing = null;
        _sleepMinutes = 0;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('أصوات هادية وتأملات')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 30),
        children: [
          const SectionTitle('🎧 أصوات هادية', subtitle: 'شغّلها واقفل عينك، أو سيبها تشتغل لحد ما تنام'),
          Row(
            children: sounds
                .map((s) => Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: SoftCard(
                          color: _playing == s.$1 ? AppColors.primary : AppColors.card,
                          onTap: () => _toggle(s.$1),
                          child: Column(children: [
                            Text(s.$2, style: const TextStyle(fontSize: 34)),
                            const SizedBox(height: 6),
                            Text(s.$3,
                                style: TextStyle(
                                    fontWeight: FontWeight.w800, color: _playing == s.$1 ? Colors.white : AppColors.text)),
                            Icon(_playing == s.$1 ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                color: _playing == s.$1 ? Colors.white : AppColors.primary),
                          ]),
                        ),
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Icon(Icons.volume_down_rounded, color: AppColors.muted),
            Expanded(
              child: Slider(
                value: _volume,
                activeColor: AppColors.primary,
                onChanged: (v) {
                  setState(() => _volume = v);
                  _player.setVolume(v);
                },
              ),
            ),
          ]),
          Wrap(
            spacing: 8,
            children: [(0, 'من غير مؤقت'), (15, '15 د'), (30, '30 د'), (60, 'ساعة')]
                .map((t) => ChoiceChip(
                      avatar: t.$1 == 0 ? null : const Icon(Icons.bedtime_outlined, size: 16),
                      label: Text(t.$2),
                      selected: _sleepMinutes == t.$1,
                      selectedColor: AppColors.lavender,
                      onSelected: (_) => _setSleep(t.$1),
                    ))
                .toList(),
          ),
          const SectionTitle('🧘 تأملات قصيرة', subtitle: 'شغّل صوت هادي وابدأ التأمل، والتطبيق هيمشيك خطوة خطوة'),
          ...meditations.map((m) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SoftCard(
                  color: AppColors.card,
                  onTap: () => pushPage(context, _MeditationScreen(m: m)),
                  child: Row(children: [
                    Text(m.icon, style: const TextStyle(fontSize: 30)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(m.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        Text('${(m.steps.length * m.secondsPerStep / 60).ceil()} دقايق', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                      ]),
                    ),
                    const Icon(Icons.play_circle_fill_rounded, color: AppColors.primary, size: 34),
                  ]),
                ),
              )),
        ],
      ),
    );
  }
}

class Meditation {
  final String icon, title;
  final int secondsPerStep;
  final List<String> steps;
  const Meditation(this.icon, this.title, this.secondsPerStep, this.steps);
}

const meditations = [
  Meditation('🌙', 'تأمل قبل النوم', 40, [
    'اتمدد في مكان مريح، وسيب إيديك جنبك.',
    'خد نفس عميق من مناخيرك… وطلّعه بالراحة من بقك.',
    'ركز على رجليك. سيبهم يرتخوا، كأنهم تقال ونازلين في السرير.',
    'دلوقتي بطنك وصدرك. مع كل نفس بيطلع، جسمك بيرتاح أكتر.',
    'كتافك ورقبتك… نزّل كتافك بعيد عن ودانك.',
    'وشّك: فك سنانك، ارخي جبهتك وعينيك.',
    'لو جت فكرة، مش مشكلة. سيبها تعدي زي سحابة، وارجع لنفسك.',
    'إنت في أمان دلوقتي. مش مطلوب منك أي حاجة غير إنك ترتاح.',
    'كمّل تتنفس بهدوء… وسيب النوم ييجي لوحده. تصبح على خير 💜',
  ]),
  Meditation('🫂', 'لما تحس إنك لوحدك', 35, [
    'اقعد براحتك، وحط إيدك على قلبك.',
    'خد نفس بطيء… وحس بإيدك وهي بتطلع وتنزل مع نفسك.',
    'قول لنفسك في سرك: "أنا حاسس بالوحدة دلوقتي، وده إحساس طبيعي."',
    'افتكر إن في اللحظة دي، في ناس كتير حاسين نفس الإحساس. إنت مش لوحدك فيه.',
    'افتكر حد أو حاجة حسستك بالدفا مرة. خليك مع الذكرى دي شوية.',
    'قول لنفسك: "أنا أستاهل الحب والونس، زي أي حد."',
    'خد نفس أخير عميق… ولما تفتح عينك، فكر في خطوة صغيرة: رسالة، دايرة، أو "أنا كمان" 🤍',
  ]),
  Meditation('🌀', 'تهدية القلق في 3 دقايق', 25, [
    'بص حواليك وسمّي 5 حاجات شايفها.',
    'المس 4 حاجات وحس بملمسها.',
    'اسمع 3 أصوات حواليك.',
    'لاحظ 2 روايح، أو افتكر ريحة بتحبها.',
    'لاحظ طعم واحد في بقك.',
    'دلوقتي: 4 ثواني شهيق… 4 اكتم… 4 زفير.',
    'كرر تاني: 4 شهيق… 4 اكتم… 4 زفير.',
    'إنت هنا، في اللحظة دي، وإنت كويس. القلق بيعدي 🌿',
  ]),
];

class _MeditationScreen extends StatefulWidget {
  final Meditation m;
  const _MeditationScreen({required this.m});

  @override
  State<_MeditationScreen> createState() => _MeditationScreenState();
}

class _MeditationScreenState extends State<_MeditationScreen> {
  int _step = 0;
  int _left = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _left = widget.m.secondsPerStep;
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() {
        if (--_left <= 0) {
          if (_step < widget.m.steps.length - 1) {
            _step++;
            _left = widget.m.secondsPerStep;
          } else {
            _t?.cancel();
          }
        }
      });
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final done = _step == m.steps.length - 1 && _left <= 0;
    return Scaffold(
      backgroundColor: const Color(0xFF2B2550),
      appBar: AppBar(backgroundColor: Colors.transparent, foregroundColor: Colors.white, title: Text(m.title, style: const TextStyle(color: Colors.white))),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(children: [
            LinearProgressIndicator(
              value: (_step + 1) / m.steps.length,
              color: AppColors.peach,
              backgroundColor: Colors.white12,
            ),
            const Spacer(),
            Text(m.icon, style: const TextStyle(fontSize: 60)),
            const SizedBox(height: 26),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 800),
              child: Text(m.steps[_step],
                  key: ValueKey(_step),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 22, height: 1.8, fontWeight: FontWeight.w700)),
            ),
            const Spacer(),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(
                onPressed: _step == 0 ? null : () => setState(() {
                  _step--;
                  _left = m.secondsPerStep;
                }),
                icon: const Icon(Icons.skip_previous_rounded, color: Colors.white70, size: 34),
              ),
              const SizedBox(width: 20),
              IconButton(
                onPressed: done
                    ? () => Navigator.pop(context)
                    : () => setState(() {
                          if (_step < m.steps.length - 1) {
                            _step++;
                            _left = m.secondsPerStep;
                          }
                        }),
                icon: Icon(done ? Icons.check_circle_rounded : Icons.skip_next_rounded, color: Colors.white70, size: 34),
              ),
            ]),
            Text('اسمع "أصوات هادية" في الخلفية وانت بتتأمل', style: TextStyle(color: Colors.white.withOpacity(.5), fontSize: 12.5)),
          ]),
        ),
      ),
    );
  }
}
