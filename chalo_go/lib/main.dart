import 'package:flutter/material.dart';
import 'screens/login_screen.dart';
import 'screens/main_shell.dart';
import 'screens/profile_setup_screen.dart';
import 'screens/splash_screen.dart';
import 'services/api_service.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ChaloGoApp());
}

class ChaloGoApp extends StatefulWidget {
  const ChaloGoApp({super.key});

  @override
  State<ChaloGoApp> createState() => _ChaloGoAppState();
}

class _ChaloGoAppState extends State<ChaloGoApp> {
  final ApiService _api = ApiService();
  bool _ready = false;
  bool _needsProfile = false;

  @override
  void initState() {
    super.initState();
    _api.addListener(_onChanged);
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await _api.init();
    await Future.delayed(const Duration(milliseconds: 500));
    if (mounted) setState(() => _ready = true);
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _api.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget home;
    if (!_ready) {
      home = const SplashScreen();
    } else if (_api.token == null || _api.user == null) {
      home = LoginScreen(
        api: _api,
        onNeedsProfile: () => setState(() => _needsProfile = true),
        onSuccess: () => setState(() => _needsProfile = false),
      );
    } else if (_needsProfile) {
      home = ProfileSetupScreen(
        api: _api,
        onComplete: () => setState(() => _needsProfile = false),
      );
    } else {
      home = MainShell(api: _api);
    }

    return MaterialApp(
      title: 'Chalo Go',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: home,
    );
  }
}
