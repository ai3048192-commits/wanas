import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/captcha_field.dart';
import '../../widgets/common.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _nick = TextEditingController();
  final _pass = TextEditingController();
  final _captcha = CaptchaController();
  bool _loading = false;
  bool _hide = true;

  @override
  void dispose() {
    _nick.dispose();
    _pass.dispose();
    _captcha.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_nick.text.trim().isEmpty || _pass.text.isEmpty) return;
    if (!_captcha.ready) return showMsg(context, 'اكتب الحروف اللي في الصورة');
    setState(() => _loading = true);
    try {
      final res = await Api.instance.post('/auth/login', {
        'nickname': _nick.text.trim(),
        'password': _pass.text,
        ..._captcha.fields,
      });
      await Session.instance.signIn(res['token'] as String);
    } catch (e) {
      await _captcha.handleError(e);
      if (mounted) showMsg(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Center(child: Image.asset('assets/images/logo_symbol.png', width: 110)),
          const SizedBox(height: 20),
          const Text('أهلاً بيك تاني 💜',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('وحشتنا، ادخل باسمك المستعار',
              textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontSize: 15)),
          const SizedBox(height: 32),
          TextField(controller: _nick, decoration: const InputDecoration(hintText: 'الاسم المستعار', prefixIcon: Icon(Icons.person_outline))),
          const SizedBox(height: 14),
          TextField(
            controller: _pass,
            obscureText: _hide,
            onSubmitted: (_) => _login(),
            decoration: InputDecoration(
              hintText: 'كلمة السر',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                icon: Icon(_hide ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                onPressed: () => setState(() => _hide = !_hide),
              ),
            ),
          ),
          const SizedBox(height: 14),
          CaptchaField(controller: _captcha),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _loading ? null : _login,
            child: _loading
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : const Text('دخول'),
          ),
        ],
      ),
    );
  }
}
