import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/push.dart';
import '../../core/theme.dart';

/// إخفاء المحادثة (قفل بـ PIN أو بصمة) + "زر الهروب" (التطبيق يقلب آلة حاسبة)
/// كله محفوظ على الموبايل بس.
class LockSettings extends ChangeNotifier {
  LockSettings._();
  static final LockSettings instance = LockSettings._();

  static const _kPin = 'wanas_lock_pin';
  static const _kSalt = 'wanas_lock_salt';
  static const _kBio = 'wanas_lock_bio';
  static const _kEscape = 'wanas_escape_button';
  static const _kDisguise = 'wanas_disguise_start';

  String? _pinHash;
  String _salt = '';
  bool biometric = false;
  bool escapeButton = false;
  bool disguiseOnStart = false;

  bool get hasPin => _pinHash != null;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _pinHash = p.getString(_kPin);
    _salt = p.getString(_kSalt) ?? '';
    biometric = p.getBool(_kBio) ?? false;
    escapeButton = p.getBool(_kEscape) ?? false;
    disguiseOnStart = p.getBool(_kDisguise) ?? false;
    notifyListeners();
  }

  String _hash(String pin) => sha256.convert(utf8.encode('$_salt:$pin')).toString();

  bool check(String pin) => _pinHash != null && _hash(pin) == _pinHash;

  Future<void> setPin(String? pin) async {
    final p = await SharedPreferences.getInstance();
    if (pin == null) {
      _pinHash = null;
      biometric = false;
      escapeButton = false;
      disguiseOnStart = false;
      await p.remove(_kPin);
      await p.setBool(_kBio, false);
      await p.setBool(_kEscape, false);
      await p.setBool(_kDisguise, false);
    } else {
      _salt = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
      await p.setString(_kSalt, _salt);
      _pinHash = _hash(pin);
      await p.setString(_kPin, _pinHash!);
    }
    notifyListeners();
  }

  Future<void> setFlag(String which, bool v) async {
    final p = await SharedPreferences.getInstance();
    switch (which) {
      case 'bio':
        biometric = v;
        await p.setBool(_kBio, v);
      case 'escape':
        escapeButton = v;
        await p.setBool(_kEscape, v);
      case 'disguise':
        disguiseOnStart = v;
        await p.setBool(_kDisguise, v);
    }
    notifyListeners();
  }
}

/// بيلف التطبيق كله (من MaterialApp.builder):
/// - لو في PIN: بيقفل عند الفتح وبعد ما التطبيق يفضل في الخلفية 30 ثانية
/// - زر الهروب: زرار صغير عائم، أول ما تدوسه التطبيق يبقى آلة حاسبة
/// - الخروج من الآلة الحاسبة: اكتب الـ PIN ودوس "="
class AppLockGate extends StatefulWidget {
  final Widget child;
  const AppLockGate({super.key, required this.child});

  /// يقلب لآلة حاسبة فوراً من أي حتة في التطبيق
  static void escape(BuildContext context) => context.findAncestorStateOfType<_AppLockGateState>()?._escape();

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  final s = LockSettings.instance;
  bool _locked = false;
  bool _calculator = false;
  bool _ready = false;
  DateTime? _pausedAt;
  Offset _btn = const Offset(16, 140);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    s.addListener(_changed);
    s.load().then((_) {
      if (!mounted) return;
      setState(() {
        _ready = true;
        _calculator = s.hasPin && s.disguiseOnStart;
        _locked = s.hasPin && !_calculator;
      });
      if (_locked) _tryBiometric();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    s.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!s.hasPin) return;
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _pausedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final away = _pausedAt == null ? Duration.zero : DateTime.now().difference(_pausedAt!);
      _pausedAt = null;
      if (away > const Duration(seconds: 30) && !_calculator) {
        setState(() => _calculator = s.disguiseOnStart);
        setState(() => _locked = !_calculator);
        if (_locked) _tryBiometric();
      }
    }
  }

  Future<void> _tryBiometric() async {
    if (!s.biometric) return;
    try {
      final ok = await LocalAuthentication().authenticate(
        localizedReason: 'افتح ونس',
        options: const AuthenticationOptions(stickyAuth: true),
      );
      if (ok && mounted) setState(() => _locked = false);
    } catch (_) {}
  }

  void _escape() {
    HapticFeedback.lightImpact();
    setState(() => _calculator = true);
  }

  void _unlockFromCalculator() => setState(() {
        _calculator = false;
        _locked = false;
      });

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const ColoredBox(color: Color(0xFFFFF8F1));
    if (_calculator) return CalculatorScreen(onSecret: (code) {
      if (s.check(code)) _unlockFromCalculator();
    });
    if (_locked) {
      return PinPad(
        title: 'اكتب الـ PIN',
        onDone: (pin) {
          if (s.check(pin)) {
            setState(() => _locked = false);
            return true;
          }
          return false;
        },
        onBiometric: s.biometric ? _tryBiometric : null,
      );
    }
    return Stack(children: [
      widget.child,
      if (s.escapeButton && s.hasPin)
        Positioned(
          left: _btn.dx,
          top: _btn.dy,
          child: GestureDetector(
            onPanUpdate: (d) => setState(() => _btn += d.delta),
            onTap: _escape,
            child: Material(
              color: const Color(0xFF343044).withOpacity(.55),
              shape: const CircleBorder(),
              child: const SizedBox(width: 44, height: 44, child: Icon(Icons.visibility_off_rounded, color: Colors.white, size: 22)),
            ),
          ),
        ),
    ]);
  }
}

/// لوحة أرقام للـ PIN (من غير TextField عشان تشتغل فوق الـ Navigator)
class PinPad extends StatefulWidget {
  final String title;
  final String? subtitle;
  final bool Function(String pin) onDone;
  final VoidCallback? onBiometric;
  final VoidCallback? onCancel;
  const PinPad({super.key, required this.title, required this.onDone, this.subtitle, this.onBiometric, this.onCancel});

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String _pin = '';
  bool _error = false;

  void _tap(String d) {
    if (_pin.length >= 4) return;
    setState(() {
      _pin += d;
      _error = false;
    });
    if (_pin.length == 4) {
      final ok = widget.onDone(_pin);
      if (!mounted) return;
      if (ok) {
        setState(() => _pin = '');
        return;
      }
      HapticFeedback.heavyImpact();
      setState(() {
        _pin = '';
        _error = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget key(String label, {VoidCallback? onTap, Widget? child}) => Padding(
          padding: const EdgeInsets.all(8),
          child: Material(
            color: Colors.white,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap ?? () => _tap(label),
              child: SizedBox(
                width: 72,
                height: 72,
                child: Center(child: child ?? Text(label, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: Color(0xFF343044)))),
              ),
            ),
          ),
        );

    return Material(
      color: const Color(0xFFFFF8F1),
      child: SafeArea(
        child: Column(children: [
          const Spacer(),
          Image.asset('assets/images/logo_symbol.png', width: 70),
          const SizedBox(height: 14),
          Text(widget.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF343044))),
          if (widget.subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(widget.subtitle!, style: const TextStyle(color: Color(0xFF8A8599))),
            ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              4,
              (i) => Container(
                margin: const EdgeInsets.symmetric(horizontal: 6),
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < _pin.length ? AppColors.primary : const Color(0xFFE8DFF5),
                ),
              ),
            ),
          ),
          SizedBox(
            height: 28,
            child: _error ? const Center(child: Text('غلط، جرب تاني', style: TextStyle(color: Colors.redAccent))) : null,
          ),
          const Spacer(),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Column(children: [
              for (final row in const [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9']])
                Row(mainAxisAlignment: MainAxisAlignment.center, children: row.map((d) => key(d)).toList()),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                widget.onBiometric != null
                    ? key('', onTap: widget.onBiometric, child: const Icon(Icons.fingerprint_rounded, size: 32, color: AppColors.primary))
                    : widget.onCancel != null
                        ? key('', onTap: widget.onCancel, child: const Icon(Icons.close_rounded, color: Color(0xFF8A8599)))
                        : const SizedBox(width: 88),
                key('0'),
                key('', onTap: () => setState(() => _pin = _pin.isEmpty ? '' : _pin.substring(0, _pin.length - 1)),
                    child: const Icon(Icons.backspace_outlined, color: Color(0xFF8A8599))),
              ]),
            ]),
          ),
          const SizedBox(height: 24),
        ]),
      ),
    );
  }
}

/// آلة حاسبة حقيقية شغالة. الخروج: اكتب الـ PIN ودوس "="
class CalculatorScreen extends StatefulWidget {
  final void Function(String code) onSecret;
  const CalculatorScreen({super.key, required this.onSecret});

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  String _display = '0';
  String _typed = '';   // الأرقام اللي اتكتبت من آخر عملية (للـ PIN)
  double? _acc;
  String? _op;
  bool _fresh = true;

  void _digit(String d) => setState(() {
        _typed += d;
        if (_fresh || _display == '0') {
          _display = d == '.' ? '0.' : d;
          _fresh = false;
        } else if (!(d == '.' && _display.contains('.'))) {
          _display += d;
        }
      });

  double get _value => double.tryParse(_display) ?? 0;

  String _fmt(double v) {
    if (v.isNaN || v.isInfinite) return 'Error';
    final s = v.toStringAsFixed(8).replaceFirst(RegExp(r'\.?0+$'), '');
    return s.isEmpty ? '0' : s;
  }

  double _apply(double a, double b, String op) => switch (op) {
        '+' => a + b,
        '−' => a - b,
        '×' => a * b,
        '÷' => b == 0 ? double.nan : a / b,
        _ => b,
      };

  void _operator(String op) => setState(() {
        _typed = '';
        if (_acc != null && _op != null && !_fresh) {
          _acc = _apply(_acc!, _value, _op!);
          _display = _fmt(_acc!);
        } else {
          _acc = _value;
        }
        _op = op;
        _fresh = true;
      });

  void _equals() {
    final code = _typed;
    _typed = '';
    widget.onSecret(code);
    if (!mounted) return;
    setState(() {
      if (_acc != null && _op != null) {
        _display = _fmt(_apply(_acc!, _value, _op!));
        _acc = null;
        _op = null;
      }
      _fresh = true;
    });
  }

  void _clear() => setState(() {
        _display = '0';
        _typed = '';
        _acc = null;
        _op = null;
        _fresh = true;
      });

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFF17171A);
    Widget btn(String label, {Color color = const Color(0xFF333338), Color fg = Colors.white, int flex = 1}) => Expanded(
          flex: flex,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Material(
              color: color,
              borderRadius: BorderRadius.circular(40),
              child: InkWell(
                borderRadius: BorderRadius.circular(40),
                onTap: () {
                  HapticFeedback.selectionClick();
                  if (RegExp(r'^[0-9.]$').hasMatch(label)) {
                    _digit(label);
                  } else if (label == '=') {
                    _equals();
                  } else if (label == 'C') {
                    _clear();
                  } else if (label == '±') {
                    setState(() => _display = _fmt(-_value));
                  } else if (label == '%') {
                    setState(() => _display = _fmt(_value / 100));
                  } else {
                    _operator(label);
                  }
                },
                child: SizedBox(height: 74, child: Center(child: Text(label, style: TextStyle(fontSize: 30, color: fg)))),
              ),
            ),
          ),
        );
    const opColor = Color(0xFFFF9F0A);
    const fnColor = Color(0xFFA5A5A5);
    return Material(
      color: bg,
      child: SafeArea(
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(children: [
              const Spacer(),
              Align(
                alignment: Alignment.bottomRight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(_display, style: const TextStyle(fontSize: 76, color: Colors.white, fontWeight: FontWeight.w300)),
                  ),
                ),
              ),
              Row(children: [btn('C', color: fnColor, fg: Colors.black), btn('±', color: fnColor, fg: Colors.black), btn('%', color: fnColor, fg: Colors.black), btn('÷', color: opColor)]),
              Row(children: [btn('7'), btn('8'), btn('9'), btn('×', color: opColor)]),
              Row(children: [btn('4'), btn('5'), btn('6'), btn('−', color: opColor)]),
              Row(children: [btn('1'), btn('2'), btn('3'), btn('+', color: opColor)]),
              Row(children: [btn('0', flex: 2), btn('.'), btn('=', color: opColor)]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// شاشة إعدادات الخصوصية
class PrivacySettingsScreen extends StatefulWidget {
  const PrivacySettingsScreen({super.key});

  @override
  State<PrivacySettingsScreen> createState() => _PrivacySettingsScreenState();
}

class _PrivacySettingsScreenState extends State<PrivacySettingsScreen> {
  final s = LockSettings.instance;
  bool _bioAvailable = false;
  bool _sound = true;

  @override
  void initState() {
    super.initState();
    s.addListener(_changed);
    NotificationSound.enabled().then((v) {
      if (mounted) setState(() => _sound = v);
    });
    LocalAuthentication().canCheckBiometrics.then((v) {
      if (mounted) setState(() => _bioAvailable = v);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    s.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _setPin() async {
    String? first;
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, set) => PinPad(
            key: ValueKey(first),
            title: first == null ? 'اختار PIN جديد (4 أرقام)' : 'اكتبه تاني للتأكيد',
            subtitle: 'هتحتاجه تفتح بيه ونس، وتخرج بيه من الآلة الحاسبة',
            onCancel: () => Navigator.pop(ctx, false),
            onDone: (pin) {
              if (first == null) {
                set(() => first = pin);
                return true;
              }
              if (pin == first) {
                s.setPin(pin);
                Navigator.pop(ctx, true);
                return true;
              }
              set(() => first = null);
              return false;
            },
          ),
        ),
      ),
    );
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اتقفل ونس بالـ PIN 🔒')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الخصوصية والقفل')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
        children: [
          Card(
            color: AppColors.card,
            elevation: 0,
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.lock_outline_rounded, color: AppColors.primary),
                title: Text(s.hasPin ? 'غيّر الـ PIN' : 'اقفل ونس بـ PIN'),
                subtitle: const Text('عشان محدش في البيت يفتح محادثاتك'),
                onTap: _setPin,
              ),
              if (s.hasPin) ...[
                if (_bioAvailable)
                  SwitchListTile(
                    secondary: const Icon(Icons.fingerprint_rounded, color: AppColors.primary),
                    title: const Text('افتح بالبصمة'),
                    value: s.biometric,
                    onChanged: (v) => s.setFlag('bio', v),
                  ),
                SwitchListTile(
                  secondary: const Icon(Icons.visibility_off_rounded, color: AppColors.primary),
                  title: const Text('زر الهروب'),
                  subtitle: const Text('زرار صغير عائم. لو حد دخل عليك فجأة، دوسه والتطبيق يقلب آلة حاسبة'),
                  value: s.escapeButton,
                  onChanged: (v) => s.setFlag('escape', v),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.calculate_outlined, color: AppColors.primary),
                  title: const Text('افتح كآلة حاسبة'),
                  subtitle: const Text('ونس يفتح دايماً كآلة حاسبة. اكتب الـ PIN ودوس "=" عشان تدخل'),
                  value: s.disguiseOnStart,
                  onChanged: (v) => s.setFlag('disguise', v),
                ),
                ListTile(
                  leading: const Icon(Icons.lock_open_rounded, color: Colors.redAccent),
                  title: const Text('شيل القفل', style: TextStyle(color: Colors.redAccent)),
                  onTap: () => s.setPin(null),
                ),
              ],
            ]),
          ),
          const SizedBox(height: 8),
          Card(
            color: AppColors.card,
            elevation: 0,
            child: SwitchListTile(
              secondary: const Icon(Icons.notifications_active_outlined, color: AppColors.primary),
              title: const Text('صوت الإشعارات'),
              subtitle: const Text('رنة هادية لما يجيلك إشعار وإنت فاتح ونس'),
              value: _sound,
              onChanged: (v) async {
                await NotificationSound.setEnabled(v);
                setState(() => _sound = v);
                if (v) NotificationSound.play();
              },
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '💡 الآلة الحاسبة شغالة بجد. عشان ترجع لونس: اكتب الـ PIN بتاعك ودوس "=".\n'
            'الـ PIN محفوظ على موبايلك بس. لو نسيته، امسح بيانات التطبيق وسجل دخول تاني.',
            style: TextStyle(color: AppColors.muted, height: 1.7, fontSize: 13.5),
          ),
        ],
      ),
    );
  }
}
