import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/admin_ui.dart';
import 'package:flutter/material.dart';

import 'screens/splash_screen.dart';
import 'screens/login_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'services/admin_session.dart';

import 'services/firebase_notification_service.dart';

final navigator = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  AdminColors.night.value =
      (await SharedPreferences.getInstance()).getBool('night') ?? false;
  AdminSession.onExpired = () async {
    await AdminSession.clear();
    final nav = navigator.currentState;
    if (nav == null || !nav.mounted) return;
    nav.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
    ScaffoldMessenger.of(nav.context).showSnackBar(
      const SnackBar(
        content: Text('Phiên đã hết hạn. Vui lòng đăng nhập lại.'),
      ),
    );
  };
  await FirebaseNotificationService.configure();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: AdminColors.night,
      builder: (context, dark, _) => MaterialApp(
        navigatorKey: navigator,
        themeAnimationDuration: Duration.zero,
        title: 'Belucar Admin',
        debugShowCheckedModeBanner: false,
        theme: adminTheme(),
        locale: const Locale('vi'),
        supportedLocales: const [Locale('vi')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const SplashScreen(),
      ),
    );
  }
}
