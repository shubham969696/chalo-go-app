import 'dart:convert';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/figma_widgets.dart';

/// Driver Partner Profile Setup:
/// Name, DOB, Mobile Number, Gender, City, optional Referral Code, and live FRONT-CAMERA Selfie!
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
      initialDate: DateTime(1998, 1, 1),
      firstDate: DateTime(1950),
      lastDate: DateTime.now().subtract(const Duration(days: 365 * 18)),
    );
    if (d != null && mounted) {
      setState(() => _dobCtrl.text = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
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
            ? '✅ मान्य कोड (${res['referrerName']})'
            : '❌ ${res['message'] ?? 'अमान्य कोड'}';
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
    final isHi = widget.api.language == 'hi';
    ImageProvider? avatar;
    if (_selfieDataUri != null && _selfieDataUri!.startsWith('data:image')) {
      try {
        avatar = MemoryImage(base64Decode(_selfieDataUri!.split(',').last));
      } catch (_) {}
    } else if (_selfieDataUri != null && _selfieDataUri!.startsWith('http')) {
      avatar = NetworkImage(_selfieDataUri!);
    }

    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
            children: [
              Text(
                isHi ? 'ड्राइवर प्रोफ़ाइल सेटअप' : 'Driver Profile Setup',
                style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w900, color: Color(0xFF0B254B)),
              ),
              const SizedBox(height: 4),
              Text(
                isHi ? 'सामने के कैमरे से अपनी साफ़ सेल्फी और जानकारी भरें' : 'Add your live selfie & details',
                style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 18),
              Center(
                child: GestureDetector(
                  onTap: _takeFrontSelfie,
                  child: Stack(
                    children: [
                      CircleAvatar(
                        radius: 54,
                        backgroundColor: const Color(0xFFEAF3FF),
                        backgroundImage: avatar,
                        child: avatar == null
                            ? const Icon(Icons.camera_front_rounded, size: 42, color: Color(0xFF0052CC))
                            : null,
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF6B00),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                          ),
                          child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 17),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Center(
                child: Text(
                  isHi ? 'सेल्फी लेने के लिए टैप करें (Front Camera)' : 'Tap to take live selfie',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF0052CC)),
                ),
              ),
              const SizedBox(height: 18),
              LiquidGlassCard(
                radius: 22,
                opacity: 0.90,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(controller: _nameCtrl, decoration: InputDecoration(labelText: isHi ? 'पूरा नाम *' : 'Full Name *')),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _dobCtrl,
                      readOnly: true,
                      onTap: _pickDob,
                      decoration: InputDecoration(
                        labelText: isHi ? 'जन्मतिथि (DOB) *' : 'Date of Birth *',
                        suffixIcon: const Icon(Icons.calendar_today_rounded, size: 18),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _phoneCtrl,
                      readOnly: _phoneCtrl.text.isNotEmpty,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(labelText: isHi ? 'मोबाइल नंबर' : 'Mobile Number'),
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
                    const SizedBox(height: 12),
                    TextField(controller: _cityCtrl, decoration: InputDecoration(labelText: isHi ? 'शहर (City) *' : 'City *')),
                    const SizedBox(height: 10),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _hasRef,
                      onChanged: (v) => setState(() => _hasRef = v == true),
                      title: Text(
                        isHi ? 'मेरे पास रेफरल कोड है (I have a referral code)' : 'I have a referral code',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (_hasRef) ...[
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
                          OutlinedButton(onPressed: _validateRef, child: const Text('जाँचें')),
                        ],
                      ),
                      if (_refStatus != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(_refStatus!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),
              FigmaPrimaryButton(
                label: isHi ? 'सेव करें और आगे बढ़ें →' : 'Save & Continue →',
                backgroundColor: const Color(0xFFFF6B00),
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
