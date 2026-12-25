import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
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
  bool _started = false;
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
    if (mounted) {
      setState(() {
        _ready = true;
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
    if (!_ready) {
      home = const SplashScreen(loading: true);
    } else if (!_started) {
      // Single animated intro with built-in `शुरू करें →` button (no duplicate second Welcome page!)
      home = SplashScreen(
        onStart: () => setState(() => _started = true),
      );
    } else if (_api.token == null || _api.user == null) {
      home = LoginScreen(
        api: _api,
        onBack: () => setState(() => _started = false),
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
      title: 'ChaloGo',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: home,
    );
  }
}
