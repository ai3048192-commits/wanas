import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/password_policy.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/captcha_field.dart';
import '../../widgets/common.dart';
import '../../widgets/rules_sheet.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _page = PageController();
  int _step = 0;

  final _nick = TextEditingController();
  final _pass = TextEditingController();
  double _age = 20;
  final Set<int> _reasons = {};
  List<dynamic> _allReasons = [];
  bool _agreed = false;
  bool _loading = false;
  bool _hidePass = true;
  final _captcha = CaptchaController();

  @override
  void dispose() {
    _page.dispose();
    _nick.dispose();
    _pass.dispose();
    _captcha.dispose();
    super.dispose();
  }

  static const _nouns = ['قمر', 'نجمة', 'غيمة', 'موجة', 'فراشة', 'وردة', 'نسمة', 'عصفور', 'شمعة', 'ضي'];
  static const _places = ['الليل', 'الصبح', 'البحر', 'السما', 'الربيع', 'المطر', 'الجبل', 'النيل'];

  @override
  void initState() {
    super.initState();
    _randomNick();
    Api.instance.get('/reasons').then((r) {
      if (mounted) setState(() => _allReasons = r as List);
    }).catchError((e) {
      if (mounted) showMsg(context, e);
    });
  }

  void _randomNick() {
    final r = Random();
    _nick.text = '${_nouns[r.nextInt(_nouns.length)]} ${_places[r.nextInt(_places.length)]} ${r.nextInt(90) + 10}';
  }

  String get _ageGroupLabel {
    final a = _age.round();
    if (a <= 12) return 'هتكون مع أطفال في سنك (8 - 12) 🧸';
    if (a <= 17) return 'هتكون مع شباب في سنك (13 - 17) 🎒';
    return 'هتكون مع الكبار (18 - 50) ☕';
  }

  void _next() {
    if (_step == 0) {
      final n = _nick.text.trim();
      if (n.length < 3 || n.length > 20) return showMsg(context, 'الاسم المستعار من 3 لـ 20 حرف');
      final problem = PasswordPolicy.problem(_pass.text, n);
      if (problem != null) return showMsg(context, problem);
    }
    if (_step == 2 && _reasons.isEmpty) return showMsg(context, 'اختار سبب واحد على الأقل');
    if (_step == 3) {
      _submit();
      return;
    }
    FocusScope.of(context).unfocus();
    _page.nextPage(duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
  }

  Future<void> _submit() async {
    if (!_agreed) return showMsg(context, 'لازم توافق على قواعد ونس الأول');
    if (!_captcha.ready) return showMsg(context, 'اكتب الحروف اللي في الصورة');
    setState(() => _loading = true);
    try {
      final res = await Api.instance.post('/auth/register', {
        'nickname': _nick.text.trim(),
        'password': _pass.text,
        'birth_year': DateTime.now().year - _age.round(),
        'reason_ids': _reasons.toList(),
        ..._captcha.fields,
      });
      await Session.instance.signIn(res['token'] as String);
    } catch (e) {
      await _captcha.handleError(e);
      // مشكلة في الاسم أو كلمة السر → نرجع لأول خطوة
      if (e is ApiException && (e.code == 'weak_password' || e.status == 409) && mounted) {
        _page.animateToPage(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
      if (mounted) showMsg(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () {
            if (_step == 0) {
              Navigator.pop(context);
            } else {
              _page.previousPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
            }
          },
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(
            4,
            (i) => AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == _step ? 28 : 10,
              height: 10,
              decoration: BoxDecoration(
                color: i <= _step ? AppColors.primary : AppColors.lavender,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: _page,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (i) => setState(() => _step = i),
                children: [_stepIdentity(), _stepAge(), _stepReasons(), _stepRules()],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: ElevatedButton(
                onPressed: _loading ? null : _next,
                child: _loading
                    ? const SizedBox(
                        width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                    : Text(_step == 3 ? 'ادخل ونس 💜' : 'التالي'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _title(String t, String s) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(s, style: TextStyle(color: AppColors.muted, fontSize: 15, height: 1.6)),
          const SizedBox(height: 24),
        ],
      );

  Widget _stepIdentity() => ListView(
        padding: const EdgeInsets.all(24),
        children: [
          _title('اختار اسمك المستعار 🎭', 'محدش هيعرف اسمك الحقيقي. ده الاسم اللي الناس هتشوفه بس.'),
          TextField(
            controller: _nick,
            maxLength: 20,
            decoration: InputDecoration(
              hintText: 'مثلاً: قمر الليل',
              prefixIcon: const Icon(Icons.masks_outlined),
              suffixIcon: IconButton(
                tooltip: 'اسم عشوائي',
                icon: const Icon(Icons.casino_outlined, color: AppColors.primary),
                onPressed: () => setState(_randomNick),
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _pass,
            obscureText: _hidePass,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'كلمة السر',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                icon: Icon(_hidePass ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                onPressed: () => setState(() => _hidePass = !_hidePass),
              ),
            ),
          ),
          const SizedBox(height: 8),
          _passwordStrength(),
          const SizedBox(height: 18),
          SoftCard(
            color: AppColors.lavender,
            child: const Row(
              children: [
                Text('🔒', style: TextStyle(fontSize: 22)),
                SizedBox(width: 12),
                Expanded(
                  child: Text('مش هنطلب منك تليفون ولا إيميل ولا صورة. خصوصيتك أهم حاجة عندنا.',
                      style: TextStyle(height: 1.6, fontSize: 14.5)),
                ),
              ],
            ),
          ),
        ],
      );

  /// مؤشر قوة كلمة السر + أول مشكلة فيها
  Widget _passwordStrength() {
    final p = _pass.text;
    if (p.isEmpty) {
      return Text('8 حروف على الأقل، فيها حروف وأرقام ورمز (زي ! @ # _)',
          style: TextStyle(color: AppColors.muted, fontSize: 13));
    }
    final score = PasswordPolicy.score(p);
    final problem = PasswordPolicy.problem(p, _nick.text.trim());
    const labels = ['ضعيفة جداً', 'ضعيفة', 'كويسة', 'قوية', 'قوية جداً'];
    final colors = [Colors.red, Colors.deepOrange, Colors.amber.shade700, Colors.green, Colors.green.shade800];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: List.generate(
            4,
            (i) => Expanded(
              child: Container(
                height: 6,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: i < score ? colors[score] : AppColors.lavender,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(problem ?? 'كلمة السر ${labels[score]} 💪',
            style: TextStyle(color: problem == null ? colors[score] : Colors.red.shade700, fontSize: 13)),
      ],
    );
  }

  Widget _stepAge() => ListView(
        padding: const EdgeInsets.all(24),
        children: [
          _title('عندك كام سنة؟ 🎂', 'عشان نجمعك بناس في نفس سنك، وده بيحمي الصغيرين.'),
          const SizedBox(height: 20),
          Center(
            child: Text('${_age.round()}',
                style: const TextStyle(fontSize: 72, fontWeight: FontWeight.w800, color: AppColors.primary)),
          ),
          Center(child: Text('سنة', style: TextStyle(fontSize: 18, color: AppColors.muted))),
          const SizedBox(height: 20),
          Slider(
            value: _age,
            min: 8,
            max: 50,
            divisions: 42,
            activeColor: AppColors.primary,
            inactiveColor: AppColors.lavender,
            onChanged: (v) => setState(() => _age = v),
          ),
          const SizedBox(height: 12),
          SoftCard(
            color: AppColors.green.withOpacity(.35),
            child: Text(_ageGroupLabel, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
          ),
        ],
      );

  Widget _stepReasons() => ListView(
        padding: const EdgeInsets.all(24),
        children: [
          _title('إيه اللي مخليك حاسس بالوحدة؟', 'اختار لحد 5 أسباب. هنجمعك بناس عندها نفس الإحساس. ده سر بينك وبين ونس.'),
          if (_allReasons.isEmpty) const LoadingView(),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _allReasons.map((r) {
              final id = asInt(r['id']);
              final sel = _reasons.contains(id);
              return FilterChip(
                selected: sel,
                showCheckmark: false,
                label: Text('${r['icon']}  ${r['title_ar']}'),
                labelStyle: TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w600, color: sel ? Colors.white : AppColors.text),
                backgroundColor: AppColors.card,
                selectedColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: sel ? AppColors.primary : AppColors.lavender, width: 1.5),
                ),
                onSelected: (v) => setState(() {
                  if (v && _reasons.length < 5) {
                    _reasons.add(id);
                  } else {
                    _reasons.remove(id);
                  }
                }),
              );
            }).toList(),
          ),
        ],
      );

  Widget _stepRules() => ListView(
        padding: const EdgeInsets.all(24),
        children: [
          _title('قواعد ونس 🤍', 'المكان ده آمن لأننا كلنا بنحافظ عليه.'),
          ...communityRules.map((r) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SoftCard(
                  child: Row(
                    children: [
                      Text(r.$1, style: const TextStyle(fontSize: 22)),
                      const SizedBox(width: 12),
                      Expanded(child: Text(r.$2, style: const TextStyle(fontSize: 15, height: 1.5))),
                    ],
                  ),
                ),
              )),
          CheckboxListTile(
            value: _agreed,
            activeColor: AppColors.primary,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('موافق وهلتزم بالقواعد دي', style: TextStyle(fontWeight: FontWeight.w700)),
            onChanged: (v) => setState(() => _agreed = v ?? false),
          ),
          const SizedBox(height: 12),
          CaptchaField(controller: _captcha),
        ],
      );
}
