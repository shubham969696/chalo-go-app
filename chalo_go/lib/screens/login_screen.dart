import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

/// Redesigned ChaloGo Login & Sign Up screen matching the user's reference
/// layout in ChaloGo's Blue / White / Orange theme.
///
/// Features:
/// - Clean segmented switch: Login | Sign Up
/// - Login: Gmail/Mobile + Password + Forgot Password (Gmail OTP) + Google Sign-In
/// - Sign Up: Name, Gmail, Mobile, Password, 3-card Gender picker, Referral Code checkbox
/// - OTP Step: Shield header, 6 individual digit boxes, Verify & Continue, 30s Resend timer
class LoginScreen extends StatefulWidget {
  final ApiService api;
  final String role; // 'customer' | 'driver'
  final VoidCallback onSuccess;
  final VoidCallback onNeedsProfile;
  final VoidCallback? onBack;

  const LoginScreen({
    super.key,
    required this.api,
    this.role = 'customer',
    required this.onSuccess,
    required this.onNeedsProfile,
    this.onBack,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const _blue = Color(0xFF006BD6);
  static const _orange = Color(0xFFFF7A00);

  bool _isSignup = false;
  bool _otpStep = false;
  bool _hidePassword = true;
  bool _loading = false;
  bool _googleLoading = false;

  final _identifierCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _referralCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _otpFocus = FocusNode();

  String _gender = 'male';
  bool _hasReferral = false;
  bool _referralValid = false;
  String? _referralMsg;

  String _pendingEmail = '';
  String _maskedEmail = '';
  String? _devOtp;
  String? _infoMsg;
  String? _error;

  Timer? _resendTimer;
  int _resendSec = 0;

  @override
  void dispose() {
    _resendTimer?.cancel();
    _identifierCtrl.dispose();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passwordCtrl.dispose();
    _referralCtrl.dispose();
    _otpCtrl.dispose();
    _otpFocus.dispose();
    super.dispose();
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    setState(() => _resendSec = 30);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_resendSec <= 1) {
        t.cancel();
        setState(() => _resendSec = 0);
      } else {
        setState(() => _resendSec--);
      }
    });
  }

  void _switchMode(bool toSignup) {
    setState(() {
      _isSignup = toSignup;
      _otpStep = false;
      _otpCtrl.clear();
      _devOtp = null;
      _infoMsg = null;
      _error = null;
    });
  }

  Future<void> _signInWithGoogle() async {
    setState(() {
      _googleLoading = true;
      _error = null;
      _infoMsg = null;
    });
    try {
      await GoogleSignIn.instance
          .initialize(
            serverClientId: '211820757148-bmsrfcv20p6nnn3bnvr9ff3sni4ttmdn.apps.googleusercontent.com',
          )
          .timeout(const Duration(seconds: 15));
      final account = await GoogleSignIn.instance.authenticate().timeout(const Duration(seconds: 25));
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw Exception('Google टोकन नहीं मिला।');
      }
      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final userCred = await FirebaseAuth.instance.signInWithCredential(credential).timeout(const Duration(seconds: 15));
      final fbToken = await userCred.user?.getIdToken(true).timeout(const Duration(seconds: 15));
      if (fbToken == null || fbToken.isEmpty) {
        throw Exception('Firebase टोकन प्राप्त नहीं हुआ।');
      }
      final needsProfile = await widget.api.googleLogin(
        idToken: fbToken,
        name: userCred.user?.displayName ?? account.displayName,
        email: userCred.user?.email ?? account.email,
        photoUrl: userCred.user?.photoURL ?? account.photoUrl,
      );
      if (!mounted) return;
      if (needsProfile) {
        widget.onNeedsProfile();
      } else {
        widget.onSuccess();
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      setState(() {
        if (msg.contains('TimeoutException')) {
          _error = 'Google Play Services से जवाब नहीं मिला (SHA-1 या इंटरनेट चेक करें)। तब तक नीचे Gmail + पासवर्ड + OTP से लॉगिन करें!';
        } else if (msg.contains('canceled') || msg.contains('cancelled')) {
          _error = 'Google लॉगिन रद्द किया गया।';
        } else {
          _error = 'Google लॉगिन नहीं हो सका: $msg';
        }
      });
    } finally {
      if (mounted) setState(() => _googleLoading = false);
    }
  }

  Future<void> _submitStep1() async {
    setState(() {
      _error = null;
      _infoMsg = null;
      _devOtp = null;
    });

    if (_isSignup) {
      final name = _nameCtrl.text.trim();
      final email = _emailCtrl.text.trim().toLowerCase();
      final phone = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
      final password = _passwordCtrl.text;

      if (name.isEmpty) {
        setState(() => _error = 'कृपया अपना पूरा नाम लिखें।');
        return;
      }
      if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
        setState(() => _error = 'कृपया सही Gmail / Email ID दर्ज करें।');
        return;
      }
      if (phone.length != 10) {
        setState(() => _error = 'कृपया 10 अंकों का सही मोबाइल नंबर दर्ज करें।');
        return;
      }
      if (password.length < 6) {
        setState(() => _error = 'पासवर्ड कम से कम 6 अक्षरों का रखें।');
        return;
      }

      setState(() => _loading = true);
      try {
        final data = await widget.api.signupStart(
          name: name,
          email: email,
          phone: phone,
          gender: _gender,
          password: password,
        );
        if (!mounted) return;
        setState(() {
          _otpStep = true;
          _pendingEmail = data['email']?.toString() ?? email;
          _maskedEmail = data['maskedEmail']?.toString() ?? email;
          _devOtp = data['devOtp']?.toString();
          _infoMsg = data['message']?.toString();
          if (_devOtp != null) _otpCtrl.text = _devOtp!;
        });
        _startResendTimer();
        _otpFocus.requestFocus();
      } catch (e) {
        if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      } finally {
        if (mounted) setState(() => _loading = false);
      }
    } else {
      final identifier = _identifierCtrl.text.trim();
      final password = _passwordCtrl.text;
      if (identifier.isEmpty || password.isEmpty) {
        setState(() => _error = 'Gmail ID या मोबाइल नंबर और पासवर्ड दोनों डालें।');
        return;
      }

      setState(() => _loading = true);
      try {
        final data = await widget.api.loginStart(identifier: identifier, password: password);
        if (!mounted) return;
        setState(() {
          _otpStep = true;
          _pendingEmail = data['email']?.toString() ?? identifier;
          _maskedEmail = data['maskedEmail']?.toString() ?? _pendingEmail;
          _devOtp = data['devOtp']?.toString();
          _infoMsg = data['message']?.toString();
          if (_devOtp != null) _otpCtrl.text = _devOtp!;
        });
        _startResendTimer();
        _otpFocus.requestFocus();
      } catch (e) {
        if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      } finally {
        if (mounted) setState(() => _loading = false);
      }
    }
  }

  Future<void> _verifyOtp() async {
    final otp = _otpCtrl.text.trim();
    if (otp.length != 6) {
      setState(() => _error = 'कृपया Gmail पर आया 6 अंकों का OTP दर्ज करें।');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_isSignup) {
        await widget.api.signupVerify(
          name: _nameCtrl.text.trim(),
          email: _emailCtrl.text.trim().toLowerCase(),
          phone: _phoneCtrl.text.replaceAll(RegExp(r'\D'), ''),
          gender: _gender,
          password: _passwordCtrl.text,
          otp: otp,
        );
        final refCode = _referralCtrl.text.trim().toUpperCase();
        if (refCode.isNotEmpty) {
          try {
            await widget.api.saveCustomerSetup(
              name: _nameCtrl.text.trim(),
              gender: _gender,
              referralCode: refCode,
            );
          } catch (_) {}
        }
      } else {
        await widget.api.loginVerify(email: _pendingEmail, otp: otp);
      }
      if (!mounted) return;
      widget.onSuccess();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openForgotPasswordDialog() async {
    final idCtrl = TextEditingController(text: _identifierCtrl.text.trim());
    final otpCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    bool otpSent = false;
    bool busy = false;
    String pendingEmail = '';
    String? msg;
    String? err;

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Text('पासवर्ड रीसेट (Gmail OTP)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!otpSent) ...[
                  const Text(
                    'अपना Gmail ID या मोबाइल नंबर डालें — OTP आपकी रजिस्टर्ड Gmail पर जाएगा।',
                    style: TextStyle(fontSize: 12.5, color: AppTheme.textMuted),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: idCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Gmail ID या मोबाइल नंबर',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                  ),
                ] else ...[
                  if (msg != null)
                    Text(msg!, style: const TextStyle(fontSize: 12.5, color: Color(0xFF16A34A), fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  TextField(
                    controller: otpCtrl,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: 'Gmail OTP (6 अंक)',
                      counterText: '',
                      prefixIcon: Icon(Icons.pin_outlined),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'नया पासवर्ड (कम से कम 6 अक्षर)',
                      prefixIcon: Icon(Icons.lock_reset_outlined),
                    ),
                  ),
                ],
                if (err != null) ...[
                  const SizedBox(height: 8),
                  Text(err!, style: const TextStyle(color: AppTheme.danger, fontSize: 12, fontWeight: FontWeight.w700)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('रद्द करें')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _orange,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: busy
                  ? null
                  : () async {
                      setS(() {
                        busy = true;
                        err = null;
                      });
                      try {
                        if (!otpSent) {
                          final res = await widget.api.forgotPasswordStart(identifier: idCtrl.text.trim());
                          pendingEmail = res['email']?.toString() ?? idCtrl.text.trim();
                          msg = res['message']?.toString();
                          final dev = res['devOtp']?.toString();
                          if (dev != null) otpCtrl.text = dev;
                          setS(() => otpSent = true);
                        } else {
                          await widget.api.forgotPasswordReset(
                            email: pendingEmail,
                            otp: otpCtrl.text.trim(),
                            newPassword: passCtrl.text,
                          );
                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          if (mounted) widget.onSuccess();
                        }
                      } catch (e) {
                        setS(() => err = e.toString().replaceFirst('Exception: ', ''));
                      } finally {
                        if (ctx.mounted) setS(() => busy = false);
                      }
                    },
              child: busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(otpSent ? 'रीसेट करें व लॉगिन करें' : 'OTP भेजें', style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    );
    idCtrl.dispose();
    otpCtrl.dispose();
    passCtrl.dispose();
  }

  Widget _buildOtpBoxes() {
    final value = _otpCtrl.text;
    return GestureDetector(
      onTap: () => _otpFocus.requestFocus(),
      child: Stack(
        children: [
          Row(
            children: List.generate(6, (i) {
              final hasChar = i < value.length;
              final isFocused = i == value.length;
              return Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  margin: EdgeInsets.only(right: i < 5 ? 8 : 0),
                  height: 54,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isFocused ? _blue : (hasChar ? _blue.withValues(alpha: 0.5) : const Color(0xFFD5E2F2)),
                      width: isFocused ? 2.0 : 1.2,
                    ),
                    boxShadow: isFocused
                        ? [BoxShadow(color: _blue.withValues(alpha: 0.14), blurRadius: 8, offset: const Offset(0, 2))]
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    hasChar ? value[i] : '–',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: hasChar ? AppTheme.textDark : AppTheme.textMuted.withValues(alpha: 0.4),
                    ),
                  ),
                ),
              );
            }),
          ),
          Opacity(
            opacity: 0.0,
            child: TextField(
              controller: _otpCtrl,
              focusNode: _otpFocus,
              keyboardType: TextInputType.number,
              maxLength: 6,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(counterText: '', border: InputBorder.none),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(AppStrings s) {
    return Row(
      children: [
        if (_otpStep || widget.onBack != null)
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: _otpStep
                ? () => setState(() {
                      _otpStep = false;
                      _otpCtrl.clear();
                      _error = null;
                    })
                : widget.onBack,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFDDE7F3)),
              ),
              child: const Icon(Icons.arrow_back_rounded, size: 20, color: AppTheme.textDark),
            ),
          )
        else
          const SizedBox(width: 40),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFDDE7F3)),
          ),
          child: Row(
            children: [
              Image.asset('assets/images/chalogo_logo.png', width: 24, height: 24, fit: BoxFit.contain),
              const SizedBox(width: 6),
              const Text('Chalo', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: _blue)),
              const Text('Go', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: _orange)),
            ],
          ),
        ),
        const Spacer(),
        TextButton(
          onPressed: () => widget.api.setLanguage(s.isHi ? 'en' : 'hi'),
          style: TextButton.styleFrom(
            backgroundColor: Colors.white.withValues(alpha: 0.85),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: Size.zero,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: Text(s.isHi ? 'EN' : 'हिंदी', style: const TextStyle(color: AppTheme.textDark, fontWeight: FontWeight.w800, fontSize: 12.5)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.api.language);

    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              children: [
                _buildHeader(s),
                const SizedBox(height: 18),
                Expanded(
                  child: SingleChildScrollView(
                    child: _otpStep ? _buildOtpView(s) : _buildAuthView(s),
                  ),
                ),
                const SizedBox(height: 10),
                if (_error != null) ...[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE4E2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFDA29B)),
                    ),
                    child: Text(_error!, style: const TextStyle(color: AppTheme.danger, fontSize: 12.5, fontWeight: FontWeight.w700)),
                  ),
                ],
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _loading ? null : (_otpStep ? _verifyOtp : _submitStep1),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isSignup && !_otpStep ? _orange : _blue,
                      foregroundColor: Colors.white,
                      elevation: 2,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    child: _loading
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                _otpStep
                                    ? 'Verify and continue'
                                    : (_isSignup ? 'Proceed & Get OTP' : 'Get OTP'),
                                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900),
                              ),
                              const SizedBox(width: 8),
                              const Icon(Icons.arrow_forward_rounded, size: 19),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'By continuing, you agree to our Terms & Privacy Policy',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: AppTheme.textMuted.withValues(alpha: 0.9)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAuthView(AppStrings s) {
    final isDriver = widget.role == 'driver';
    final primaryAccent = isDriver ? _orange : _blue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isDriver)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: _orange.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _orange.withValues(alpha: 0.4)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.directions_car_rounded, size: 16, color: _orange),
                SizedBox(width: 6),
                Text('ChaloGo Partner', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: _orange)),
              ],
            ),
          ),
        // Hero Title (Customer vs Driver Partner)
        Text(
          _isSignup
              ? (isDriver ? 'Join as Driver Partner 🚀' : 'Create your account 🚀')
              : (isDriver ? 'Partner Login 🚗' : "Let's you in 👋"),
          style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w900, color: AppTheme.textDark, letterSpacing: -0.4),
        ),
        const SizedBox(height: 4),
        Text(
          _isSignup
              ? (isDriver
                  ? 'Register to start accepting rides and earning daily.'
                  : 'Complete your details to get started with ChaloGo.')
              : (isDriver
                  ? 'Welcome back Partner! Login with Gmail OTP or Google.'
                  : 'Welcome back! Login with Gmail OTP or Google.'),
          style: const TextStyle(fontSize: 13.5, color: AppTheme.textMuted, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 16),

        // Segmented Switch: Login | Sign Up
        LiquidGlassCard(
          radius: 16,
          opacity: 0.8,
          padding: const EdgeInsets.all(4),
          child: Row(
            children: [
              Expanded(
                child: _AuthTabBtn(active: !_isSignup, label: 'लॉगिन (Login)', activeColor: primaryAccent, onTap: () => _switchMode(false)),
              ),
              Expanded(
                child: _AuthTabBtn(active: _isSignup, label: 'साइनअप (Sign Up)', activeColor: isDriver ? _blue : _orange, onTap: () => _switchMode(true)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        LiquidGlassCard(
          radius: 22,
          opacity: 0.88,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!_isSignup) ...[
                const Text('GMAIL OR MOBILE NUMBER', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.textMuted, letterSpacing: 0.6)),
                const SizedBox(height: 6),
                TextField(
                  controller: _identifierCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    hintText: 'example@gmail.com या 9876543210',
                    prefixIcon: Icon(Icons.person_outline, color: _blue),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('PASSWORD', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.textMuted, letterSpacing: 0.6)),
                const SizedBox(height: 6),
                TextField(
                  controller: _passwordCtrl,
                  obscureText: _hidePassword,
                  decoration: InputDecoration(
                    hintText: 'Enter your password',
                    prefixIcon: const Icon(Icons.lock_outline, color: _blue),
                    suffixIcon: IconButton(
                      icon: Icon(_hidePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                      onPressed: () => setState(() => _hidePassword = !_hidePassword),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _openForgotPasswordDialog,
                    style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6), minimumSize: Size.zero),
                    child: const Text('पासवर्ड भूल गए? (Forgot Password?)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: _orange)),
                  ),
                ),
              ] else ...[
                const Text('YOUR NAME', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.textMuted, letterSpacing: 0.6)),
                const SizedBox(height: 5),
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(hintText: 'Enter your full name', prefixIcon: Icon(Icons.person_outline, color: _blue)),
                ),
                const SizedBox(height: 10),
                const Text('GMAIL ID', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.textMuted, letterSpacing: 0.6)),
                const SizedBox(height: 5),
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(hintText: 'example@gmail.com', prefixIcon: Icon(Icons.email_outlined, color: _blue)),
                ),
                const SizedBox(height: 10),
                const Text('MOBILE NUMBER', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.textMuted, letterSpacing: 0.6)),
                const SizedBox(height: 5),
                TextField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    hintText: '10-digit mobile number',
                    prefixText: '+91  ',
                    counterText: '',
                    prefixIcon: Icon(Icons.phone_outlined, color: _blue),
                  ),
                ),
                const SizedBox(height: 10),
                const Text('PASSWORD', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.textMuted, letterSpacing: 0.6)),
                const SizedBox(height: 5),
                TextField(
                  controller: _passwordCtrl,
                  obscureText: _hidePassword,
                  decoration: InputDecoration(
                    hintText: 'Min 6 characters',
                    prefixIcon: const Icon(Icons.lock_outline, color: _blue),
                    suffixIcon: IconButton(
                      icon: Icon(_hidePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                      onPressed: () => setState(() => _hidePassword = !_hidePassword),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('GENDER', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.textMuted, letterSpacing: 0.6)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (final g in [('male', 'Male'), ('female', 'Female'), ('other', 'Other')])
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: g.$1 != 'other' ? 8 : 0),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => setState(() => _gender = g.$1),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              decoration: BoxDecoration(
                                color: _gender == g.$1 ? _blue.withValues(alpha: 0.08) : Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: _gender == g.$1 ? _blue : const Color(0xFFD5E2F2),
                                  width: _gender == g.$1 ? 1.8 : 1.0,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                g.$2,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: _gender == g.$1 ? _blue : AppTheme.textDark,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                CheckboxListTile(
                  value: _hasReferral,
                  onChanged: (v) => setState(() => _hasReferral = v ?? false),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: _orange,
                  dense: true,
                  title: const Text('Have a referral code?', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.textDark)),
                ),
                if (_hasReferral) ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _referralCtrl,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            hintText: 'CHALO123',
                            prefixIcon: Icon(Icons.card_giftcard_rounded, color: _orange),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _orange,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () async {
                          final code = _referralCtrl.text.trim().toUpperCase();
                          if (code.isEmpty) return;
                          try {
                            final r = await widget.api.validateReferralCode(code);
                            if (!mounted) return;
                            setState(() {
                              _referralValid = r['valid'] == true;
                              _referralMsg = _referralValid ? '✅ मान्य कोड! बोनस लागू होगा।' : '❌ अमान्य कोड।';
                            });
                          } catch (_) {
                            if (!mounted) return;
                            setState(() {
                              _referralValid = false;
                              _referralMsg = '❌ कोड जाँचा नहीं जा सका।';
                            });
                          }
                        },
                        child: const Text('लागू करें', style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                  if (_referralMsg != null) ...[
                    const SizedBox(height: 5),
                    Text(_referralMsg!, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _referralValid ? const Color(0xFF16A34A) : AppTheme.danger)),
                  ],
                ],
              ],
            ],
          ),
        ),

        if (!_isSignup) ...[
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton(
              onPressed: _googleLoading ? null : _signInWithGoogle,
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: 0.94),
                side: const BorderSide(color: Color(0xFFD5E2F2)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: _googleLoading
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.g_mobiledata_rounded, size: 28, color: Color(0xFFDB4437)),
                        SizedBox(width: 4),
                        Text('Google अकाउंट से लॉगिन करें', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                      ],
                    ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildOtpView(AppStrings s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Center(
          child: Container(
            width: 78,
            height: 78,
            decoration: BoxDecoration(
              color: _blue.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.verified_user_rounded, size: 42, color: _blue),
          ),
        ),
        const SizedBox(height: 20),
        const Text('Verify your code 🛡️', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppTheme.textDark)),
        const SizedBox(height: 6),
        RichText(
          text: TextSpan(
            style: const TextStyle(fontSize: 13.5, color: AppTheme.textMuted),
            children: [
              const TextSpan(text: 'Enter the 6-digit code sent to '),
              TextSpan(text: _maskedEmail, style: const TextStyle(fontWeight: FontWeight.w800, color: _blue)),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const Text('ONE-TIME PASSCODE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.textMuted, letterSpacing: 0.6)),
        const SizedBox(height: 10),
        _buildOtpBoxes(),
        if (_devOtp != null) ...[
          const SizedBox(height: 14),
          FigmaInfoBanner(
            icon: Icons.info_outline,
            background: AppTheme.warningBg,
            text: '${_infoMsg ?? "टेस्ट OTP"} · कोड: $_devOtp',
          ),
        ],
        const SizedBox(height: 18),
        Center(
          child: _resendSec > 0
              ? Text('Resend OTP in ${_resendSec}s', style: const TextStyle(fontSize: 13, color: AppTheme.textMuted, fontWeight: FontWeight.w700))
              : TextButton(
                  onPressed: _loading ? null : _submitStep1,
                  child: const Text("Didn't receive the code? Resend code", style: TextStyle(fontSize: 13, color: _blue, fontWeight: FontWeight.w800)),
                ),
        ),
      ],
    );
  }
}

class _AuthTabBtn extends StatelessWidget {
  final bool active;
  final String label;
  final Color activeColor;
  final VoidCallback onTap;

  const _AuthTabBtn({required this.active, required this.label, required this.activeColor, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: active ? activeColor : Colors.transparent,
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: active ? Colors.white : AppTheme.textDark),
        ),
      ),
    );
  }
}
