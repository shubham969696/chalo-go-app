import 'dart:convert';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/figma_widgets.dart';

/// Vehicle Setup Screen (reference layout in ChaloGo blue/white/orange theme):
/// - Top Verification Status card w/ 4-node horizontal stepper:
///     Submitted -> Under Review -> Verified -> Active
/// - VEHICLE INFORMATION: Service Type (Admin live!), Vehicle Type, Number Plate (IND badge),
///     Seat Count, Vehicle Name
/// - VEHICLE IMAGES (max 6) grid w/ X / 6 counter
/// - Tips + Save & Submit for Verification + encrypted footer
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
  final _seatCtrl = TextEditingController(text: '1');
  final _nameCtrl = TextEditingController();
  final _picker = ImagePicker();

  List<Map<String, dynamic>> _services = [];
  String? _selectedServiceId;
  String? _selectedTier;
  final List<String> _vehicleImages = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _plateCtrl.text = widget.initialProfile['numberPlate']?.toString() ?? '';
    _nameCtrl.text = widget.initialProfile['vehicleName']?.toString() ?? '';
    _selectedServiceId = widget.initialProfile['serviceType']?.toString();
    _selectedTier = widget.initialProfile['vehicleTier']?.toString();
    final existingImg = widget.initialProfile['vehicleImage']?.toString() ?? '';
    if (existingImg.isNotEmpty) _vehicleImages.add(existingImg);
    _loadServices();
  }

  @override
  void dispose() {
    _plateCtrl.dispose();
    _seatCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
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

  Future<void> _addImage() async {
    if (_vehicleImages.length >= 6) return;
    final src = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(leading: const Icon(Icons.camera_alt_rounded), title: const Text('Camera'), onTap: () => Navigator.pop(ctx, ImageSource.camera)),
            ListTile(leading: const Icon(Icons.photo_library_rounded), title: const Text('Gallery'), onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
          ],
        ),
      ),
    );
    if (src == null) return;
    final f = await _picker.pickImage(source: src, maxWidth: 1024, imageQuality: 74);
    if (f == null) return;
    final b = await f.readAsBytes();
    if (mounted) setState(() => _vehicleImages.add('data:image/jpeg;base64,${base64Encode(b)}'));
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
        vehicleImage: _vehicleImages.isNotEmpty ? _vehicleImages.first : null,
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

  int _activeStepIndex(String status) {
    if (status == 'approved') return 3;
    if (status == 'under_review') return 1;
    if ((_plateCtrl.text.trim()).isNotEmpty) return 0;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.initialProfile['verificationStatus']?.toString() ?? 'pending';
    final tiers = _currentTiers;
    final step = _activeStepIndex(status);

    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: FigmaTopBar(eyebrow: 'Vehicle Setup', onBack: () => Navigator.pop(context)),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: [
                    // 4-Node Horizontal Stepper Card
                    LiquidGlassCard(
                      radius: 20,
                      opacity: 0.94,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            status == 'approved'
                                ? 'Verified & Active ✓'
                                : status == 'under_review'
                                    ? 'Under Review'
                                    : 'Not Submitted',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF0B254B)),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            status == 'approved'
                                ? 'Your vehicle is active and ready for rides.'
                                : 'Please upload vehicle details to start verification.',
                            style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              _StepperNode(icon: Icons.directions_car_rounded, label: 'Submitted', active: step >= 0),
                              _StepperLine(active: step >= 1),
                              _StepperNode(icon: Icons.schedule_rounded, label: 'Under Review', active: step >= 1),
                              _StepperLine(active: step >= 2),
                              _StepperNode(icon: Icons.person_outline_rounded, label: 'Verified', active: step >= 2),
                              _StepperLine(active: step >= 3),
                              _StepperNode(icon: Icons.check_circle_outline_rounded, label: 'Active', active: step >= 3),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text('VEHICLE INFORMATION', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, letterSpacing: 0.8, color: Color(0xFF425B7D))),
                    const SizedBox(height: 8),
                    LiquidGlassCard(
                      radius: 20,
                      opacity: 0.94,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_services.isNotEmpty)
                            DropdownButtonFormField<String>(
                              initialValue: _selectedServiceId,
                              decoration: const InputDecoration(
                                labelText: 'SERVICE TYPE *',
                                prefixIcon: Icon(Icons.work_outline_rounded, color: Color(0xFF0052CC)),
                              ),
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
                              decoration: const InputDecoration(
                                labelText: 'VEHICLE TYPE *',
                                prefixIcon: Icon(Icons.two_wheeler_rounded, color: Color(0xFF0052CC)),
                              ),
                              items: tiers.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                              onChanged: (v) => setState(() => _selectedTier = v),
                            ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _plateCtrl,
                            textCapitalization: TextCapitalization.characters,
                            decoration: InputDecoration(
                              labelText: 'NUMBER PLATE *',
                              hintText: 'e.g. UP32 AB 1234',
                              prefixIcon: Container(
                                margin: const EdgeInsets.all(8),
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                decoration: BoxDecoration(color: const Color(0xFFEAF3FF), borderRadius: BorderRadius.circular(6)),
                                child: const Text('IND', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF0052CC))),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _seatCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'SEAT COUNT *',
                              prefixIcon: Icon(Icons.event_seat_outlined, color: Color(0xFF0052CC)),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _nameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'VEHICLE NAME *',
                              hintText: 'e.g. Honda Activa 6G',
                              prefixIcon: Icon(Icons.directions_car_outlined, color: Color(0xFF0052CC)),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('VEHICLE IMAGES (max 6)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFF425B7D))),
                        Text('${_vehicleImages.length} / 6 uploaded', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF0052CC))),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        ..._vehicleImages.asMap().entries.map(
                          (e) => Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: e.value.startsWith('data:image')
                                    ? Image.memory(base64Decode(e.value.split(',').last), width: 88, height: 88, fit: BoxFit.cover)
                                    : Image.network(e.value, width: 88, height: 88, fit: BoxFit.cover),
                              ),
                              Positioned(
                                right: 2,
                                top: 2,
                                child: GestureDetector(
                                  onTap: () => setState(() => _vehicleImages.removeAt(e.key)),
                                  child: Container(
                                    padding: const EdgeInsets.all(2),
                                    decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                                    child: const Icon(Icons.close, color: Colors.white, size: 14),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_vehicleImages.length < 6)
                          InkWell(
                            onTap: _addImage,
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              width: 88,
                              height: 88,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEAF3FF),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: const Color(0xFF0052CC), width: 1.4),
                              ),
                              child: const Icon(Icons.add_a_photo_rounded, color: Color(0xFF0052CC), size: 28),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFE0ECFA))),
                      child: const Text(
                        'Tips for better verification: Clear photo  •  All angles  •  Good lighting  •  Number plate visible',
                        style: TextStyle(fontSize: 11.5, color: Color(0xFF425B7D), fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                child: Column(
                  children: [
                    FigmaPrimaryButton(
                      label: 'Save & Submit for Verification',
                      backgroundColor: const Color(0xFF0052CC),
                      foregroundColor: Colors.white,
                      loading: _saving,
                      onPressed: _submit,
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

class _StepperNode extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;

  const _StepperNode({required this.icon, required this.label, required this.active});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? const Color(0xFF0052CC) : const Color(0xFFEAF3FF),
            border: Border.all(color: active ? const Color(0xFF0052CC) : const Color(0xFFCCE2FF), width: 1.4),
          ),
          child: Icon(icon, size: 17, color: active ? Colors.white : const Color(0xFF6B7B93)),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 9.2,
            fontWeight: active ? FontWeight.w900 : FontWeight.w600,
            color: active ? const Color(0xFF0052CC) : AppTheme.textMuted,
          ),
        ),
      ],
    );
  }
}

class _StepperLine extends StatelessWidget {
  final bool active;
  const _StepperLine({required this.active});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        height: 2.5,
        margin: const EdgeInsets.only(bottom: 16),
        color: active ? const Color(0xFF0052CC) : const Color(0xFFD6E6FA),
      ),
    );
  }
}
