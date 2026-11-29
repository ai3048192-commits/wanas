import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/api.dart';
import 'core/logger.dart';
import 'core/push.dart';
import 'core/session.dart';
import 'core/theme.dart';
import 'features/safety/app_lock.dart';
import 'screens/auth/parent_consent_screen.dart';
import 'screens/auth/welcome_screen.dart';
import 'screens/chat/private_chat_screen.dart';
import 'screens/doctors/bookings_screen.dart';
import 'screens/home_shell.dart';
import 'screens/splash_screen.dart';
import 'widgets/night_reminder.dart';

final navigatorKey = GlobalKey<NavigatorState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // 24) أي خطأ مش متوقع بيتسجل، ومش بيظهر لليوزر
  FlutterError.onError = (details) {
    AppLogger.error('FlutterError', details.exception, details.stack);
    if (kDebugMode) FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLogger.error('Uncaught error', error, stack);
    return true;
  };
  if (kReleaseMode) {
    ErrorWidget.builder = (_) => const Material(
          child: Center(child: Text('حصلت مشكلة صغيرة 💜', textDirection: TextDirection.rtl)),
        );
  }

  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
  ));
  runApp(const WanasApp());
}

class WanasApp extends StatefulWidget {
  const WanasApp({super.key});

  @override
  State<WanasApp> createState() => _WanasAppState();
}

class _WanasAppState extends State<WanasApp> {
  bool _ready = false;
  bool _wasLoggedIn = false;

  @override
  void initState() {
    super.initState();
    Session.instance.addListener(_onSession);
    ThemeController.instance.addListener(_onTheme);
    PushService.instance
      ..onOpen = _openFromPush
      ..onForeground = _showPushInApp;
    _boot();
  }

  void _onTheme() {
    if (mounted) setState(() {});
  }

  /// المستخدم داس على إشعار
  void _openFromPush(Map<String, dynamic> data) {
    if (!Session.instance.loggedIn) return;
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    final type = '${data['type'] ?? ''}';
    if (type == 'conversation' && data['conversation_id'] != null) {
      nav.push(MaterialPageRoute(builder: (_) => PrivateChatScreen(conversationId: asInt(data['conversation_id']))));
    } else if (type == 'booking') {
      nav.push(MaterialPageRoute(builder: (_) => const MyBookingsScreen()));
    }
  }

  /// إشعار وصل والتطبيق مفتوح → نظهره تحت
  void _showPushInApp(String title, String body, Map<String, dynamic> data) {
    messengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('$title\n$body'),
        duration: const Duration(seconds: 5),
        action: data['type'] == 'conversation' || data['type'] == 'booking'
            ? SnackBarAction(label: 'افتح', onPressed: () => _openFromPush(data))
            : null,
      ));
  }

  Future<void> _boot() async {
    final started = DateTime.now();
    await ThemeController.instance.load();
    await PushService.instance.init();
    await Session.instance.load();
    // نسيب الـ splash تظهر شوية
    final wait = const Duration(milliseconds: 1400) - DateTime.now().difference(started);
    if (wait > Duration.zero) await Future.delayed(wait);
    _wasLoggedIn = Session.instance.loggedIn;
    if (mounted) setState(() => _ready = true);
  }

  void _onSession() {
    final now = Session.instance.loggedIn;
    if (_wasLoggedIn != now) {
      navigatorKey.currentState?.popUntil((r) => r.isFirst);
    }
    _wasLoggedIn = now;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    Session.instance.removeListener(_onSession);
    ThemeController.instance.removeListener(_onTheme);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget home;
    if (!_ready) {
      home = const SplashScreen();
    } else if (Session.instance.loggedIn && Session.instance.me != null) {
      // الأطفال: لازم ولي الأمر يوافق الأول
      home = Session.instance.needsParentConsent ? const ParentConsentScreen() : const HomeShell();
    } else {
      home = const WelcomeScreen();
    }

    return MaterialApp(
      title: 'ونس WANAS',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: messengerKey,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeController.instance.mode,
      builder: (context, child) {
        // الوضع الليلي: نخلي AppColors يتبع الثيم الحالي
        ThemeController.syncBrightness(Theme.of(context).brightness);
        return NightReminder(
          navigatorKey: navigatorKey,
          enabled: ThemeController.instance.nightReminder && Session.instance.loggedIn,
          // قفل التطبيق + زرار الهروب: فوق الـ Navigator عشان يغطي أي شاشة مفتوحة
          child: AppLockGate(child: child ?? const SizedBox.shrink()),
        );
      },
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: AnimatedSwitcher(duration: const Duration(milliseconds: 400), child: home),
    );
  }
}
