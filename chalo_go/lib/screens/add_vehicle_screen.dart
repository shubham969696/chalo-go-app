import 'package:material_ui/material_ui.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

/// Liquid Glass Vehicle Management screen — add Bike/Auto/Car/SUV & view registered vehicles.
class AddVehicleScreen extends StatefulWidget {
  final ApiService api;
  const AddVehicleScreen({super.key, required this.api});

  @override
  State<AddVehicleScreen> createState() => _AddVehicleScreenState();
}

class _AddVehicleScreenState extends State<AddVehicleScreen> {
  String _type = 'bike';
  final _modelCtrl = TextEditingController();
  final _regCtrl = TextEditingController();
  int _seats = 1;
  bool _saving = false;
  bool _loadingList = true;
  List<Map<String, dynamic>> _vehicles = [];

  static const _types = [
    (key: 'bike', label: 'बाइक', icon: Icons.two_wheeler_rounded, seats: 1),
    (key: 'auto', label: 'ऑटो', icon: Icons.electric_rickshaw_rounded, seats: 3),
    (key: 'car', label: 'कार', icon: Icons.directions_car_filled_rounded, seats: 4),
    (key: 'suv', label: 'SUV', icon: Icons.airport_shuttle_rounded, seats: 6),
  ];

  @override
  void initState() {
    super.initState();
    _loadVehicles();
  }

  @override
  void dispose() {
    _modelCtrl.dispose();
    _regCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadVehicles() async {
    setState(() => _loadingList = true);
    try {
      final list = await widget.api.fetchVehicles();
      if (mounted) setState(() => _vehicles = list);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingList = false);
    }
  }

  Future<void> _save() async {
    final model = _modelCtrl.text.trim();
    final reg = _regCtrl.text.trim().toUpperCase();
    if (model.isEmpty || reg.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('कृपया गाड़ी का सही मॉडल और नंबर प्लेट (जैसे UP32AB1234) डालें।')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.api.registerVehicle(_type, model, reg, _seats);
      _modelCtrl.clear();
      _regCtrl.clear();
      await _loadVehicles();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('वाहन सफलतापूर्वक जोड़ा गया! ✅'), backgroundColor: Color(0xFF006BD6)),
      );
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
    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FigmaTopBar(eyebrow: 'सेटिंग्स / मेरा वाहन', onBack: () => Navigator.pop(context)),
                const SizedBox(height: 12),
                const Text('वाहन जोड़ें', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppTheme.textDark)),
                const SizedBox(height: 3),
                const Text('अपनी बाइक, ऑटो, कार या SUV की जानकारी जोड़ें।', style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
                const SizedBox(height: 14),
                Expanded(
                  child: ListView(
                    children: [
                      LiquidGlassCard(
                        radius: 22,
                        opacity: 0.82,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('वाहन प्रकार चुनें', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                            const SizedBox(height: 10),
                            Row(
                              children: _types.map((t) {
                                final active = _type == t.key;
                                return Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 3),
                                    child: GestureDetector(
                                      onTap: () => setState(() {
                                        _type = t.key;
                                        _seats = t.seats;
                                      }),
                                      child: AnimatedContainer(
                                        duration: const Duration(milliseconds: 180),
                                        padding: const EdgeInsets.symmetric(vertical: 12),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(14),
                                          gradient: active
                                              ? const LinearGradient(colors: [Color(0xFF005BEA), Color(0xFF00B4FF)])
                                              : null,
                                          color: active ? null : Colors.white.withValues(alpha: 0.72),
                                          border: Border.all(color: active ? Colors.transparent : AppTheme.cardBorder),
                                        ),
                                        child: Column(
                                          children: [
                                            Icon(t.icon, size: 22, color: active ? Colors.white : const Color(0xFF006BD6)),
                                            const SizedBox(height: 4),
                                            Text(
                                              t.label,
                                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: active ? Colors.white : AppTheme.textDark),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 14),
                            TextField(
                              controller: _modelCtrl,
                              decoration: const InputDecoration(
                                labelText: 'गाड़ी / बाइक मॉडल *',
                                hintText: 'जैसे: Honda Shine / Swift Dzire',
                                prefixIcon: Icon(Icons.directions_car_outlined, color: Color(0xFF006BD6)),
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _regCtrl,
                              textCapitalization: TextCapitalization.characters,
                              decoration: const InputDecoration(
                                labelText: 'नंबर प्लेट (Registration No.) *',
                                hintText: 'UP32AB1234',
                                prefixIcon: Icon(Icons.confirmation_number_outlined, color: Color(0xFF006BD6)),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                const Text('बैठने की सीटें:', style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.textDark)),
                                const Spacer(),
                                IconButton(
                                  icon: const Icon(Icons.remove_circle_outline_rounded),
                                  onPressed: _seats > 1 ? () => setState(() => _seats--) : null,
                                ),
                                Text('$_seats', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                                IconButton(
                                  icon: const Icon(Icons.add_circle_outline_rounded),
                                  onPressed: _seats < 8 ? () => setState(() => _seats++) : null,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            FigmaPrimaryButton(
                              label: 'वाहन सहेजें',
                              backgroundColor: const Color(0xFF006BD6),
                              foregroundColor: Colors.white,
                              loading: _saving,
                              onPressed: _save,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text('मेरी जोड़ी गई गाड़ियाँ', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                      const SizedBox(height: 8),
                      if (_loadingList)
                        const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
                      else if (_vehicles.isEmpty)
                        const LiquidGlassCard(
                          opacity: 0.65,
                          child: Text('अभी कोई वाहन नहीं जोड़ा गया है।', style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
                        )
                      else
                        ..._vehicles.map((v) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: LiquidGlassCard(
                                radius: 18,
                                opacity: 0.80,
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF006BD6).withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(13),
                                      ),
                                      child: const Icon(Icons.directions_car_filled_rounded, color: Color(0xFF006BD6)),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(v['brand_model']?.toString() ?? '', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
                                          Text(
                                            '${v['registration_number']} · ${v['seat_capacity']} सीट · ${(v['vehicle_type'] ?? '').toString().toUpperCase()}',
                                            style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const FigmaPill(label: 'सक्रिय', background: Color(0xFFD8F5E3), foreground: Color(0xFF0C6B37)),
                                  ],
                                ),
                              ),
                            )),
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
