import 'dart:convert';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/figma_widgets.dart';

/// Vehicle Setup Screen:
/// - Top bar: Verification Under Review / Status
/// - Service Type dropdown loaded live from Admin Panel (`GET /api/services`)
/// - Dynamic Vehicle Tier dropdown (e.g. Lite Bike / Bike / Premium Bike)
/// - Number Plate, Vehicle Name, Image Upload
/// - Tips for better verification
/// - Save & Submit for Verification
class DriverVehicleSetupScreen extends StatefulWidget {
  final ApiService api;
  final Map<String, dynamic> initialProfile;

  const DriverVehicleSetupScreen({
    super.key,
    required this.api,
    this.initialProfile = const {},
  });

  @override
  State<DriverVehicleSetupScreen> createState() => _DriverVehicleSetupScreenState();
}

class _DriverVehicleSetupScreenState extends State<DriverVehicleSetupScreen> {
  final _plateCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _picker = ImagePicker();

  List<Map<String, dynamic>> _services = [];
  String? _selectedServiceId;
  String? _selectedTier;
  String? _imageUri;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _plateCtrl.text = widget.initialProfile['numberPlate']?.toString() ?? '';
    _nameCtrl.text = widget.initialProfile['vehicleName']?.toString() ?? '';
    _selectedServiceId = widget.initialProfile['serviceType']?.toString();
    _selectedTier = widget.initialProfile['vehicleTier']?.toString();
    _imageUri = widget.initialProfile['vehicleImage']?.toString();
    _loadServices();
  }

  Future<void> _loadServices() async {
    final list = await widget.api.fetchServices();
    if (!mounted) return;
    setState(() {
      _services = list.isNotEmpty
          ? list
          : [
              {'id': 'bike', 'name': 'Bike', 'tiers': ['Lite Bike', 'Bike', 'Premium Bike']},
              {'id': 'car', 'name': 'Car', 'tiers': ['Mini', 'Sedan', 'XL', 'Premium']},
              {'id': 'auto', 'name': 'Auto Rickshaw', 'tiers': ['Auto']},
              {'id': 'e_rickshaw', 'name': 'E-Rickshaw', 'tiers': ['E-Rickshaw']},
              {'id': 'women_bike', 'name': 'Women Bike', 'tiers': ['Women Bike']},
            ];
      if (_selectedServiceId == null || !_services.any((s) => s['id'] == _selectedServiceId)) {
        _selectedServiceId = _services.first['id']?.toString();
      }
      final tiers = _currentTiers;
      if (_selectedTier == null || !tiers.contains(_selectedTier)) {
        _selectedTier = tiers.isNotEmpty ? tiers.first : null;
      }
    });
  }

  List<String> get _currentTiers {
    final svc = _services.firstWhere(
      (s) => s['id'] == _selectedServiceId,
      orElse: () => {'tiers': <String>[]},
    );
    return ((svc['tiers'] as List?) ?? []).map((e) => e.toString()).toList();
  }

  Future<void> _pickImage(ImageSource src) async {
    final f = await _picker.pickImage(source: src, maxWidth: 1024, imageQuality: 74);
    if (f == null) return;
    final b = await f.readAsBytes();
    if (mounted) setState(() => _imageUri = 'data:image/jpeg;base64,${base64Encode(b)}');
  }

  Future<void> _submit() async {
    if (_selectedServiceId == null || _plateCtrl.text.trim().isEmpty || _nameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('कृपया सर्विस, नंबर प्लेट और गाड़ी का नाम सभी भरें।')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.api.submitDriverVehicle(
        serviceType: _selectedServiceId!,
        vehicleTier: _selectedTier ?? _selectedServiceId!,
        numberPlate: _plateCtrl.text.trim().toUpperCase(),
        vehicleName: _nameCtrl.text.trim(),
        vehicleImage: _imageUri,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('वाहन जानकारी Admin समीक्षा के लिए भेज दी गई! ✅'),
          backgroundColor: Color(0xFF16A34A),
        ),
      );
      Navigator.pop(context);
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
    final status = widget.initialProfile['verificationStatus']?.toString() ?? 'pending';
    final tiers = _currentTiers;

    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
            children: [
              FigmaTopBar(eyebrow: 'वाहन सेटअप / Vehicle Setup', onBack: () => Navigator.pop(context)),
              const SizedBox(height: 10),
              // Top Status Bar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: status == 'approved' ? const Color(0xFFD8F5E3) : const Color(0xFFFFF3CD),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(
                      status == 'approved' ? Icons.verified_rounded : Icons.hourglass_top_rounded,
                      color: status == 'approved' ? const Color(0xFF0C6B37) : const Color(0xFF8A5300),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      status == 'approved' ? 'Verified & Approved ✓' : 'Verification Under Review',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: status == 'approved' ? const Color(0xFF0C6B37) : const Color(0xFF8A5300),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text('Vehicle Information', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
              const SizedBox(height: 12),
              LiquidGlassCard(
                radius: 22,
                opacity: 0.92,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_services.isNotEmpty)
                      DropdownButtonFormField<String>(
                        initialValue: _selectedServiceId,
                        decoration: const InputDecoration(labelText: 'Select Service (Admin Managed)'),
                        items: _services
                            .map((s) => DropdownMenuItem(value: s['id'].toString(), child: Text(s['name'].toString())))
                            .toList(),
                        onChanged: (v) {
                          setState(() {
                            _selectedServiceId = v;
                            final t = _currentTiers;
                            _selectedTier = t.isNotEmpty ? t.first : null;
                          });
                        },
                      ),
                    const SizedBox(height: 12),
                    if (tiers.isNotEmpty)
                      DropdownButtonFormField<String>(
                        initialValue: tiers.contains(_selectedTier) ? _selectedTier : tiers.first,
                        decoration: const InputDecoration(labelText: 'Vehicle Type (प्रकार)'),
                        items: tiers.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                        onChanged: (v) => setState(() => _selectedTier = v),
                      ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _plateCtrl,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(labelText: 'Number Plate (जैसे: UP32AB1234) *'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(labelText: 'Vehicle Name / Model (जैसे: Honda Shine) *'),
                    ),
                    const SizedBox(height: 14),
                    const Text('Vehicle Photo Upload', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    if (_imageUri != null && _imageUri!.startsWith('data:image'))
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.memory(base64Decode(_imageUri!.split(',').last), height: 155, width: double.infinity, fit: BoxFit.cover),
                      ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _pickImage(ImageSource.camera),
                            icon: const Icon(Icons.camera_alt_rounded, size: 18),
                            label: const Text('Camera'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _pickImage(ImageSource.gallery),
                            icon: const Icon(Icons.photo_library_rounded, size: 18),
                            label: const Text('Gallery'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF3FF),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFCCE2FF)),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Tips for better verification:', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF0047B3))),
                    SizedBox(height: 4),
                    Text('• Clear photo   • All angles   • Good lighting   • Number plate visible', style: TextStyle(fontSize: 12.2, color: Color(0xFF0B254B))),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FigmaPrimaryButton(
                label: 'Save & Submit for Verification',
                backgroundColor: const Color(0xFF0052CC),
                foregroundColor: Colors.white,
                loading: _saving,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
