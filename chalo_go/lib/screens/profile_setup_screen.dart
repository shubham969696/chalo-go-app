import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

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
      appBar: AppBar(title: Text(s.isHi ? 'प्रोफाइल पूरा करें' : 'Complete Your Profile')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.isHi ? 'एक अकाउंट, सभी सेवाएँ' : 'One Account, Every Service',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppTheme.textDark),
                ),
                const SizedBox(height: 6),
                Text(
                  s.isHi
                      ? 'यात्री, ड्राइवर, पार्सल भेजने या डिलीवर करने के लिए आपका स्वागत है।'
                      : 'Travel, drive, send or deliver parcels seamlessly.',
                  style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _nameCtrl,
                  decoration: InputDecoration(
                    labelText: s.isHi ? 'पूरा नाम *' : 'Full Name *',
                    prefixIcon: const Icon(Icons.person_outline),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: s.isHi ? 'ईमेल (वैकल्पिक)' : 'Email (optional)',
                    prefixIcon: const Icon(Icons.email_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Text(s.isHi ? 'भाषा चुनें:' : 'Language:', style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(width: 12),
                    ChoiceChip(
                      label: const Text('हिंदी'),
                      selected: widget.api.language == 'hi',
                      onSelected: (_) => widget.api.setLanguage('hi'),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('English'),
                      selected: widget.api.language == 'en',
                      onSelected: (_) => widget.api.setLanguage('en'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _accepted,
                  activeColor: AppTheme.primaryGreen,
                  onChanged: (v) => setState(() => _accepted = v ?? false),
                  title: Text(
                    s.isHi
                        ? 'मैं नियम, शर्तें और गोपनीयता नीति से सहमत हूँ।'
                        : 'I agree to the Terms & Privacy Policy.',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 6),
                  Text(_error!, style: const TextStyle(color: AppTheme.danger, fontSize: 13)),
                ],
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: Text(s.isHi ? 'प्रोफाइल सहेजें और शुरू करें' : 'Save & Start'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
