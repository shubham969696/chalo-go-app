import 'dart:convert';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/figma_widgets.dart';
import '../help_safety_screen.dart';
import 'driver_vehicle_setup_screen.dart';

/// Verification Center (reference layout in ChaloGo blue/white/orange theme):
/// - Top Verification Progress card (`X of 5 Completed`)
/// - 5 cards: Vehicle Details, Driving License, Photo and name, RC Number, Aadhaar or PAN card
/// - Need Help? card -> Contact Support
/// - Bottom Sign Out button
class DriverVerificationScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback onOpenDashboard;

  const DriverVerificationScreen({
    super.key,
    required this.api,
    required this.onOpenDashboard,
  });

  @override
  State<DriverVerificationScreen> createState() => _DriverVerificationScreenState();
}

class _DriverVerificationScreenState extends State<DriverVerificationScreen> {
  final _picker = ImagePicker();
  Map<String, dynamic> _profile = {};
  Map<String, dynamic> _docs = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final dash = await widget.api.fetchDriverDashboard();
      if (!mounted) return;
      setState(() {
        _profile = (dash['profile'] as Map?)?.cast<String, dynamic>() ?? {};
        _docs = (dash['documents'] as Map?)?.cast<String, dynamic>() ?? {};
      });
    } catch (_) {} finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _uploadDoc(String docType, String title, String hint) async {
    final numCtrl = TextEditingController(text: _docs[docType]?['docNumber']?.toString() ?? '');
    String? imgUri;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(12, 12, 12, MediaQuery.of(ctx).viewInsets.bottom + 14),
          child: LiquidGlassCard(
            radius: 26,
            opacity: 0.96,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                const SizedBox(height: 12),
                TextField(controller: numCtrl, decoration: InputDecoration(labelText: hint)),
                const SizedBox(height: 12),
                if (imgUri != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.memory(base64Decode(imgUri!.split(',').last), height: 150, fit: BoxFit.cover),
                  ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final f = await _picker.pickImage(source: ImageSource.camera, maxWidth: 1024, imageQuality: 74);
                          if (f != null) {
                            final b = await f.readAsBytes();
                            setS(() => imgUri = 'data:image/jpeg;base64,${base64Encode(b)}');
                          }
                        },
                        icon: const Icon(Icons.camera_alt_rounded, size: 18),
                        label: const Text('Camera'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final f = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 1024, imageQuality: 74);
                          if (f != null) {
                            final b = await f.readAsBytes();
                            setS(() => imgUri = 'data:image/jpeg;base64,${base64Encode(b)}');
                          }
                        },
                        icon: const Icon(Icons.photo_library_rounded, size: 18),
                        label: const Text('Gallery'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FigmaPrimaryButton(
                  label: 'Save & Upload',
                  backgroundColor: const Color(0xFF0052CC),
                  foregroundColor: Colors.white,
                  onPressed: () async {
                    if (imgUri == null && numCtrl.text.trim().isEmpty) return;
                    Navigator.pop(ctx);
                    await widget.api.submitKycDoc(docType, numCtrl.text.trim(), fileRef: imgUri);
                    _load();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statusPill(String status) {
    switch (status) {
      case 'approved':
      case 'verified':
        return const FigmaPill(label: '● Verified', background: Color(0xFFD8F5E3), foreground: Color(0xFF0C6B37));
      case 'under_review':
      case 'pending':
        return const FigmaPill(label: 'Under Review', background: Color(0xFFFFF3CD), foreground: Color(0xFF8A5300));
      case 'rejected':
        return const FigmaPill(label: 'Rejected', background: Color(0xFFFEE4E2), foreground: AppTheme.danger);
      default:
        return const FigmaPill(label: 'Not uploaded', background: Color(0xFFEEF2F7), foreground: Color(0xFF526782));
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasVehicle = (_profile['numberPlate']?.toString() ?? '').isNotEmpty;
    final hasDl = _docs.containsKey('driving_license');
    final hasPhotoName = (_profile['name']?.toString() ?? '').isNotEmpty && (_profile['photoUrl']?.toString() ?? '').isNotEmpty;
    final hasRc = _docs.containsKey('rc');
    final hasId = _docs.containsKey('identity');

    final completed = [hasVehicle, hasDl, hasPhotoName, hasRc, hasId].where((e) => e).length;
    final progress = completed / 5.0;
    final vStatus = _profile['verificationStatus']?.toString() ?? 'pending';

    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Column(
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text('Verification Center', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                    ),
                    IconButton(
                      onPressed: () async {
                        await widget.api.setLanguage(widget.api.language == 'hi' ? 'en' : 'hi');
                        setState(() {});
                      },
                      style: IconButton.styleFrom(backgroundColor: Colors.white),
                      icon: const Icon(Icons.translate_rounded, color: Color(0xFF0052CC), size: 20),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: Color(0xFF0052CC)))
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                          children: [
                            // Verification Progress Card
                            LiquidGlassCard(
                              radius: 22,
                              opacity: 0.94,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text('Verification Progress', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                                        const SizedBox(height: 10),
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(10),
                                          child: LinearProgressIndicator(
                                            value: progress,
                                            minHeight: 8,
                                            backgroundColor: const Color(0xFFE3ECF8),
                                            valueColor: const AlwaysStoppedAnimation(Color(0xFF0052CC)),
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        RichText(
                                          text: TextSpan(
                                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900),
                                            children: [
                                              TextSpan(text: '$completed ', style: const TextStyle(color: Color(0xFF0052CC))),
                                              TextSpan(text: 'of 5 Completed', style: const TextStyle(color: Color(0xFF0B254B))),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        const Text('Upload remaining documents to activate your account.', style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Container(
                                    width: 62,
                                    height: 62,
                                    decoration: BoxDecoration(color: const Color(0xFFEAF3FF), borderRadius: BorderRadius.circular(18)),
                                    child: const Icon(Icons.fact_check_rounded, color: Color(0xFF0052CC), size: 32),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),

                            // 5 Checklist Cards
                            _VerifyCard(
                              icon: Icons.two_wheeler_rounded,
                              title: 'Vehicle Details',
                              subtitle: hasVehicle ? '${_profile['vehicleName']} • ${_profile['numberPlate']}' : 'Vehicle details not submitted',
                              statusWidget: _statusPill(hasVehicle ? vStatus : 'missing'),
                              actionLabel: hasVehicle ? 'View >' : 'Upload >',
                              onTap: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => DriverVehicleSetupScreen(api: widget.api, initialProfile: _profile)),
                                );
                                _load();
                              },
                            ),
                            const SizedBox(height: 10),
                            _VerifyCard(
                              icon: Icons.credit_card_rounded,
                              title: 'Driving License',
                              subtitle: _docs['driving_license']?['docNumber']?.toString() ?? 'DL not submitted',
                              statusWidget: _statusPill(_docs['driving_license']?['status']?.toString() ?? 'missing'),
                              actionLabel: hasDl ? 'View >' : 'Upload >',
                              onTap: () => _uploadDoc('driving_license', 'Driving License (DL)', 'DL Number'),
                            ),
                            const SizedBox(height: 10),
                            _VerifyCard(
                              icon: Icons.person_outline_rounded,
                              title: 'Photo and name',
                              subtitle: hasPhotoName ? '${_profile['name']}' : 'Profile photo and name pending',
                              statusWidget: _statusPill(hasPhotoName ? 'verified' : 'missing'),
                              actionLabel: hasPhotoName ? 'View >' : 'Upload >',
                              onTap: () {},
                            ),
                            const SizedBox(height: 10),
                            _VerifyCard(
                              icon: Icons.description_rounded,
                              title: 'RC Number',
                              subtitle: _docs['rc']?['docNumber']?.toString() ?? 'RC not submitted',
                              statusWidget: _statusPill(_docs['rc']?['status']?.toString() ?? 'missing'),
                              actionLabel: hasRc ? 'View >' : 'Upload >',
                              onTap: () => _uploadDoc('rc', 'Vehicle RC', 'RC / Vehicle Number'),
                            ),
                            const SizedBox(height: 10),
                            _VerifyCard(
                              icon: Icons.badge_rounded,
                              title: 'Aadhaar or PAN card',
                              subtitle: _docs['identity']?['docNumber']?.toString() ?? 'Document not submitted',
                              statusWidget: _statusPill(_docs['identity']?['status']?.toString() ?? 'missing'),
                              actionLabel: hasId ? 'View >' : 'Upload >',
                              onTap: () => _uploadDoc('identity', 'Aadhaar or PAN Card', 'Aadhaar or PAN Number'),
                            ),
                            const SizedBox(height: 12),

                            // Need Help? Card
                            LiquidGlassCard(
                              radius: 18,
                              opacity: 0.94,
                              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HelpSafetyScreen(api: widget.api))),
                              child: Row(
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(color: const Color(0xFFEAF3FF), borderRadius: BorderRadius.circular(13)),
                                    child: const Icon(Icons.headset_mic_rounded, color: Color(0xFF0052CC)),
                                  ),
                                  const SizedBox(width: 12),
                                  const Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text('Need Help?', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                                        Text('Our team usually verifies documents within 24 hours.', style: TextStyle(fontSize: 11.2, color: AppTheme.textMuted)),
                                      ],
                                    ),
                                  ),
                                  const Text('Contact Support >', style: TextStyle(fontSize: 11.8, fontWeight: FontWeight.w900, color: Color(0xFF0052CC))),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
              // Bottom Action Buttons (strict approval gate: dashboard opens ONLY after Admin approves!)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                child: Column(
                  children: [
                    if (vStatus == 'approved')
                      FigmaPrimaryButton(
                        label: 'Open Driver Dashboard  →',
                        backgroundColor: const Color(0xFF16A34A),
                        foregroundColor: Colors.white,
                        onPressed: widget.onOpenDashboard,
                      )
                    else ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF4DE),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFFFD580)),
                        ),
                        child: Text(
                          vStatus == 'rejected'
                              ? '❌ आपका आवेदन अस्वीकार किया गया है। कृपया दस्तावेज़ दोबारा अपलोड करें।'
                              : '🔒 Admin अप्रूवल मिलने के बाद ही Driver Dashboard खुलेगा।',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12.2, fontWeight: FontWeight.w800, color: Color(0xFF8A5300)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _load,
                          icon: const Icon(Icons.refresh_rounded, color: Color(0xFF0052CC)),
                          label: const Text('Check Approval Status', style: TextStyle(color: Color(0xFF0052CC), fontWeight: FontWeight.w900)),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFF0052CC), width: 1.3),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => widget.api.handleSessionExpired(),
                        icon: const Icon(Icons.logout_rounded, color: AppTheme.danger, size: 19),
                        label: const Text('Sign Out', style: TextStyle(color: AppTheme.danger, fontWeight: FontWeight.w900)),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFF3C6C6)),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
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

class _VerifyCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget statusWidget;
  final String actionLabel;
  final VoidCallback onTap;

  const _VerifyCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.statusWidget,
    required this.actionLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return LiquidGlassCard(
      radius: 18,
      opacity: 0.94,
      padding: const EdgeInsets.all(13),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: const Color(0xFFEAF3FF), borderRadius: BorderRadius.circular(13)),
            child: Icon(icon, color: const Color(0xFF0052CC), size: 22),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                const SizedBox(height: 2),
                Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.2, color: AppTheme.textMuted)),
              ],
            ),
          ),
          const SizedBox(width: 6),
          statusWidget,
          const SizedBox(width: 8),
          Text(actionLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF0052CC))),
        ],
      ),
    );
  }
}
