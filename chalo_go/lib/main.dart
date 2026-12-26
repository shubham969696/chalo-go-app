import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'screens/customer_profile_setup_screen.dart';
import 'screens/customer_shell.dart';
import 'screens/driver/driver_profile_setup_screen.dart';
import 'screens/driver/driver_shell.dart';
import 'screens/driver/driver_verification_screen.dart';
import 'screens/language_selection_screen.dart';
import 'screens/login_screen.dart';
import 'screens/role_selection_screen.dart';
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
  static const _langDoneKey = 'cg_lang_selected_v2';
  static const _roleKey = 'cg_selected_role_v2';

  final ApiService _api = ApiService();
  bool _ready = false;
  bool _langSelected = false;
  String? _selectedRole; // 'customer' | 'driver' | null
  bool _needsProfile = false;
  bool _driverProfileDone = false;
  bool _driverDashboardOpen = false;

  @override
  void initState() {
    super.initState();
    _api.addListener(_onChanged);
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      await Firebase.initializeApp().timeout(const Duration(seconds: 4));
      _api.firebaseReady = true;
    } catch (_) {
      _api.firebaseReady = false;
    }
    final prefs = await SharedPreferences.getInstance();
    _langSelected = prefs.getBool(_langDoneKey) ?? false;
    _selectedRole = prefs.getString(_roleKey);
    try {
      await _api.init().timeout(const Duration(seconds: 6));
    } catch (_) {}
    if (_selectedRole == 'driver' && _api.token != null && _api.user != null) {
      try {
        final dp = await _api.fetchDriverProfile().timeout(const Duration(seconds: 5));
        _driverProfileDone = (dp['city']?.toString() ?? '').isNotEmpty;
        _driverDashboardOpen = dp['verificationStatus'] == 'approved';
      } catch (_) {}
    }
    if (mounted) {
      setState(() => _ready = true);
    }
  }

  Future<void> _finishLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_langDoneKey, true);
    if (mounted) setState(() => _langSelected = true);
  }

  Future<void> _chooseRole(String role) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_roleKey, role);
    if (mounted) {
      setState(() {
        _selectedRole = role;
        if (role == 'driver') {
          _driverDashboardOpen = false;
        }
      });
    }
  }

  Future<void> _switchRole(String role) async {
    await _chooseRole(role);
    if (role == 'driver' && _api.token != null) {
      try {
        final dp = await _api.fetchDriverProfile();
        if (mounted) {
          setState(() {
            _driverProfileDone = (dp['city']?.toString() ?? '').isNotEmpty;
            _driverDashboardOpen = dp['verificationStatus'] == 'approved';
          });
        }
      } catch (_) {}
    }
  }

  Future<void> _refreshDriverGate() async {
    if (_api.token == null || _api.user == null) return;
    try {
      final dp = await _api.fetchDriverProfile();
      if (!mounted) return;
      setState(() {
        _driverProfileDone = (dp['city']?.toString() ?? '').isNotEmpty;
        _driverDashboardOpen = dp['verificationStatus'] == 'approved';
      });
    } catch (_) {}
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
    } else if (!_langSelected) {
      // Step 1: Clean Language Selection (Hindi / English + Continue bar)
      home = LanguageSelectionScreen(
        api: _api,
        onContinue: _finishLanguage,
      );
    } else if (_selectedRole == null) {
      // Step 2: Unified Single-App Gateway (Book Ride vs Start Driving)
      home = RoleSelectionScreen(
        api: _api,
        onSelectRole: _chooseRole,
        onBack: () => setState(() => _langSelected = false),
      );
    } else if (_api.token == null || _api.user == null) {
      // Step 3: Shared Real Login (Customer OR Driver)
      home = LoginScreen(
        api: _api,
        role: _selectedRole ?? 'customer',
        onBack: () => setState(() => _selectedRole = null),
        onNeedsProfile: () {
          setState(() => _needsProfile = true);
          if (_selectedRole == 'driver') _refreshDriverGate();
        },
        onSuccess: () {
          setState(() => _needsProfile = false);
          if (_selectedRole == 'driver') _refreshDriverGate();
        },
      );
    } else if (_selectedRole == 'driver') {
      // Driver Partner Journey
      if (!_driverProfileDone) {
        home = DriverProfileSetupScreen(
          api: _api,
          onSaved: () => setState(() => _driverProfileDone = true),
        );
      } else if (!_driverDashboardOpen) {
        home = DriverVerificationScreen(
          api: _api,
          onOpenDashboard: () => setState(() => _driverDashboardOpen = true),
        );
      } else {
        home = DriverShell(
          api: _api,
          onSwitchToCustomer: () => _switchRole('customer'),
        );
      }
    } else if (_needsProfile) {
      // Customer Profile Setup (Name, DOB, Gender, Receive updates, Referral Code)
      home = CustomerProfileSetupScreen(
        api: _api,
        onComplete: () => setState(() => _needsProfile = false),
      );
    } else {
      // Customer Dashboard (Home w/ Live Map + Nearby Drivers, Services, My Rides, Profile)
      home = CustomerShell(
        api: _api,
        onSwitchToDriver: () => _switchRole('driver'),
      );
    }

    return MaterialApp(
      title: 'ChaloGo',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: home,
    );
  }
}
