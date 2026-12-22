import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class LoginScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback onSuccess;
  final VoidCallback onNeedsProfile;

  const LoginScreen({
    super.key,
    required this.api,
    required this.onSuccess,
    required this.onNeedsProfile,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phoneCtrl = TextEditingController(text: '9876543212');
  final _otpCtrl = TextEditingController();
  bool _otpSent = false;
  bool _loading = false;
  String? _devOtp;
  String? _error;

  Future<void> _sendOtp() async {
    final phone = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    if (phone.length != 10) {
      setState(() => _error = 'कृपया 10 अंकों का सही मोबाइल नंबर दर्ज करें।');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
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
      setState(() => _loading = false);
    }
  }

  Future<void> _verify() async {
    final phone = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    final otp = _otpCtrl.text.trim();
    if (otp.length != 6) {
      setState(() => _error = '6 अंकों का OTP दर्ज करें।');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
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
      setState(() => _loading = false);
    }
  }

  void _showServerDialog(AppStrings s) {
    final ctrl = TextEditingController(text: widget.api.baseUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.isHi ? 'सर्वर URL सेट करें' : 'Configure Server URL'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.isHi
                  ? 'Render HTTPS URL (जैसे https://chalo-go-api.onrender.com) या लोकल Wi-Fi URL डालें।'
                  : 'Enter your Render HTTPS URL or local Wi-Fi URL.',
              style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'API Server URL',
                hintText: 'https://chalo-go-api.onrender.com',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.isHi ? 'रद्द करें' : 'Cancel'),
          ),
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
                      content: Text(s.isHi ? '⚠️ इस URL पर सर्वर उपलब्ध नहीं है।' : '⚠️ Server unreachable at this URL.'),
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

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.api.language);
    return Scaffold(
      backgroundColor: AppTheme.surfaceBg,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              // Branded header banner (matches PDF page 1 deep forest green)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(24, 34, 24, 30),
                decoration: const BoxDecoration(
                  color: AppTheme.primaryGreen,
                  borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(Icons.directions_car_filled, color: Colors.white, size: 28),
                            ),
                            const SizedBox(width: 12),
                            const Text(
                              'Chalo Go',
                              style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                        TextButton(
                          onPressed: () => widget.api.setLanguage(s.isHi ? 'en' : 'hi'),
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                            backgroundColor: Colors.white.withValues(alpha: 0.12),
                          ),
                          child: Text(s.isHi ? 'EN' : 'हिंदी'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      s.tagline,
                      style: const TextStyle(color: Color(0xFFD7EFE4), fontSize: 20, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.subtitle,
                      style: const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.loginTitle,
                          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: AppTheme.textDark),
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: _phoneCtrl,
                          keyboardType: TextInputType.phone,
                          maxLength: 10,
                          enabled: !_otpSent,
                          decoration: InputDecoration(
                            labelText: s.mobileHint,
                            prefixText: '+91  ',
                            counterText: '',
                            prefixIcon: const Icon(Icons.phone_android),
                          ),
                        ),
                        if (_otpSent) ...[
                          const SizedBox(height: 14),
                          if (_devOtp != null)
                            Container(
                              padding: const EdgeInsets.all(10),
                              margin: const EdgeInsets.only(bottom: 12),
                              decoration: BoxDecoration(
                                color: AppTheme.softSaffron,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppTheme.saffron.withValues(alpha: 0.4)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.info_outline, color: AppTheme.saffron, size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${s.demoModeNote} OTP: $_devOtp',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textDark),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          TextField(
                            controller: _otpCtrl,
                            keyboardType: TextInputType.number,
                            maxLength: 6,
                            decoration: InputDecoration(
                              labelText: s.enterOtp,
                              counterText: '',
                              prefixIcon: const Icon(Icons.lock_outline),
                            ),
                          ),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: 10),
                          Text(_error!, style: const TextStyle(color: AppTheme.danger, fontSize: 13)),
                        ],
                        const SizedBox(height: 18),
                        ElevatedButton(
                          onPressed: _loading ? null : (_otpSent ? _verify : _sendOtp),
                          child: _loading
                              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                              : Text(_otpSent ? s.verifyOtp : s.sendOtp),
                        ),
                        if (_otpSent)
                          Center(
                            child: TextButton(
                              onPressed: () => setState(() {
                                _otpSent = false;
                                _otpCtrl.clear();
                                _error = null;
                              }),
                              child: Text(s.isHi ? 'नंबर बदलें' : 'Change Number'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Switch(
                      value: widget.api.demoMode,
                      activeThumbColor: AppTheme.primaryGreen,
                      onChanged: widget.api.setDemoMode,
                    ),
                    Flexible(
                      child: Text(
                        s.isHi ? 'ऑफ़लाइन डेमो प्रोटोटाइप मोड' : 'Offline Demo Prototype Mode',
                        style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () => _showServerDialog(s),
                icon: const Icon(Icons.dns_rounded, size: 16, color: AppTheme.primaryGreen),
                label: Text(
                  '${s.isHi ? 'सर्वर' : 'Server'}: ${widget.api.baseUrl}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: AppTheme.primaryGreen),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
