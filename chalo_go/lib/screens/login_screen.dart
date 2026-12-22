import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

/// Exact Figma Mobile Login (`2:138`) & Verify OTP (`2:142`) flow.
/// Keeps real Firebase Phone Auth + Render server verification + Offline Demo toggle.
class LoginScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback onSuccess;
  final VoidCallback onNeedsProfile;
  final VoidCallback? onBack;

  const LoginScreen({
    super.key,
    required this.api,
    required this.onSuccess,
    required this.onNeedsProfile,
    this.onBack,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phoneCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _otpFocus = FocusNode();
  bool _otpSent = false;
  bool _loading = false;
  String? _devOtp;
  String? _verificationId;
  int? _resendToken;
  String? _error;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _otpCtrl.dispose();
    _otpFocus.dispose();
    super.dispose();
  }

  Future<void> _completeWithFirebaseUser(User? fbUser) async {
    if (fbUser == null) throw Exception('Firebase लॉगिन पूरा नहीं हुआ।');
    final idToken = await fbUser.getIdToken(true);
    if (idToken == null || idToken.isEmpty) {
      throw Exception('Firebase ID टोकन प्राप्त नहीं हुआ।');
    }
    final isNew = await widget.api.firebaseLogin(idToken: idToken);
    if (!mounted) return;
    if (isNew || widget.api.user?.name == null || widget.api.user?.termsAccepted == false) {
      widget.onNeedsProfile();
    } else {
      widget.onSuccess();
    }
  }

  String _mapFirebaseError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-phone-number':
        return 'अमान्य मोबाइल नंबर। कृपया सही 10 अंकों का नंबर दर्ज करें।';
      case 'too-many-requests':
        return 'बहुत अधिक प्रयास हुए। कृपया कुछ देर बाद दोबारा कोशिश करें।';
      case 'invalid-verification-code':
        return 'गलत OTP। कृपया 6 अंकों का सही कोड जाँचें।';
      case 'session-expired':
        return 'OTP की समय-सीमा समाप्त हो गई। कृपया नया कोड भेजें।';
      case 'network-request-failed':
        return 'इंटरनेट कनेक्शन उपलब्ध नहीं है।';
      default:
        return e.message ?? 'OTP सत्यापन में समस्या आई (${e.code})।';
    }
  }

  Future<void> _sendOtp() async {
    final phone = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    if (phone.length != 10) {
      setState(() => _error = 'कृपया 10 अंकों का सही मोबाइल नंबर दर्ज करें।');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _devOtp = null;
    });

    if (!widget.api.demoMode && widget.api.firebaseReady) {
      try {
        await FirebaseAuth.instance.verifyPhoneNumber(
          phoneNumber: '+91$phone',
          forceResendingToken: _resendToken,
          timeout: const Duration(seconds: 60),
          verificationCompleted: (PhoneAuthCredential credential) async {
            try {
              final userCred = await FirebaseAuth.instance.signInWithCredential(credential);
              await _completeWithFirebaseUser(userCred.user);
            } on FirebaseAuthException catch (e) {
              if (mounted) setState(() => _error = _mapFirebaseError(e));
            } catch (e) {
              if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
            } finally {
              if (mounted) setState(() => _loading = false);
            }
          },
          verificationFailed: (FirebaseAuthException e) {
            if (mounted) {
              setState(() {
                _error = _mapFirebaseError(e);
                _loading = false;
              });
            }
          },
          codeSent: (String verificationId, int? resendToken) {
            if (mounted) {
              setState(() {
                _verificationId = verificationId;
                _resendToken = resendToken;
                _otpSent = true;
                _loading = false;
              });
              _otpFocus.requestFocus();
            }
          },
          codeAutoRetrievalTimeout: (String verificationId) {
            _verificationId = verificationId;
          },
        );
      } catch (e) {
        if (mounted) {
          setState(() {
            _error = e.toString().replaceFirst('Exception: ', '');
            _loading = false;
          });
        }
      }
      return;
    }

    try {
      final devCode = await widget.api.requestOtp(phone);
      setState(() {
        _otpSent = true;
        _devOtp = devCode;
        if (devCode != null) _otpCtrl.text = devCode;
      });
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _verify() async {
    final phone = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    final otp = _otpCtrl.text.trim();
    if (otp.length != 6) {
      setState(() => _error = '6 अंकों का कोड दर्ज करें।');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });

    if (!widget.api.demoMode && widget.api.firebaseReady && _verificationId != null) {
      try {
        final credential = PhoneAuthProvider.credential(
          verificationId: _verificationId!,
          smsCode: otp,
        );
        final userCred = await FirebaseAuth.instance.signInWithCredential(credential);
        await _completeWithFirebaseUser(userCred.user);
      } on FirebaseAuthException catch (e) {
        if (mounted) setState(() => _error = _mapFirebaseError(e));
      } catch (e) {
        if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      } finally {
        if (mounted) setState(() => _loading = false);
      }
      return;
    }

    try {
      final isNew = await widget.api.verifyOtp(phone, otp);
      if (isNew || widget.api.user?.name == null || widget.api.user?.termsAccepted == false) {
        widget.onNeedsProfile();
      } else {
        widget.onSuccess();
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showServerDialog(AppStrings s) {
    final ctrl = TextEditingController(text: widget.api.baseUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceBg,
        title: Text(s.isHi ? 'सर्वर URL सेट करें' : 'Configure Server URL'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: 'API Server URL',
            hintText: 'https://chalo-go-api.onrender.com',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.isHi ? 'रद्द करें' : 'Cancel')),
          ElevatedButton(
            onPressed: () async {
              final url = ctrl.text.trim();
              if (url.isEmpty) return;
              await widget.api.setServerUrl(url);
              widget.api.setDemoMode(false);
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              try {
                await widget.api.checkServerHealth();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(s.isHi ? '✅ सर्वर से कनेक्ट हो गया!' : '✅ Connected to server!'),
                      backgroundColor: AppTheme.primaryGreen,
                    ),
                  );
                }
              } catch (_) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(s.isHi ? '⚠️ इस URL पर सर्वर उपलब्ध नहीं है।' : '⚠️ Server unreachable.'),
                      backgroundColor: AppTheme.danger,
                    ),
                  );
                }
              }
            },
            child: Text(s.isHi ? 'सेव और जांचें' : 'Save & Test'),
          ),
        ],
      ),
    );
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
              final isFocused = i == value.length && _otpFocus.hasFocus;
              return Expanded(
                child: Container(
                  margin: EdgeInsets.only(right: i < 5 ? 7 : 0),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isFocused ? AppTheme.primaryGreen : AppTheme.cardBorder,
                      width: isFocused ? 1.6 : 1,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    hasChar ? value[i] : '–',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: hasChar ? AppTheme.textDark : AppTheme.textMuted.withValues(alpha: 0.45),
                    ),
                  ),
                ),
              );
            }),
          ),
          // Transparent real input capturing keyboard input seamlessly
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

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.api.language);
    final rawPhone = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    final maskedPhone = rawPhone.length == 10
        ? '+91 ${rawPhone.substring(0, 2)}••• ••${rawPhone.substring(7)}'
        : '+91 $rawPhone';

    return Scaffold(
      backgroundColor: AppTheme.surfaceBg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FigmaTopBar(
                eyebrow: _otpSent
                    ? (s.isHi ? '04  /  मोबाइल सत्यापन' : '04  /  Verify OTP')
                    : (s.isHi ? '03  /  मोबाइल लॉगिन' : '03  /  Mobile Login'),
                onBack: _otpSent
                    ? () => setState(() {
                          _otpSent = false;
                          _otpCtrl.clear();
                          _error = null;
                        })
                    : widget.onBack,
                trailing: TextButton(
                  onPressed: () => widget.api.setLanguage(s.isHi ? 'en' : 'hi'),
                  child: Text(
                    s.isHi ? 'EN' : 'हिंदी',
                    style: const TextStyle(color: AppTheme.textDark, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _otpSent
                            ? (s.isHi ? 'कोड डालें' : 'Enter Code')
                            : (s.isHi ? 'अपना मोबाइल नंबर डालें' : 'Enter your mobile number'),
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textDark,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _otpSent
                            ? (s.isHi
                                ? '$maskedPhone पर 6 अंकों का कोड भेजा गया है।'
                                : 'A 6-digit code was sent to $maskedPhone.')
                            : (s.isHi
                                ? 'नंबर की पुष्टि के लिए आपको SMS से कोड भेजेंगे।'
                                : 'We will send a verification code via SMS.'),
                        style: const TextStyle(fontSize: 14, color: AppTheme.textMuted, height: 1.4),
                      ),
                      const SizedBox(height: 22),
                      if (!_otpSent) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(color: AppTheme.cardBorder),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.phone_outlined, size: 20, color: AppTheme.textMuted),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: _phoneCtrl,
                                  keyboardType: TextInputType.phone,
                                  maxLength: 10,
                                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.textDark),
                                  decoration: InputDecoration(
                                    labelText: s.isHi ? 'मोबाइल नंबर' : 'Mobile number',
                                    prefixText: '+91  ',
                                    counterText: '',
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    filled: false,
                                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        FigmaInfoBanner(
                          icon: Icons.verified_user_outlined,
                          text: s.isHi
                              ? 'कोड भेजकर आप सेवा की शर्तें और गोपनीयता नीति स्वीकार करते हैं।'
                              : 'By sending the code you accept our Terms & Privacy Policy.',
                        ),
                      ] else ...[
                        _buildOtpBoxes(),
                        const SizedBox(height: 14),
                        if (_devOtp != null)
                          FigmaInfoBanner(
                            icon: Icons.info_outline,
                            background: AppTheme.warningBg,
                            text: '${s.demoModeNote} OTP: $_devOtp',
                          )
                        else
                          FigmaInfoBanner(
                            icon: Icons.schedule_rounded,
                            text: s.isHi
                                ? 'कोड नहीं मिला? नंबर बदलें या कुछ देर बाद फिर भेजें।'
                                : 'Did not receive code? Change number or resend shortly.',
                          ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEE4E2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _error!,
                            style: const TextStyle(color: AppTheme.danger, fontSize: 12.5, height: 1.35),
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Switch(
                            value: widget.api.demoMode,
                            activeThumbColor: AppTheme.primaryGreen,
                            onChanged: widget.api.setDemoMode,
                          ),
                          Expanded(
                            child: Text(
                              s.isHi ? 'ऑफ़लाइन डेमो मोड' : 'Offline Demo Mode',
                              style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => _showServerDialog(s),
                            icon: const Icon(Icons.dns_rounded, size: 15, color: AppTheme.primaryGreen),
                            label: Text(
                              s.isHi ? 'सर्वर' : 'Server',
                              style: const TextStyle(fontSize: 12, color: AppTheme.primaryGreen, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              FigmaPrimaryButton(
                label: _otpSent
                    ? (s.isHi ? 'नंबर सत्यापित करें' : 'Verify Number')
                    : (s.isHi ? 'कोड भेजें' : 'Send Code'),
                loading: _loading,
                onPressed: _otpSent ? _verify : _sendOtp,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
