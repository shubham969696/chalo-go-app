import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'screens/login_screen.dart';
import 'screens/main_shell.dart';
import 'screens/profile_setup_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/welcome_screen.dart';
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
  bool _introDone = false;
  bool _showWelcome = true;
  bool _needsProfile = false;

  @override
  void initState() {
    super.initState();
    _api.addListener(_onChanged);
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      await Firebase.initializeApp();
      _api.firebaseReady = true;
    } catch (_) {
      _api.firebaseReady = false;
    }
    await _api.init();
    await Future.delayed(const Duration(milliseconds: 450));
    if (mounted) {
      setState(() {
        _ready = true;
        if (_api.token != null && _api.user != null) {
          _showWelcome = false;
        }
      });
    }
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
    if (!_ready || !_introDone) {
      home = SplashScreen(
        onFinished: () {
          if (mounted) setState(() => _introDone = true);
        },
      );
    } else if (_api.token == null || _api.user == null) {
      if (_showWelcome) {
        home = WelcomeScreen(onStart: () => setState(() => _showWelcome = false));
      } else {
        home = LoginScreen(
          api: _api,
          onBack: () => setState(() => _showWelcome = true),
          onNeedsProfile: () => setState(() => _needsProfile = true),
          onSuccess: () => setState(() => _needsProfile = false),
        );
      }
    } else if (_needsProfile) {
      home = ProfileSetupScreen(
        api: _api,
        onComplete: () => setState(() => _needsProfile = false),
      );
    } else {
      home = MainShell(api: _api);
    }

    return MaterialApp(
      title: 'ChaloGo',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: home,
    );
  }
}
