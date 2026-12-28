import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

/// Clean Gmail-First OTP Login Screen for BOTH Customer & Driver Partner:
///  Step 1: Enter ONLY Gmail / Email ID -> Get OTP
///  Step 2: Enter ONLY 6-digit OTP from Gmail -> Verify & Continue
///  Step 3: New users automatically go to Profile Setup (Name, Number, Gender, Referral Code)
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

  bool _otpStep = false;
  bool _loading = false;

  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _otpFocus = FocusNode();

  String _email = '';
  String _infoMsg = '';
  String? _devOtp;
  String? _error;

  Timer? _resendTimer;
  int _resendSec = 0;

  bool get _isDriver => widget.role == 'driver';
  Color get _accent => _isDriver ? _orange : _blue;

  @override
  void dispose() {
    _resendTimer?.cancel();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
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

  Future<void> _sendOtp() async {
    final email = _emailCtrl.text.trim().toLowerCase();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      setState(() => _error = 'कृपया सही Gmail / Email ID दर्ज करें।');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _devOtp = null;
    });
    try {
      final res = await widget.api.sendEmailOtp(email);
      if (!mounted) return;
      final dev = res['devOtp']?.toString();
      setState(() {
        _email = email;
        _otpStep = true;
        _devOtp = dev;
        _infoMsg = res['message']?.toString() ?? 'आपके Gmail पर 6 अंकों का OTP भेजा गया है।';
        if (dev != null && dev.isNotEmpty) _otpCtrl.text = dev;
      });
      _startResendTimer();
      _otpFocus.requestFocus();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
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
      final needsProfile = await widget.api.verifyEmailOtp(
        email: _email,
        otp: otp,
        phone: '',
        name: _email.split('@').first,
        gender: 'male',
      );
      if (!mounted) return;
      if (needsProfile) {
        widget.onNeedsProfile();
      } else {
        widget.onSuccess();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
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
                      color: isFocused ? _accent : (hasChar ? _accent.withValues(alpha: 0.55) : const Color(0xFFD5E2F2)),
                      width: isFocused ? 2.0 : 1.2,
                    ),
                    boxShadow: isFocused
                        ? [BoxShadow(color: _accent.withValues(alpha: 0.14), blurRadius: 8, offset: const Offset(0, 2))]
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
                const SizedBox(height: 22),
                Expanded(
                  child: SingleChildScrollView(
                    child: _otpStep
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Center(
                                child: Container(
                                  width: 76,
                                  height: 76,
                                  decoration: BoxDecoration(
                                    color: _accent.withValues(alpha: 0.12),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(Icons.mark_email_read_rounded, size: 40, color: _accent),
                                ),
                              ),
                              const SizedBox(height: 18),
                              Text(
                                _isDriver ? 'Verify your Gmail' : 'Verify your code 🛡️',
                                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppTheme.textDark),
                              ),
                              const SizedBox(height: 6),
                              Text(_infoMsg, style: const TextStyle(fontSize: 13.5, color: AppTheme.textMuted, fontWeight: FontWeight.w600)),
                              const SizedBox(height: 20),
                              const Text('GMAIL OTP (6 अंक)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.textMuted, letterSpacing: 0.6)),
                              const SizedBox(height: 8),
                              _buildOtpBoxes(),
                              if (_devOtp != null) ...[
                                const SizedBox(height: 12),
                                FigmaInfoBanner(icon: Icons.info_outline, background: AppTheme.warningBg, text: 'टेस्ट OTP कोड: $_devOtp'),
                              ],
                              const SizedBox(height: 16),
                              Center(
                                child: _resendSec > 0
                                    ? Text('Resend OTP in ${_resendSec}s', style: const TextStyle(fontSize: 13, color: AppTheme.textMuted, fontWeight: FontWeight.w700))
                                    : TextButton(
                                        onPressed: _loading ? null : _sendOtp,
                                        child: Text("Didn't receive the code? Resend code", style: TextStyle(fontSize: 13, color: _accent, fontWeight: FontWeight.w800)),
                                      ),
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (_isDriver)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
                                      Text('ChaloGo Partner', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: _orange)),
                                    ],
                                  ),
                                ),
                              Text(
                                _isDriver ? 'Partner Login 🚗' : "Let's you in 👋",
                                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: AppTheme.textDark, letterSpacing: -0.4),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _isDriver
                                    ? "Enter your Gmail ID — we'll send a 6-digit OTP to verify."
                                    : "Enter your Gmail ID — we'll send a 6-digit OTP straight to your Gmail.",
                                style: const TextStyle(fontSize: 14, color: AppTheme.textMuted, fontWeight: FontWeight.w500),
                              ),
                              const SizedBox(height: 24),
                              LiquidGlassCard(
                                radius: 20,
                                opacity: 0.9,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('GMAIL / EMAIL ID', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.textMuted, letterSpacing: 0.6)),
                                    const SizedBox(height: 8),
                                    TextField(
                                      controller: _emailCtrl,
                                      keyboardType: TextInputType.emailAddress,
                                      autofocus: true,
                                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                                      decoration: InputDecoration(
                                        hintText: 'example@gmail.com',
                                        prefixIcon: Icon(Icons.email_outlined, color: _accent),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              const FigmaInfoBanner(
                                icon: Icons.verified_user_outlined,
                                text: 'OTP सीधे आपके Gmail पर आएगा — बिल्कुल तेज़, सुरक्षित और बिना किसी एरर के।',
                              ),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 10),
                if (_error != null)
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
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    onPressed: _loading ? null : (_otpStep ? _verifyOtp : _sendOtp),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accent,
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
                                _otpStep ? 'Verify & Continue' : 'Get OTP',
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                              ),
                              const SizedBox(width: 8),
                              const Icon(Icons.arrow_forward_rounded, size: 20),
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
}
