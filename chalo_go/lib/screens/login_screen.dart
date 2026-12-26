import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

/// Separate Login & Sign Up auth screen:
///  - **Login (लॉगिन):** Gmail OR Mobile Number + Password -> MANDATORY OTP sent strictly to Gmail!
///  - **Sign Up (नया अकाउंट):** Name + Gmail + Mobile Number (NO SMS OTP!) + Gender + Password -> Gmail OTP!
///  - Plus optional Google Sign-In button.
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
  // false = Login (returning user), true = Sign Up (new account)
  bool _isSignup = false;
  bool _otpStep = false;
  bool _hidePassword = true;

  final _identifierCtrl = TextEditingController(); // Login: Gmail OR Mobile Number
  final _nameCtrl = TextEditingController();       // Sign Up: Full Name
  final _emailCtrl = TextEditingController();      // Sign Up: Gmail ID
  final _phoneCtrl = TextEditingController();      // Sign Up: 10-digit Mobile (NO SMS OTP)
  final _passwordCtrl = TextEditingController();
  final _referralCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _otpFocus = FocusNode();

  bool _showReferralField = false;
  String? _referralMsg;
  bool _referralValid = false;

  String _gender = 'male';
  String _pendingEmail = '';
  String _maskedEmail = '';
  String? _devOtp;
  String? _infoMsg;
  String? _error;
  bool _loading = false;
  bool _googleLoading = false;

  @override
  void dispose() {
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
      await GoogleSignIn.instance.initialize();
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw Exception('Google टोकन नहीं मिला।');
      }
      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final userCred = await FirebaseAuth.instance.signInWithCredential(credential);
      final fbToken = await userCred.user?.getIdToken(true);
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
        _error = msg.contains('canceled') || msg.contains('cancelled')
            ? 'Google लॉगिन रद्द किया गया।'
            : 'Google लॉगिन नहीं हो सका: $msg';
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
          } catch (_) {
            // Non-blocking: account is already created
          }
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
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('पासवर्ड रीसेट (Gmail OTP)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!otpSent) ...[
                  const Text('अपना Gmail ID या मोबाइल नंबर डालें — OTP आपकी रजिस्टर्ड Gmail पर जाएगा।', style: TextStyle(fontSize: 12.5, color: AppTheme.textMuted)),
                  const SizedBox(height: 10),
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
                backgroundColor: const Color(0xFFFF7A00),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: busy
                  ? null
                  : () async {
                      setS(() { busy = true; err = null; });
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
                  eyebrow: _otpStep
                      ? '04  /  Gmail OTP सत्यापन'
                      : (_isSignup ? '03  /  नया अकाउंट (Sign Up)' : '03  /  लॉगिन (Login)'),
                  onBack: _otpStep
                      ? () => setState(() {
                            _otpStep = false;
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
                                _otpStep
                                    ? 'Gmail OTP कोड डालें'
                                    : (_isSignup ? 'नया अकाउंट बनाएँ' : 'अकाउंट में लॉगिन करें'),
                                style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900, color: AppTheme.textDark),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        if (!_otpStep) ...[
                          // Separate Switch: Login <-> Sign Up
                          LiquidGlassCard(
                            radius: 16,
                            opacity: 0.72,
                            padding: const EdgeInsets.all(4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _AuthTabBtn(
                                    active: !_isSignup,
                                    label: 'लॉगिन (Login)',
                                    activeColor: const Color(0xFF006BD6),
                                    onTap: () => _switchMode(false),
                                  ),
                                ),
                                Expanded(
                                  child: _AuthTabBtn(
                                    active: _isSignup,
                                    label: 'साइनअप (Sign Up)',
                                    activeColor: const Color(0xFFFF7A00),
                                    onTap: () => _switchMode(true),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          LiquidGlassCard(
                            radius: 22,
                            opacity: 0.82,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (!_isSignup) ...[
                                  // LOGIN: Gmail OR Mobile + Password -> Gmail OTP!
                                  TextField(
                                    controller: _identifierCtrl,
                                    keyboardType: TextInputType.emailAddress,
                                    decoration: const InputDecoration(
                                      labelText: 'Gmail ID या मोबाइल नंबर *',
                                      hintText: 'example@gmail.com या 9876543210',
                                      prefixIcon: Icon(Icons.person_outline, color: AppTheme.textMuted),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  TextField(
                                    controller: _passwordCtrl,
                                    obscureText: _hidePassword,
                                    decoration: InputDecoration(
                                      labelText: 'पासवर्ड *',
                                      prefixIcon: const Icon(Icons.lock_outline, color: AppTheme.textMuted),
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
                                      style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                        minimumSize: Size.zero,
                                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      child: const Text(
                                        'पासवर्ड भूल गए? (Forgot Password?)',
                                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFFFF7A00)),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  const FigmaInfoBanner(
                                    icon: Icons.mark_email_read_outlined,
                                    text: 'सही पासवर्ड के बाद OTP केवल आपकी रजिस्टर्ड Gmail ID पर आएगा — उसे डालकर ही लॉगिन होगा।',
                                  ),
                                ] else ...[
                                  // SIGN UP: Name + Gmail + Mobile (no SMS OTP) + Gender + Password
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
                                  TextField(
                                    controller: _phoneCtrl,
                                    keyboardType: TextInputType.phone,
                                    maxLength: 10,
                                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                    decoration: const InputDecoration(
                                      labelText: 'मोबाइल नंबर (OTP ज़रूरी नहीं) *',
                                      prefixText: '+91  ',
                                      counterText: '',
                                      prefixIcon: Icon(Icons.phone_outlined, color: AppTheme.textMuted),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  TextField(
                                    controller: _passwordCtrl,
                                    obscureText: _hidePassword,
                                    decoration: InputDecoration(
                                      labelText: 'नया पासवर्ड (कम से कम 6 अक्षर) *',
                                      prefixIcon: const Icon(Icons.lock_outline, color: AppTheme.textMuted),
                                      suffixIcon: IconButton(
                                        icon: Icon(_hidePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                                        onPressed: () => setState(() => _hidePassword = !_hidePassword),
                                      ),
                                    ),
                                  ),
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
                                          selectedColor: const Color(0xFFFF7A00),
                                          labelStyle: TextStyle(
                                            color: _gender == g.$1 ? Colors.white : AppTheme.textDark,
                                            fontWeight: FontWeight.w700,
                                          ),
                                          onSelected: (_) => setState(() => _gender = g.$1),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  // Referral Code Button / Field
                                  InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => setState(() => _showReferralField = !_showReferralField),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF0F7FF),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: const Color(0xFF006BD6).withValues(alpha: 0.25)),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(Icons.card_giftcard_rounded, color: Color(0xFFFF7A00), size: 20),
                                          const SizedBox(width: 8),
                                          const Expanded(
                                            child: Text(
                                              'रेफ़रल कोड है? (Have a Referral Code?)',
                                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF006BD6)),
                                            ),
                                          ),
                                          Icon(
                                            _showReferralField ? Icons.expand_less : Icons.expand_more,
                                            color: const Color(0xFF006BD6),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (_showReferralField) ...[
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: _referralCtrl,
                                            textCapitalization: TextCapitalization.characters,
                                            decoration: const InputDecoration(
                                              labelText: 'रेफ़रल कोड डालें (वैकल्पिक)',
                                              hintText: 'जैसे: CHALO123',
                                              prefixIcon: Icon(Icons.confirmation_number_outlined, color: AppTheme.textMuted),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        ElevatedButton(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: const Color(0xFFFF7A00),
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
                                                _referralMsg = _referralValid
                                                    ? '✅ मान्य कोड! साइनअप पर बोनस मिलेगा।'
                                                    : '❌ अमान्य रेफ़रल कोड।';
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
                                      const SizedBox(height: 6),
                                      Text(
                                        _referralMsg!,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: _referralValid ? const Color(0xFF16A34A) : AppTheme.danger,
                                        ),
                                      ),
                                    ],
                                  ],
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Google Sign-In button
                          SizedBox(
                            width: double.infinity,
                            height: 48,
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
                                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Center(
                            child: TextButton(
                              onPressed: () => _switchMode(!_isSignup),
                              child: Text(
                                _isSignup
                                    ? 'पहले से अकाउंट है? लॉगिन करें'
                                    : 'नए यूज़र हैं? नया अकाउंट (Sign Up) बनाएँ',
                                style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF006BD6), fontSize: 12.5),
                              ),
                            ),
                          ),
                        ] else ...[
                          LiquidGlassCard(
                            radius: 22,
                            opacity: 0.86,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$_maskedEmail पर भेजा गया 6 अंकों का OTP कोड डालें:',
                                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppTheme.textDark),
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
                          const SizedBox(height: 10),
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

                        const SizedBox(height: 12),
                      ],
                    ),
                  ),
                ),
                FigmaPrimaryButton(
                  label: _otpStep
                      ? (_isSignup ? 'OTP सत्यापित कर अकाउंट बनाएँ' : 'OTP डालकर लॉगिन करें')
                      : (_isSignup ? 'साइनअप करें (Gmail OTP भेजें)' : 'लॉगिन OTP मंगाएँ'),
                  backgroundColor: _isSignup ? const Color(0xFFFF7A00) : const Color(0xFF006BD6),
                  foregroundColor: Colors.white,
                  loading: _loading,
                  onPressed: _otpStep ? _verifyOtp : _submitStep1,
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
  final Color activeColor;
  final VoidCallback onTap;

  const _AuthTabBtn({
    required this.active,
    required this.label,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: active ? activeColor : Colors.transparent,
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
