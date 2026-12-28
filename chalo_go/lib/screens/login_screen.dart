import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

/// Clean Phone-First WhatsApp OTP Login Screen for BOTH Customer & Driver Partner:
///  Step 1: Enter ONLY 10-digit Mobile Number (+91) -> Get OTP
///  Step 2: Enter 6-digit OTP sent to WhatsApp -> Verify & Continue
///  Step 3: New users automatically go to Profile Setup (Customer or Driver)
///          to enter Name, Gender, City, Referral Code, etc.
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

  final _phoneCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _otpFocus = FocusNode();

  String _phone = '';
  String? _devOtp;
  String? _error;

  Timer? _resendTimer;
  int _resendSec = 0;

  bool get _isDriver => widget.role == 'driver';
  Color get _accent => _isDriver ? _orange : _blue;

  @override
  void dispose() {
    _resendTimer?.cancel();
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
    final digits = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 10) {
      setState(() => _error = 'कृपया 10 अंकों का सही मोबाइल नंबर दर्ज करें।');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _devOtp = null;
    });
    try {
      final devOtp = await widget.api.requestOtp(digits);
      if (!mounted) return;
      setState(() {
        _phone = digits;
        _otpStep = true;
        _devOtp = devOtp;
        if (devOtp != null && devOtp.isNotEmpty) {
          _otpCtrl.text = devOtp;
        }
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
      setState(() => _error = 'कृपया 6 अंकों का OTP दर्ज करें।');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final needsProfile = await widget.api.verifyOtp(_phone, otp);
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
                  height: 56,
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
    final masked = _phone.length == 10 ? '+91 ******${_phone.substring(6)}' : '+91 $_phone';

    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              children: [
                _buildHeader(s),
                const SizedBox(height: 24),
                Expanded(
                  child: SingleChildScrollView(
                    child: _otpStep
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Center(
                                child: Container(
                                  width: 80,
                                  height: 80,
                                  decoration: BoxDecoration(
                                    color: _accent.withValues(alpha: 0.12),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(Icons.verified_user_rounded, size: 42, color: _accent),
                                ),
                              ),
                              const SizedBox(height: 22),
                              Text(
                                _isDriver ? 'Verify your number' : 'Verify your code 🛡️',
                                style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w900, color: AppTheme.textDark),
                              ),
                              const SizedBox(height: 6),
                              RichText(
                                text: TextSpan(
                                  style: const TextStyle(fontSize: 14, color: AppTheme.textMuted),
                                  children: [
                                    const TextSpan(text: 'Enter the 6-digit OTP sent to your WhatsApp '),
                                    TextSpan(text: masked, style: TextStyle(fontWeight: FontWeight.w900, color: _accent)),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 24),
                              const Text('ONE-TIME PASSCODE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.textMuted, letterSpacing: 0.6)),
                              const SizedBox(height: 10),
                              _buildOtpBoxes(),
                              if (_devOtp != null) ...[
                                const SizedBox(height: 14),
                                FigmaInfoBanner(
                                  icon: Icons.info_outline,
                                  background: AppTheme.warningBg,
                                  text: 'टेस्ट OTP कोड: $_devOtp',
                                ),
                              ],
                              const SizedBox(height: 20),
                              Center(
                                child: _resendSec > 0
                                    ? Text('Resend OTP in ${_resendSec}s', style: const TextStyle(fontSize: 13.5, color: AppTheme.textMuted, fontWeight: FontWeight.w700))
                                    : TextButton(
                                        onPressed: _loading ? null : _sendOtp,
                                        child: Text("Didn't receive the code? Resend code", style: TextStyle(fontSize: 13.5, color: _accent, fontWeight: FontWeight.w800)),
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
                                _isDriver ? 'Enter your\nPhone Number\nto Partner' : "Let's you in 👋",
                                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: AppTheme.textDark, height: 1.15, letterSpacing: -0.4),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _isDriver
                                    ? "We'll send a 6-digit OTP on your WhatsApp to verify your number."
                                    : "Enter your mobile number — we'll send a 6-digit OTP on WhatsApp.",
                                style: const TextStyle(fontSize: 14, color: AppTheme.textMuted, fontWeight: FontWeight.w500),
                              ),
                              const SizedBox(height: 24),
                              LiquidGlassCard(
                                radius: 20,
                                opacity: 0.9,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('MOBILE NUMBER', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.textMuted, letterSpacing: 0.6)),
                                    const SizedBox(height: 8),
                                    TextField(
                                      controller: _phoneCtrl,
                                      keyboardType: TextInputType.phone,
                                      maxLength: 10,
                                      autofocus: true,
                                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 1.0),
                                      decoration: InputDecoration(
                                        hintText: 'Enter 10-digit number',
                                        counterText: '',
                                        prefixIcon: Padding(
                                          padding: const EdgeInsets.only(left: 14, right: 8),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Text('🇮🇳  +91', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppTheme.textDark)),
                                              const SizedBox(width: 8),
                                              Container(width: 1, height: 22, color: const Color(0xFFD5E2F2)),
                                            ],
                                          ),
                                        ),
                                        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              const FigmaInfoBanner(
                                icon: Icons.chat_rounded,
                                text: 'OTP आपके WhatsApp नंबर पर आएगा। नए यूज़र से सत्यापन के बाद नाम और अन्य जानकारी पूछी जाएगी।',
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
