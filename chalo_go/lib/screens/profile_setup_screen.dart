import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

class ProfileSetupScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback onComplete;

  const ProfileSetupScreen({super.key, required this.api, required this.onComplete});

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  bool _accepted = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl.text = widget.api.user?.name ?? '';
    _emailCtrl.text = widget.api.user?.email ?? '';
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) {
      setState(() => _error = 'कृपया अपना पूरा नाम लिखें।');
      return;
    }
    if (!_accepted) {
      setState(() => _error = 'आगे बढ़ने के लिए नियम व गोपनीयता नीति स्वीकार करें।');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.api.updateProfile(
        name: _nameCtrl.text.trim(),
        email: _emailCtrl.text.trim().isEmpty ? null : _emailCtrl.text.trim(),
        acceptTerms: _accepted,
      );
      widget.onComplete();
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.api.language);
    return Scaffold(
      backgroundColor: AppTheme.surfaceBg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FigmaTopBar(eyebrow: s.isHi ? '05  /  प्रोफ़ाइल बनाएँ' : '05  /  Create Profile'),
              const SizedBox(height: 22),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.isHi ? 'अपना प्रोफ़ाइल पूरा करें' : 'Complete your profile',
                        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        s.isHi ? 'एक अकाउंट, कई भूमिकाएँ।' : 'One account, multiple roles.',
                        style: const TextStyle(fontSize: 14, color: AppTheme.textMuted),
                      ),
                      const SizedBox(height: 20),
                      TextField(
                        controller: _nameCtrl,
                        decoration: InputDecoration(
                          labelText: s.isHi ? 'पूरा नाम *' : 'Full Name *',
                          prefixIcon: const Icon(Icons.person_outline, color: AppTheme.textMuted),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          labelText: s.isHi ? 'ईमेल (वैकल्पिक)' : 'Email (optional)',
                          prefixIcon: const Icon(Icons.email_outlined, color: AppTheme.textMuted),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Text(
                            s.isHi ? 'भाषा:' : 'Language:',
                            style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.textDark),
                          ),
                          const SizedBox(width: 12),
                          ChoiceChip(
                            label: const Text('हिंदी'),
                            selected: widget.api.language == 'hi',
                            selectedColor: AppTheme.primaryGreen,
                            labelStyle: TextStyle(
                              color: widget.api.language == 'hi' ? Colors.white : AppTheme.textDark,
                              fontWeight: FontWeight.w700,
                            ),
                            onSelected: (_) => widget.api.setLanguage('hi'),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: const Text('English'),
                            selected: widget.api.language == 'en',
                            selectedColor: AppTheme.primaryGreen,
                            labelStyle: TextStyle(
                              color: widget.api.language == 'en' ? Colors.white : AppTheme.textDark,
                              fontWeight: FontWeight.w700,
                            ),
                            onSelected: (_) => widget.api.setLanguage('en'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.softGreen,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _accepted,
                          activeColor: AppTheme.primaryGreen,
                          onChanged: (v) => setState(() => _accepted = v ?? false),
                          title: Text(
                            s.isHi
                                ? 'मैं नियम, शर्तें और गोपनीयता नीति से सहमत हूँ।'
                                : 'I agree to the Terms & Privacy Policy.',
                            style: const TextStyle(fontSize: 12.5, color: AppTheme.textDark),
                          ),
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 10),
                        Text(_error!, style: const TextStyle(color: AppTheme.danger, fontSize: 13)),
                      ],
                    ],
                  ),
                ),
              ),
              FigmaPrimaryButton(
                label: s.isHi ? 'प्रोफ़ाइल सहेजें और शुरू करें' : 'Save & Start',
                loading: _saving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
