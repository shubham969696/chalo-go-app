import 'package:material_ui/material_ui.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/figma_widgets.dart';

/// Customer Profile Setup after OTP verification:
/// Name, DOB, Gender, optional "Receive updates" checkbox, and live-validated Referral Code!
class CustomerProfileSetupScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback onComplete;

  const CustomerProfileSetupScreen({
    super.key,
    required this.api,
    required this.onComplete,
  });

  @override
  State<CustomerProfileSetupScreen> createState() => _CustomerProfileSetupScreenState();
}

class _CustomerProfileSetupScreenState extends State<CustomerProfileSetupScreen> {
  final _nameCtrl = TextEditingController();
  final _dobCtrl = TextEditingController();
  final _refCtrl = TextEditingController();

  String _gender = 'male';
  bool _receiveUpdates = true;
  bool _hasReferral = false;
  String? _refStatus;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl.text = widget.api.user?.name ?? '';
    _gender = widget.api.user?.gender ?? 'male';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _dobCtrl.dispose();
    _refCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDob() async {
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime(2000, 1, 1),
      firstDate: DateTime(1940),
      lastDate: DateTime.now().subtract(const Duration(days: 365 * 13)),
    );
    if (d != null && mounted) {
      setState(() {
        _dobCtrl.text = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      });
    }
  }

  Future<void> _checkReferral() async {
    final code = _refCtrl.text.trim();
    if (code.isEmpty) return;
    try {
      final res = await widget.api.validateReferralCode(code);
      if (!mounted) return;
      setState(() {
        _refStatus = res['valid'] == true
            ? '✅ मान्य रेफरल कोड (${res['referrerName']})'
            : '❌ ${res['message'] ?? 'अमान्य कोड'}';
      });
    } catch (_) {}
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('कृपया अपना नाम लिखें।')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.api.saveCustomerSetup(
        name: _nameCtrl.text.trim(),
        dob: _dobCtrl.text.trim().isNotEmpty ? _dobCtrl.text.trim() : null,
        gender: _gender,
        receiveUpdates: _receiveUpdates,
        referralCode: _hasReferral ? _refCtrl.text.trim() : null,
      );
      widget.onComplete();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: AppTheme.danger),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isHi = widget.api.language == 'hi';
    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            children: [
              Text(
                isHi ? 'अपनी प्रोफ़ाइल पूरी करें' : 'Complete Your Profile',
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Color(0xFF0B254B)),
              ),
              const SizedBox(height: 4),
              Text(
                isHi ? 'तेज़ और सुरक्षित राइड अनुभव के लिए जानकारी भरें।' : 'Add a few details for a personalized ride experience.',
                style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 20),
              LiquidGlassCard(
                radius: 24,
                opacity: 0.92,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _nameCtrl,
                      decoration: InputDecoration(labelText: isHi ? 'पूरा नाम *' : 'Full Name *'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _dobCtrl,
                      readOnly: true,
                      onTap: _pickDob,
                      decoration: InputDecoration(
                        labelText: isHi ? 'जन्मतिथि (DOB)' : 'Date of Birth',
                        suffixIcon: const Icon(Icons.calendar_today_rounded, size: 18),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _gender,
                      decoration: InputDecoration(labelText: isHi ? 'लिंग (Gender)' : 'Gender'),
                      items: [
                        DropdownMenuItem(value: 'male', child: Text(isHi ? 'पुरुष (Male)' : 'Male')),
                        DropdownMenuItem(value: 'female', child: Text(isHi ? 'महिला (Female)' : 'Female')),
                        DropdownMenuItem(value: 'other', child: Text(isHi ? 'अन्य (Other)' : 'Other')),
                      ],
                      onChanged: (v) => setState(() => _gender = v ?? 'male'),
                    ),
                    const SizedBox(height: 10),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _receiveUpdates,
                      activeColor: const Color(0xFF0052CC),
                      onChanged: (v) => setState(() => _receiveUpdates = v == true),
                      title: Text(
                        isHi ? 'ऑफ़र और राइड अपडेट्स प्राप्त करें' : 'Receive updates & offers',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _hasReferral,
                      activeColor: const Color(0xFF0052CC),
                      onChanged: (v) => setState(() => _hasReferral = v == true),
                      title: Text(
                        isHi ? 'मेरे पास रेफरल कोड है (Have a referral code)' : 'I have a referral code',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (_hasReferral) ...[
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _refCtrl,
                              textCapitalization: TextCapitalization.characters,
                              decoration: const InputDecoration(labelText: 'Referral Code'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(onPressed: _checkReferral, child: Text(isHi ? 'जाँचें' : 'Verify')),
                        ],
                      ),
                      if (_refStatus != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(_refStatus!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              FigmaPrimaryButton(
                label: isHi ? 'आगे बढ़ें (Next) →' : 'Next →',
                backgroundColor: const Color(0xFF0052CC),
                foregroundColor: Colors.white,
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
