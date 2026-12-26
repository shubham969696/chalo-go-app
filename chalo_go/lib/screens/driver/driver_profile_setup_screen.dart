import 'dart:convert';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/figma_widgets.dart';

/// Driver Partner Profile Setup (reference layout in ChaloGo blue/white/orange theme):
/// - Why we need your profile card
/// - Profile Photo card w/ front-camera live selfie & Pending/Uploaded badge
/// - Full Name, locked Phone Number, side-by-side DOB + Gender, City
/// - Optional "I have a referral code" checkbox w/ live validation
/// - Tips for a great profile + Save & Continue + security footer
class DriverProfileSetupScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback onSaved;

  const DriverProfileSetupScreen({
    super.key,
    required this.api,
    required this.onSaved,
  });

  @override
  State<DriverProfileSetupScreen> createState() => _DriverProfileSetupScreenState();
}

class _DriverProfileSetupScreenState extends State<DriverProfileSetupScreen> {
  final _nameCtrl = TextEditingController();
  final _dobCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _refCtrl = TextEditingController();
  final _picker = ImagePicker();

  String _gender = 'male';
  String? _selfieDataUri;
  String? _refStatus;
  bool _hasRef = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final u = widget.api.user;
    _nameCtrl.text = u?.name ?? '';
    _gender = u?.gender ?? 'male';
    _selfieDataUri = u?.photoUrl;
    final raw = u?.phone ?? '';
    if (!raw.startsWith('pending:')) {
      _phoneCtrl.text = raw;
    }
    _loadExisting();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _dobCtrl.dispose();
    _phoneCtrl.dispose();
    _cityCtrl.dispose();
    _refCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadExisting() async {
    try {
      final p = await widget.api.fetchDriverProfile();
      if (!mounted) return;
      setState(() {
        if ((p['dob']?.toString() ?? '').isNotEmpty) _dobCtrl.text = p['dob'].toString();
        if ((p['city']?.toString() ?? '').isNotEmpty) _cityCtrl.text = p['city'].toString();
        if ((p['gender']?.toString() ?? '').isNotEmpty) _gender = p['gender'].toString();
        if ((p['photoUrl']?.toString() ?? '').isNotEmpty) _selfieDataUri = p['photoUrl'].toString();
      });
    } catch (_) {}
  }

  Future<void> _takeFrontSelfie() async {
    final file = await _picker.pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.front,
      maxWidth: 720,
      maxHeight: 720,
      imageQuality: 78,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() => _selfieDataUri = 'data:image/jpeg;base64,${base64Encode(bytes)}');
  }

  Future<void> _pickDob() async {
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime(1998, 8, 15),
      firstDate: DateTime(1950),
      lastDate: DateTime.now().subtract(const Duration(days: 365 * 18)),
    );
    if (d != null && mounted) {
      setState(() {
        _dobCtrl.text = '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
      });
    }
  }

  Future<void> _validateRef() async {
    final code = _refCtrl.text.trim();
    if (code.isEmpty) return;
    try {
      final res = await widget.api.validateReferralCode(code);
      if (!mounted) return;
      setState(() {
        _refStatus = res['valid'] == true
            ? '✅ Valid code (${res['referrerName']})'
            : '❌ ${res['message'] ?? 'Invalid code'}';
      });
    } catch (_) {}
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty || _dobCtrl.text.trim().isEmpty || _cityCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('कृपया नाम, जन्मतिथि और शहर भरें।')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.api.saveDriverProfile(
        name: _nameCtrl.text.trim(),
        dob: _dobCtrl.text.trim(),
        gender: _gender,
        city: _cityCtrl.text.trim(),
        photoUrl: _selfieDataUri,
        referralCode: _hasRef ? _refCtrl.text.trim() : null,
      );
      widget.onSaved();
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
    final hasPhoto = _selfieDataUri != null && _selfieDataUri!.isNotEmpty;
    ImageProvider? avatar;
    if (hasPhoto && _selfieDataUri!.startsWith('data:image')) {
      try {
        avatar = MemoryImage(base64Decode(_selfieDataUri!.split(',').last));
      } catch (_) {}
    } else if (hasPhoto && _selfieDataUri!.startsWith('http')) {
      avatar = NetworkImage(_selfieDataUri!);
    }

    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Column(
            children: [
              // Clean Header
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                child: Column(
                  children: [
                    const Text('Profile Setup', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                    const SizedBox(height: 2),
                    Text('Complete your profile to get verified', style: TextStyle(fontSize: 12.5, color: Colors.blueGrey.shade600)),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: [
                    // "Why we need your profile?" info banner
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF3FF),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFCCE2FF)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13)),
                            child: const Icon(Icons.verified_user_rounded, color: Color(0xFF0052CC), size: 24),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Why we need your profile?', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                                SizedBox(height: 2),
                                Text('This helps riders know who they are riding with and builds trust.', style: TextStyle(fontSize: 11.5, color: Color(0xFF425B7D))),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Profile Photo Card (front-camera selfie)
                    LiquidGlassCard(
                      radius: 20,
                      opacity: 0.94,
                      onTap: _takeFrontSelfie,
                      child: Row(
                        children: [
                          Stack(
                            children: [
                              CircleAvatar(
                                radius: 34,
                                backgroundColor: const Color(0xFFEAF3FF),
                                backgroundImage: avatar,
                                child: avatar == null
                                    ? const Icon(Icons.person_rounded, size: 36, color: Color(0xFF0052CC))
                                    : null,
                              ),
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0052CC),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 2),
                                  ),
                                  child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 12),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Text('Profile Photo', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                                    const SizedBox(width: 8),
                                    FigmaPill(
                                      label: hasPhoto ? 'Uploaded ✓' : 'Pending',
                                      background: hasPhoto ? const Color(0xFFD8F5E3) : const Color(0xFFFFF3CD),
                                      foreground: hasPhoto ? const Color(0xFF0C6B37) : const Color(0xFF8A5300),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                const Text(
                                  'Use a clear selfie of your face. Avoid sunglasses or hats.',
                                  style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, color: Color(0xFF0052CC)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Main Form Card
                    LiquidGlassCard(
                      radius: 20,
                      opacity: 0.94,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _nameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'FULL NAME *',
                              hintText: 'Enter Your Name',
                              prefixIcon: Icon(Icons.person_outline_rounded, color: Color(0xFF0052CC)),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _phoneCtrl,
                            readOnly: _phoneCtrl.text.isNotEmpty,
                            keyboardType: TextInputType.phone,
                            decoration: InputDecoration(
                              labelText: 'PHONE NUMBER',
                              prefixIcon: const Icon(Icons.phone_outlined, color: Color(0xFF0052CC)),
                              suffixIcon: _phoneCtrl.text.isNotEmpty
                                  ? const Icon(Icons.lock_outline_rounded, size: 18, color: AppTheme.textMuted)
                                  : null,
                            ),
                          ),
                          if (_phoneCtrl.text.isNotEmpty)
                            const Padding(
                              padding: EdgeInsets.only(top: 4, left: 4),
                              child: Text('You cannot change your phone number', style: TextStyle(fontSize: 10.8, color: AppTheme.textMuted)),
                            ),
                          const SizedBox(height: 12),
                          // Side-by-side DOB + Gender
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _dobCtrl,
                                  readOnly: true,
                                  onTap: _pickDob,
                                  decoration: const InputDecoration(
                                    labelText: 'DATE OF BIRTH *',
                                    hintText: 'DD-MM-YYYY',
                                    suffixIcon: Icon(Icons.calendar_today_rounded, size: 17),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  initialValue: _gender,
                                  decoration: const InputDecoration(labelText: 'GENDER *'),
                                  items: const [
                                    DropdownMenuItem(value: 'male', child: Text('Male')),
                                    DropdownMenuItem(value: 'female', child: Text('Female')),
                                    DropdownMenuItem(value: 'other', child: Text('Other')),
                                  ],
                                  onChanged: (v) => setState(() => _gender = v ?? 'male'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _cityCtrl,
                            decoration: const InputDecoration(
                              labelText: 'CITY *',
                              hintText: 'Enter your operating city',
                              prefixIcon: Icon(Icons.location_on_outlined, color: Color(0xFF0052CC)),
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.only(top: 5, left: 4),
                            child: Row(
                              children: [
                                Icon(Icons.shield_outlined, size: 14, color: Color(0xFF16A34A)),
                                SizedBox(width: 5),
                                Text('Select the city where you usually operate.', style: TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Referral Code Card
                    LiquidGlassCard(
                      radius: 18,
                      opacity: 0.94,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      child: Column(
                        children: [
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            activeColor: const Color(0xFF0052CC),
                            value: _hasRef,
                            onChanged: (v) => setState(() => _hasRef = v == true),
                            title: const Text('I have a referral code', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                          ),
                          if (_hasRef) ...[
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _refCtrl,
                                      textCapitalization: TextCapitalization.characters,
                                      decoration: const InputDecoration(labelText: 'Referral Code'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton(onPressed: _validateRef, child: const Text('Verify')),
                                ],
                              ),
                            ),
                            if (_refStatus != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Text(_refStatus!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                              ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Tips for a great profile
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFE0ECFA)),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Tips for a great profile', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                          SizedBox(height: 6),
                          Wrap(
                            spacing: 12,
                            runSpacing: 4,
                            children: [
                              Text('✓ Use real photo', style: TextStyle(fontSize: 11.5, color: Color(0xFF16A34A), fontWeight: FontWeight.w700)),
                              Text('✓ Enter correct details', style: TextStyle(fontSize: 11.5, color: Color(0xFF16A34A), fontWeight: FontWeight.w700)),
                              Text('✓ Keep updated', style: TextStyle(fontSize: 11.5, color: Color(0xFF16A34A), fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // Bottom Action Bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                child: Column(
                  children: [
                    FigmaPrimaryButton(
                      label: 'Save & Continue  →',
                      backgroundColor: const Color(0xFF0052CC),
                      foregroundColor: Colors.white,
                      loading: _saving,
                      onPressed: _save,
                    ),
                    const SizedBox(height: 6),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.lock_outline_rounded, size: 13, color: AppTheme.textMuted),
                        SizedBox(width: 4),
                        Text('Your information is secure and encrypted', style: TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
