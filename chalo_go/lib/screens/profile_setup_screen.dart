import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

/// Mandatory profile completion: Name, 10-digit Mobile Number, and Gender.
class ProfileSetupScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback onComplete;

  const ProfileSetupScreen({super.key, required this.api, required this.onComplete});

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  String _gender = 'male';
  bool _accepted = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl.text = widget.api.user?.name ?? '';
    _emailCtrl.text = widget.api.user?.email ?? '';
    _gender = widget.api.user?.gender ?? 'male';
    final raw = widget.api.user?.phone ?? '';
    if (!raw.startsWith('pending:')) {
      final digits = raw.replaceAll(RegExp(r'\D'), '');
      _phoneCtrl.text = digits.length >= 10 ? digits.substring(digits.length - 10) : digits;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final phone = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    if (_nameCtrl.text.trim().isEmpty) {
      setState(() => _error = 'कृपया अपना पूरा नाम लिखें।');
      return;
    }
    if (phone.length != 10) {
      setState(() => _error = 'कृपया 10 अंकों का सही मोबाइल नंबर दर्ज करें (अनिवार्य)।');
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
        phone: phone,
        email: _emailCtrl.text.trim().isEmpty ? null : _emailCtrl.text.trim(),
        gender: _gender,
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
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FigmaTopBar(eyebrow: s.isHi ? '05  /  प्रोफ़ाइल बनाएँ' : '05  /  Create Profile'),
                const SizedBox(height: 18),
                Expanded(
                  child: SingleChildScrollView(
                    child: LiquidGlassCard(
                      radius: 24,
                      opacity: 0.80,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.isHi ? 'अपना प्रोफ़ाइल पूरा करें' : 'Complete your profile',
                            style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            s.isHi ? 'नाम, मोबाइल नंबर और लिंग अनिवार्य हैं।' : 'Name, mobile number & gender are required.',
                            style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
                          ),
                          const SizedBox(height: 18),
                          TextField(
                            controller: _nameCtrl,
                            decoration: InputDecoration(
                              labelText: s.isHi ? 'पूरा नाम *' : 'Full Name *',
                              prefixIcon: const Icon(Icons.person_outline, color: AppTheme.textMuted),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _phoneCtrl,
                            keyboardType: TextInputType.phone,
                            maxLength: 10,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            decoration: InputDecoration(
                              labelText: s.isHi ? 'मोबाइल नंबर (अनिवार्य) *' : 'Mobile Number *',
                              prefixText: '+91  ',
                              counterText: '',
                              prefixIcon: const Icon(Icons.phone_outlined, color: AppTheme.textMuted),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            s.isHi ? 'लिंग (Gender) *' : 'Gender *',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.textDark),
                          ),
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
                          const SizedBox(height: 12),
                          TextField(
                            controller: _emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            decoration: InputDecoration(
                              labelText: s.isHi ? 'Gmail / Email (वैकल्पिक)' : 'Email (optional)',
                              prefixIcon: const Icon(Icons.email_outlined, color: AppTheme.textMuted),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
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
                            Text(_error!, style: const TextStyle(color: AppTheme.danger, fontSize: 12.5)),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                FigmaPrimaryButton(
                  label: s.isHi ? 'प्रोफ़ाइल सहेजें और शुरू करें' : 'Save & Start',
                  loading: _saving,
                  backgroundColor: const Color(0xFF006BD6),
                  foregroundColor: Colors.white,
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
