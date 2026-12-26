import 'dart:convert';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/figma_widgets.dart';
import '../help_safety_screen.dart';
import 'driver_vehicle_setup_screen.dart';

/// Driver Verification Process Hub:
/// Shows live progress bar under profile, Vehicle Details Upload, DL, RC, Aadhaar/PAN,
/// clear status badges (Pending / Under Review / Approved / Rejected), and Need Help?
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
    final numCtrl = TextEditingController();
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
                        label: const Text('कैमरा'),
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
                        label: const Text('गैलरी'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FigmaPrimaryButton(
                  label: 'अपलोड करें (Submit)',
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

  Widget _badge(String status) {
    switch (status) {
      case 'approved':
      case 'verified':
        return const FigmaPill(label: 'Approved ✓', background: Color(0xFFD8F5E3), foreground: Color(0xFF0C6B37));
      case 'under_review':
      case 'pending':
        return const FigmaPill(label: 'Under Review', background: Color(0xFFFFF3CD), foreground: Color(0xFF8A5300));
      case 'rejected':
        return const FigmaPill(label: 'Rejected', background: Color(0xFFFEE4E2), foreground: AppTheme.danger);
      default:
        return const FigmaPill(label: 'Upload', background: Color(0xFFE6F0FF), foreground: Color(0xFF0052CC));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isHi = widget.api.language == 'hi';
    final hasVehicle = (_profile['numberPlate']?.toString() ?? '').isNotEmpty;
    final hasDl = _docs.containsKey('driving_license');
    final hasRc = _docs.containsKey('rc');
    final hasId = _docs.containsKey('identity');
    final completed = [hasVehicle, hasDl, hasRc, hasId].where((e) => e).length;
    final progress = completed / 4.0;
    final vStatus = _profile['verificationStatus']?.toString() ?? 'pending';

    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: Color(0xFFFF6B00)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
                    children: [
                      Text(
                        isHi ? 'वेरिफ़िकेशन प्रक्रिया' : 'Verification Process',
                        style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w900, color: Color(0xFF0B254B)),
                      ),
                      const SizedBox(height: 6),
                      LiquidGlassCard(
                        radius: 20,
                        opacity: 0.90,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  isHi ? 'पूरा हुआ: $completed / 4 स्टेप' : 'Completed: $completed / 4 steps',
                                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                                ),
                                _badge(vStatus),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 9,
                                backgroundColor: const Color(0xFFE3ECF8),
                                valueColor: const AlwaysStoppedAnimation(Color(0xFF16A34A)),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      _StepTile(
                        icon: Icons.two_wheeler_rounded,
                        title: isHi ? 'वाहन जानकारी (Vehicle Details)' : 'Vehicle Details Upload',
                        subtitle: hasVehicle
                            ? '${_profile['vehicleName']} • ${_profile['numberPlate']}'
                            : (isHi ? 'सर्विस, नंबर प्लेट और गाड़ी फ़ोटो' : 'Service, plate & vehicle photo'),
                        statusWidget: _badge(hasVehicle ? vStatus : 'missing'),
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => DriverVehicleSetupScreen(api: widget.api, initialProfile: _profile),
                            ),
                          );
                          _load();
                        },
                      ),
                      const SizedBox(height: 10),
                      _StepTile(
                        icon: Icons.credit_card_rounded,
                        title: isHi ? 'ड्राइविंग लाइसेंस (DL)' : 'Driving License (DL)',
                        subtitle: _docs['driving_license']?['docNumber']?.toString() ?? (isHi ? 'DL नंबर और फ़ोटो अपलोड करें' : 'Upload DL photo & number'),
                        statusWidget: _badge(_docs['driving_license']?['status']?.toString() ?? 'missing'),
                        onTap: () => _uploadDoc('driving_license', 'ड्राइविंग लाइसेंस (DL)', 'DL नंबर'),
                      ),
                      const SizedBox(height: 10),
                      _StepTile(
                        icon: Icons.description_rounded,
                        title: isHi ? 'RC नंबर व फ़ोटो' : 'RC Number & Photo',
                        subtitle: _docs['rc']?['docNumber']?.toString() ?? (isHi ? 'गाड़ी का RC कागज़ अपलोड करें' : 'Upload vehicle RC'),
                        statusWidget: _badge(_docs['rc']?['status']?.toString() ?? 'missing'),
                        onTap: () => _uploadDoc('rc', 'वाहन RC', 'RC / गाड़ी नंबर'),
                      ),
                      const SizedBox(height: 10),
                      _StepTile(
                        icon: Icons.badge_rounded,
                        title: isHi ? 'आधार या PAN कार्ड' : 'Aadhaar or PAN Card',
                        subtitle: _docs['identity']?['docNumber']?.toString() ?? (isHi ? 'पहचान पत्र की फ़ोटो अपलोड करें' : 'Upload ID proof'),
                        statusWidget: _badge(_docs['identity']?['status']?.toString() ?? 'missing'),
                        onTap: () => _uploadDoc('identity', 'आधार / PAN कार्ड', 'आधार या PAN नंबर'),
                      ),
                      const SizedBox(height: 18),
                      FigmaPrimaryButton(
                        label: vStatus == 'approved'
                            ? (isHi ? 'ड्राइवर डैशबोर्ड खोलें →' : 'Open Driver Dashboard →')
                            : (isHi ? 'डैशबोर्ड देखें (Status)' : 'View Dashboard'),
                        backgroundColor: const Color(0xFF0052CC),
                        foregroundColor: Colors.white,
                        onPressed: widget.onOpenDashboard,
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => HelpSafetyScreen(api: widget.api)),
                        ),
                        icon: const Icon(Icons.support_agent_rounded, color: Color(0xFFFF6B00)),
                        label: Text(
                          isHi ? 'मदद चाहिए? (Need Help)' : 'Need Help?',
                          style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF0B254B)),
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

class _StepTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget statusWidget;
  final VoidCallback onTap;

  const _StepTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.statusWidget,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return LiquidGlassCard(
      radius: 20,
      opacity: 0.88,
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0xFF0052CC).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: const Color(0xFF0052CC), size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                const SizedBox(height: 2),
                Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.8, color: AppTheme.textMuted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          statusWidget,
        ],
      ),
    );
  }
}
