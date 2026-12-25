import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

/// Builds a circular avatar widget that handles base64 data URIs, HTTPS URLs, or fallback initials.
Widget buildUserAvatar(String? photoUrl, {double radius = 32}) {
  ImageProvider? provider;
  if (photoUrl != null && photoUrl.startsWith('data:image')) {
    try {
      final b64 = photoUrl.split(',').last;
      provider = MemoryImage(base64Decode(b64));
    } catch (_) {}
  } else if (photoUrl != null && photoUrl.startsWith('http')) {
    provider = NetworkImage(photoUrl);
  }
  return CircleAvatar(
    radius: radius,
    backgroundColor: const Color(0xFF006BD6).withValues(alpha: 0.14),
    backgroundImage: provider,
    child: provider == null
        ? Icon(Icons.person_rounded, size: radius * 0.95, color: const Color(0xFF006BD6))
        : null,
  );
}

/// Liquid Glass Account & Profile Management screen with real Camera/Gallery photo upload.
class ProfileManageScreen extends StatefulWidget {
  final ApiService api;
  const ProfileManageScreen({super.key, required this.api});

  @override
  State<ProfileManageScreen> createState() => _ProfileManageScreenState();
}

class _ProfileManageScreenState extends State<ProfileManageScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _picker = ImagePicker();
  String _gender = 'male';
  String? _photoData;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final u = widget.api.user;
    _nameCtrl.text = u?.name ?? '';
    _emailCtrl.text = u?.email ?? '';
    _gender = u?.gender ?? 'male';
    _photoData = u?.photoUrl;
    final raw = u?.phone ?? '';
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

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 72,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final dataUri = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      if (mounted) setState(() => _photoData = dataUri);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('फ़ोटो नहीं चुनी जा सकी: $e')),
      );
    }
  }

  void _showPhotoPicker() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(14),
        child: LiquidGlassCard(
          opacity: 0.92,
          radius: 24,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('प्रोफ़ाइल फ़ोटो बदलें', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.camera_alt_rounded, color: Color(0xFF006BD6)),
                title: const Text('कैमरे से फ़ोटो लें', style: TextStyle(fontWeight: FontWeight.w700)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickPhoto(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_rounded, color: Color(0xFFFF7A00)),
                title: const Text('गैलरी से चुनें', style: TextStyle(fontWeight: FontWeight.w700)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickPhoto(ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('कृपया नाम दर्ज करें।')));
      return;
    }
    if (phone.length != 10) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('सही 10 अंकों का मोबाइल नंबर डालें।')));
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.api.updateProfile(
        name: name,
        phone: phone,
        email: _emailCtrl.text.trim().isEmpty ? null : _emailCtrl.text.trim(),
        gender: _gender,
        photoUrl: _photoData,
        acceptTerms: true,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('प्रोफ़ाइल और फ़ोटो सुरक्षित हो गईं! ✅'), backgroundColor: Color(0xFF006BD6)),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FigmaTopBar(eyebrow: 'सेटिंग्स / प्रोफ़ाइल प्रबंधन', onBack: () => Navigator.pop(context)),
                const SizedBox(height: 12),
                const Text('प्रोफ़ाइल मैनेज करें', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppTheme.textDark)),
                const SizedBox(height: 14),
                Expanded(
                  child: ListView(
                    children: [
                      // Profile Photo Hero Card
                      LiquidGlassCard(
                        radius: 24,
                        opacity: 0.80,
                        child: Column(
                          children: [
                            Stack(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: LinearGradient(colors: [Color(0xFF006BD6), Color(0xFFFF9800)]),
                                  ),
                                  child: buildUserAvatar(_photoData, radius: 50),
                                ),
                                Positioned(
                                  right: 0,
                                  bottom: 0,
                                  child: Material(
                                    color: const Color(0xFF006BD6),
                                    shape: const CircleBorder(),
                                    elevation: 4,
                                    child: InkWell(
                                      customBorder: const CircleBorder(),
                                      onTap: _showPhotoPicker,
                                      child: const Padding(
                                        padding: EdgeInsets.all(9),
                                        child: Icon(Icons.camera_alt_rounded, color: Colors.white, size: 19),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            TextButton(
                              onPressed: _showPhotoPicker,
                              child: const Text('प्रोफ़ाइल फ़ोटो बदलें', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF006BD6))),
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
                            TextField(
                              controller: _nameCtrl,
                              decoration: const InputDecoration(
                                labelText: 'पूरा नाम *',
                                prefixIcon: Icon(Icons.person_outline_rounded, color: Color(0xFF006BD6)),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _phoneCtrl,
                              keyboardType: TextInputType.phone,
                              maxLength: 10,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              decoration: const InputDecoration(
                                labelText: 'मोबाइल नंबर *',
                                prefixText: '+91  ',
                                counterText: '',
                                prefixIcon: Icon(Icons.phone_outlined, color: Color(0xFF006BD6)),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              decoration: const InputDecoration(
                                labelText: 'Gmail / Email ID',
                                prefixIcon: Icon(Icons.email_outlined, color: Color(0xFF006BD6)),
                              ),
                            ),
                            const SizedBox(height: 14),
                            const Text('लिंग (Gender)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.textDark)),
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
                        ),
                      ),
                      const SizedBox(height: 16),
                      FigmaPrimaryButton(
                        label: 'बदलाव सहेजें',
                        backgroundColor: const Color(0xFF006BD6),
                        foregroundColor: Colors.white,
                        loading: _saving,
                        onPressed: _save,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
