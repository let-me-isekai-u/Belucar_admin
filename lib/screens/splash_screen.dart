import 'admin_ui.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'admin_workspace_screen.dart';
import 'login_screen.dart';
import '../services/admin_session.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _navigated = false;
  String? _sessionError;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkLoginStatus();
    });
  }

  Future<void> _checkLoginStatus() async {
    if (_sessionError != null) setState(() => _sessionError = null);
    final prefs = await SharedPreferences.getInstance();
    final accessToken = prefs.getString('accessToken');
    if (accessToken == null || accessToken.isEmpty) {
      _goLogin();
      return;
    }
    try {
      final access = await AdminSession.load();
      if (!mounted || _navigated) return;
      _navigated = true;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => AdminWorkspaceScreen(access: access)),
      );
    } on AdminApiError catch (error) {
      if (error.status == 401) {
        await AdminSession.clear();
        _goLogin();
      } else if (mounted) {
        setState(
          () => _sessionError = error.status == 404
              ? 'Máy chủ chưa hỗ trợ bản ứng dụng này. Vui lòng liên hệ quản trị viên.'
              : error.message,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _sessionError = 'Không thể kiểm tra phiên. Vui lòng thử lại.',
        );
      }
    }
  }

  void _goLogin() {
    if (_navigated || !mounted) return;
    _navigated = true;

    Navigator.of(
      context,
    ).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const AdminLogo(size: 92),
              const SizedBox(height: 18),
              Text(
                'Belucar Admin',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 24),
              if (_sessionError case final error?) ...[
                Text(error, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _checkLoginStatus,
                  child: const Text('Thử lại'),
                ),
                TextButton(
                  onPressed: () async {
                    await AdminSession.clear();
                    _goLogin();
                  },
                  child: const Text('Đăng nhập lại'),
                ),
              ] else
                const SizedBox(
                  width: 148,
                  child: LinearProgressIndicator(
                    semanticsLabel: 'Đang kiểm tra phiên đăng nhập',
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
