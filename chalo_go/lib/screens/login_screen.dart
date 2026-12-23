import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

/// Enhanced Login Screen supporting:
///  1. Mobile Number + SMS OTP (Firebase Phone Auth / Pilot Demo)
///  2. Gmail / Email OTP (with mandatory 10-digit mobile number, Name & Gender!)
///  3. Google Sign-In button (Firebase Google Auth -> redirects to ProfileSetup for mandatory mobile/gender!)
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
  // Default to Gmail OTP (1) — mobile SMS OTP is NOT required, only Gmail OTP + mandatory phone number!
  int _tab = 1;

  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _otpFocus = FocusNode();
  String _gender = 'male';

  bool _otpSent = false;
  bool _loading = false;
  bool _googleLoading = false;
  String? _devOtp;
  String? _verificationId;
  int? _resendToken;
  String? _error;
  String? _infoMsg;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _nameCtrl.dispose();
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
    if (isNew || widget.api.user?.name == null || widget.api.user?.gender == null || widget.api.user?.termsAccepted == false) {
      widget.onNeedsProfile();
    } else {
      widget.onSuccess();
    }
  }

  Future<void> _signInWithGoogle() async {
    if (widget.api.demoMode) {
      widget.api.user = null;
      setState(() => _error = 'Google लॉगिन के लिए ऑफ़लाइन डेमो मोड बंद करें।');
      return;
    }
    setState(() {
      _googleLoading = true;
      _error = null;
      _infoMsg = null;
    });
    try {
      await GoogleSignIn.instance.initialize();
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw Exception('Google टोकन प्राप्त नहीं हुआ। कृपया Firebase Console में Google Sign-In चालू करें।');
      }
      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final userCred = await FirebaseAuth.instance.signInWithCredential(credential);
      final fbToken = await userCred.user?.getIdToken(true);
      if (fbToken == null || fbToken.isEmpty) {
        throw Exception('Firebase Google टोकन प्राप्त नहीं हुआ।');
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
        _error = msg.contains('canceled') || msg.contains('cancelled')
            ? 'Google लॉगिन रद्द किया गया।'
            : 'Google लॉगिन शुरू नहीं हो सका। सुनिश्चित करें कि Firebase में Google Sign-In चालू है।\n($msg)';
      });
    } finally {
      if (mounted) setState(() => _googleLoading = false);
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
    setState(() {
      _error = null;
      _infoMsg = null;
      _devOtp = null;
    });

    // Tab 1: Gmail / Email OTP
    if (_tab == 1) {
      final email = _emailCtrl.text.trim();
      final phone = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
      if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
        setState(() => _error = 'कृपया सही Gmail / Email ID दर्ज करें।');
        return;
      }
      if (phone.length != 10) {
        setState(() => _error = 'कृपया 10 अंकों का सही मोबाइल नंबर दर्ज करें (अनिवार्य)।');
        return;
      }
      if (_nameCtrl.text.trim().isEmpty) {
        setState(() => _error = 'कृपया अपना पूरा नाम लिखें।');
        return;
      }
      setState(() => _loading = true);
      try {
        final data = await widget.api.sendEmailOtp(email);
        if (!mounted) return;
        setState(() {
          _otpSent = true;
          _devOtp = data['devOtp']?.toString();
          _infoMsg = data['message']?.toString();
          if (_devOtp != null) _otpCtrl.text = _devOtp!;
        });
        _otpFocus.requestFocus();
      } catch (e) {
        if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      } finally {
        if (mounted) setState(() => _loading = false);
      }
      return;
    }

    // Tab 0: Mobile OTP (original Firebase flow)
    final phone = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    if (phone.length != 10) {
      setState(() => _error = 'कृपया 10 अंकों का सही मोबाइल नंबर दर्ज करें।');
      return;
    }
    setState(() => _loading = true);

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

    if (_tab == 1) {
      try {
        final needsProfile = await widget.api.verifyEmailOtp(
          email: _emailCtrl.text.trim(),
          otp: otp,
          phone: phone,
          name: _nameCtrl.text.trim(),
          gender: _gender,
        );
        if (!mounted) return;
        if (needsProfile) {
          widget.onNeedsProfile();
        } else {
          widget.onSuccess();
        }
      } catch (e) {
        if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      } finally {
        if (mounted) setState(() => _loading = false);
      }
      return;
    }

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
      if (isNew || widget.api.user?.name == null || widget.api.user?.gender == null || widget.api.user?.termsAccepted == false) {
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
                      color: isFocused ? const Color(0xFF006BD6) : AppTheme.cardBorder,
                      width: isFocused ? 1.8 : 1,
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

    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FigmaTopBar(
                  eyebrow: _otpSent
                      ? (s.isHi ? '04  /  Gmail सत्यापन' : '04  /  Verify Email OTP')
                      : (s.isHi ? '03  /  लॉगिन' : '03  /  Login'),
                  onBack: _otpSent
                      ? () => setState(() {
                            _otpSent = false;
                            _otpCtrl.clear();
                            _error = null;
                            _infoMsg = null;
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
                const SizedBox(height: 14),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Container(
                                width: 48,
                                height: 48,
                                color: Colors.white,
                                padding: const EdgeInsets.all(4),
                                child: Image.asset('assets/images/chalogo_logo.png', fit: BoxFit.contain),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                _otpSent
                                    ? (s.isHi ? 'Gmail OTP कोड डालें' : 'Enter Gmail OTP')
                                    : (_tab == 1
                                        ? (s.isHi ? 'Gmail और मोबाइल से लॉगिन' : 'Login with Gmail & Mobile')
                                        : (s.isHi ? 'अपना मोबाइल नंबर डालें' : 'Enter your mobile number')),
                                style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900, color: AppTheme.textDark),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        if (!_otpSent) ...[
                          // Switch: Mobile OTP <-> Gmail OTP
                          LiquidGlassCard(
                            radius: 16,
                            opacity: 0.72,
                            padding: const EdgeInsets.all(4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _AuthTabBtn(
                                    active: _tab == 1,
                                    label: 'Gmail पर OTP (मुख्य)',
                                    onTap: () => setState(() {
                                      _tab = 1;
                                      _error = null;
                                    }),
                                  ),
                                ),
                                Expanded(
                                  child: _AuthTabBtn(
                                    active: _tab == 0,
                                    label: 'मोबाइल SMS',
                                    onTap: () => setState(() {
                                      _tab = 0;
                                      _error = null;
                                    }),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          LiquidGlassCard(
                            radius: 22,
                            opacity: 0.80,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (_tab == 1) ...[
                                  TextField(
                                    controller: _nameCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'पूरा नाम *',
                                      prefixIcon: Icon(Icons.person_outline, color: AppTheme.textMuted),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  TextField(
                                    controller: _emailCtrl,
                                    keyboardType: TextInputType.emailAddress,
                                    decoration: const InputDecoration(
                                      labelText: 'Gmail / Email ID *',
                                      hintText: 'example@gmail.com',
                                      prefixIcon: Icon(Icons.email_outlined, color: AppTheme.textMuted),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                ],
                                TextField(
                                  controller: _phoneCtrl,
                                  keyboardType: TextInputType.phone,
                                  maxLength: 10,
                                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.textDark),
                                  decoration: InputDecoration(
                                    labelText: _tab == 1 ? 'मोबाइल नंबर (OTP ज़रूरी नहीं) *' : 'मोबाइल नंबर',
                                    prefixText: '+91  ',
                                    counterText: '',
                                    prefixIcon: const Icon(Icons.phone_outlined, color: AppTheme.textMuted),
                                  ),
                                ),
                                if (_tab == 1) ...[
                                  const SizedBox(height: 12),
                                  const Text('लिंग (Gender) *', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.textDark)),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      for (final g in [('male', 'पुरुष'), ('female', 'महिला'), ('other', 'अन्य')])
                                        ChoiceChip(
                                          label: Text(g.$2),
                                          selected: _gender == g.$1,
                                          selectedColor: const Color(0xFF006BD6),
                                          labelStyle: TextStyle(
                                            color: _gender == g.$1 ? Colors.white : AppTheme.textDark,
                                            fontWeight: FontWeight.w700,
                                          ),
                                          onSelected: (_) => setState(() => _gender = g.$1),
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Google Sign-In Button
                          SizedBox(
                            width: double.infinity,
                            height: 50,
                            child: OutlinedButton(
                              onPressed: _googleLoading ? null : _signInWithGoogle,
                              style: OutlinedButton.styleFrom(
                                backgroundColor: Colors.white.withValues(alpha: 0.92),
                                side: const BorderSide(color: AppTheme.cardBorder),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              child: _googleLoading
                                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                                  : const Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.g_mobiledata_rounded, size: 28, color: Color(0xFFDB4437)),
                                        SizedBox(width: 4),
                                        Text(
                                          'Google अकाउंट से लॉगिन करें',
                                          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ] else ...[
                          LiquidGlassCard(
                            radius: 22,
                            opacity: 0.85,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _tab == 1
                                      ? '${_emailCtrl.text.trim()} पर 6 अंकों का कोड भेजा गया।'
                                      : '+91 ${_phoneCtrl.text.trim()} पर 6 अंकों का कोड भेजा गया।',
                                  style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
                                ),
                                const SizedBox(height: 14),
                                _buildOtpBoxes(),
                                if (_devOtp != null) ...[
                                  const SizedBox(height: 12),
                                  FigmaInfoBanner(
                                    icon: Icons.info_outline,
                                    background: AppTheme.warningBg,
                                    text: '${_infoMsg ?? "टेस्ट OTP"} · कोड: $_devOtp',
                                  ),
                                ],
                              ],
                            ),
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
                            child: Text(_error!, style: const TextStyle(color: AppTheme.danger, fontSize: 12.5, height: 1.35)),
                          ),
                        ],

                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Switch(
                              value: widget.api.demoMode,
                              activeThumbColor: const Color(0xFF006BD6),
                              onChanged: widget.api.setDemoMode,
                            ),
                            Expanded(
                              child: Text(
                                s.isHi ? 'ऑफ़लाइन डेमो मोड' : 'Offline Demo Mode',
                                style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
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
                      ? (s.isHi ? 'सत्यापित करें' : 'Verify Code')
                      : (_tab == 1
                          ? (s.isHi ? 'Gmail पर OTP भेजें' : 'Send Gmail OTP')
                          : (s.isHi ? 'कोड भेजें' : 'Send Code')),
                  loading: _loading,
                  onPressed: _otpSent ? _verify : _sendOtp,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthTabBtn extends StatelessWidget {
  final bool active;
  final String label;
  final VoidCallback onTap;

  const _AuthTabBtn({required this.active, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: active ? const Color(0xFF006BD6) : Colors.transparent,
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: active ? Colors.white : AppTheme.textDark,
          ),
        ),
      ),
    );
  }
}
