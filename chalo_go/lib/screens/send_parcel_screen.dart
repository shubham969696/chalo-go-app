import 'package:material_ui/material_ui.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../services/places_service.dart';
import '../theme/app_theme.dart';
import '../widgets/fare_breakdown_card.dart';
import '../widgets/figma_widgets.dart';
import '../widgets/place_search_field.dart';

/// Send Parcel (`01 / पार्सल भेजें`) with real GPS auto-detect & Google-style place search.
class SendParcelScreen extends StatefulWidget {
  final ApiService api;
  const SendParcelScreen({super.key, required this.api});

  @override
  State<SendParcelScreen> createState() => _SendParcelScreenState();
}

class _SendParcelScreenState extends State<SendParcelScreen> {
  SelectedPlace? _pickup;
  SelectedPlace? _drop;
  RoadDistanceResult? _roadInfo;
  bool _detectingGps = true;
  bool _calcDistance = false;
  String _parcelType = 'document';
  String _size = 'small';
  double _weightKg = 1.5;
  bool _fragile = false;
  bool _prohibitedConfirmed = false;
  final _recvNameCtrl = TextEditingController();
  final _recvPhoneCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _autoDetectPickup();
  }

  Future<void> _autoDetectPickup() async {
    setState(() => _detectingGps = true);
    final place = await PlacesService.detectCurrentPlace(widget.api);
    if (!mounted) return;
    setState(() {
      if (place != null) _pickup = place;
      _detectingGps = false;
    });
    _refreshDistance();
  }

  Future<void> _refreshDistance() async {
    if (_pickup == null || _drop == null) return;
    setState(() => _calcDistance = true);
    final info = await PlacesService.fetchRoadDistance(widget.api, _pickup!, _drop!);
    if (!mounted) return;
    setState(() {
      _roadInfo = info;
      _calcDistance = false;
    });
  }

  Future<void> _submit(AppStrings s) async {
    if (_pickup == null || _drop == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('कृपया पिकअप और डिलीवरी दोनों स्थान खोजकर चुनें।')),
      );
      return;
    }
    if (_recvNameCtrl.text.trim().isEmpty || _recvPhoneCtrl.text.trim().length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.isHi ? 'प्राप्तकर्ता का सही नाम और 10 अंकों का मोबाइल नंबर डालें।' : 'Enter receiver name & phone.')),
      );
      return;
    }
    if (!_prohibitedConfirmed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.isHi
              ? 'कृपया पुष्टि करें कि पार्सल में कोई प्रतिबंधित सामान नहीं है।'
              : 'Please confirm no prohibited items are inside.'),
        ),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      final p = await widget.api.createParcel(
        pickup: _pickup!,
        drop: _drop!,
        receiverName: _recvNameCtrl.text.trim(),
        receiverPhone: _recvPhoneCtrl.text.trim(),
        parcelType: _parcelType,
        size: _size,
        weightKg: _weightKg,
        isFragile: _fragile,
        description: _descCtrl.text.trim(),
        prohibitedConfirmed: _prohibitedConfirmed,
      );
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: AppTheme.surfaceBg,
          title: Text(s.isHi ? 'पार्सल अनुरोध पोस्ट हुआ!' : 'Parcel Request Posted!'),
          content: Text(
            s.isHi
                ? 'कुल शुल्क: ₹${p.totalAmount.toStringAsFixed(0)}\nपिकअप OTP: ${p.pickupOtp ?? "—"}\nडिलीवरी OTP: ${p.deliveryOtp ?? "—"}\n\nडिलीवरी OTP प्राप्तकर्ता को साझा करें।'
                : 'Total: ₹${p.totalAmount.toStringAsFixed(0)}\nPickup OTP: ${p.pickupOtp ?? "—"}\nDelivery OTP: ${p.deliveryOtp ?? "—"}',
          ),
          actions: [
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                Navigator.pop(context);
              },
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.api.language);
    final double? dist = _roadInfo?.distanceKm ??
        ((_pickup != null && _drop != null) ? ApiService.estimateDistanceKm(_pickup!, _drop!) : null);
    final fare = dist != null
        ? ApiService.localEstimateParcel(distanceKm: dist, size: _size, weightKg: _weightKg, isFragile: _fragile)
        : null;

    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FigmaTopBar(
                eyebrow: s.isHi ? '01  /  पार्सल भेजें' : '01  /  Send Parcel',
                onBack: () => Navigator.pop(context),
              ),
              const SizedBox(height: 16),
              Text(
                s.isHi ? 'पार्सल की जानकारी' : 'Parcel Details',
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppTheme.textDark),
              ),
              const SizedBox(height: 4),
              Text(
                s.isHi ? 'कहीं से कहीं भी भेजें — GPS और लाइव सर्च के साथ।' : 'Search any pickup & drop location.',
                style: const TextStyle(fontSize: 13.5, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: ListView(
                  children: [
                    PlaceSearchField(
                      api: widget.api,
                      label: s.isHi ? 'पिकअप स्थान (From)' : 'Pickup (From)',
                      placeholder: s.isHi ? 'पता / 6-अंक PIN कोड या GPS' : 'Address / PIN code or GPS',
                      icon: Icons.alt_route_rounded,
                      value: _pickup,
                      loadingGps: _detectingGps,
                      showGpsButton: true,
                      onDetectGps: _autoDetectPickup,
                      onSelected: (p) {
                        setState(() => _pickup = p);
                        _refreshDistance();
                      },
                    ),
                    const SizedBox(height: 10),
                    PlaceSearchField(
                      api: widget.api,
                      label: s.isHi ? 'डिलीवरी स्थान (To)' : 'Drop (To)',
                      placeholder: s.isHi ? 'पता या 6-अंक PIN कोड खोजें...' : 'Search address or 6-digit PIN...',
                      icon: Icons.location_on_outlined,
                      value: _drop,
                      biasLat: _pickup?.lat,
                      biasLng: _pickup?.lng,
                      onSelected: (p) {
                        setState(() => _drop = p);
                        _refreshDistance();
                      },
                    ),
                    if (_calcDistance || _roadInfo != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF7A00).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFFF7A00).withValues(alpha: 0.25)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.route_rounded, size: 18, color: Color(0xFFFF7A00)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _calcDistance
                                    ? 'सड़क दूरी निकाली जा रही है...'
                                    : 'असली सड़क दूरी: ${_roadInfo!.distanceKm} km · ~${_roadInfo!.durationMin} मिनट',
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.textDark),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _parcelType,
                            decoration: InputDecoration(labelText: s.isHi ? 'प्रकार' : 'Type'),
                            items: const [
                              DropdownMenuItem(value: 'document', child: Text('दस्तावेज़')),
                              DropdownMenuItem(value: 'food', child: Text('खाना')),
                              DropdownMenuItem(value: 'clothes', child: Text('कपड़े')),
                              DropdownMenuItem(value: 'medicine', child: Text('दवाइयाँ')),
                              DropdownMenuItem(value: 'electronics', child: Text('इलेक्ट्रॉनिक्स')),
                              DropdownMenuItem(value: 'other', child: Text('अन्य')),
                            ],
                            onChanged: (v) => setState(() => _parcelType = v!),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _size,
                            decoration: InputDecoration(labelText: s.isHi ? 'आकार' : 'Size'),
                            items: const [
                              DropdownMenuItem(value: 'small', child: Text('छोटा / S')),
                              DropdownMenuItem(value: 'medium', child: Text('मध्यम / M')),
                              DropdownMenuItem(value: 'large', child: Text('बड़ा / L')),
                            ],
                            onChanged: (v) => setState(() => _size = v!),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: AppTheme.cardBorder),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(s.isHi ? 'वज़न (kg)' : 'Weight (kg)', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textMuted)),
                              Text('${_weightKg.toStringAsFixed(1)} kg', style: const TextStyle(fontWeight: FontWeight.w800)),
                            ],
                          ),
                          Slider(
                            value: _weightKg,
                            min: 0.5,
                            max: 20,
                            divisions: 39,
                            activeColor: AppTheme.primaryGreen,
                            onChanged: (v) => setState(() => _weightKg = v),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: AppTheme.cardBorder),
                      ),
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _fragile,
                        activeThumbColor: AppTheme.primaryGreen,
                        onChanged: (v) => setState(() => _fragile = v),
                        title: Text(s.isHi ? 'नाज़ुक वस्तु (+₹20 विशेष हैंडलिंग)' : 'Fragile item (+₹20 handling)', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _recvNameCtrl,
                      decoration: InputDecoration(
                        labelText: s.isHi ? 'प्राप्तकर्ता का नाम *' : 'Receiver Name *',
                        prefixIcon: const Icon(Icons.person_outline, color: AppTheme.textMuted),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _recvPhoneCtrl,
                      keyboardType: TextInputType.phone,
                      maxLength: 10,
                      decoration: InputDecoration(
                        labelText: s.isHi ? 'प्राप्तकर्ता का मोबाइल *' : 'Receiver Phone *',
                        prefixText: '+91  ',
                        counterText: '',
                        prefixIcon: const Icon(Icons.phone_outlined, color: AppTheme.textMuted),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _descCtrl,
                      decoration: InputDecoration(
                        labelText: s.isHi ? 'सामान का विवरण' : 'Item description',
                        hintText: s.isHi ? 'जैसे: किताबें / सीलबंद फाइल' : 'e.g. books / sealed file',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.softGreen,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _prohibitedConfirmed,
                        activeColor: AppTheme.primaryGreen,
                        onChanged: (v) => setState(() => _prohibitedConfirmed = v ?? false),
                        title: Text(
                          s.isHi
                              ? 'प्रतिबंधित, खतरनाक या अवैध सामान नहीं है।'
                              : 'I confirm no prohibited, hazardous, or illegal items.',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.textDark),
                        ),
                      ),
                    ),
                    if (fare != null) ...[
                      const SizedBox(height: 12),
                      FareBreakdownCard(fare: fare, s: s),
                    ],
                    const SizedBox(height: 10),
                  ],
                ),
              ),
              FigmaPrimaryButton(
                label: s.isHi ? 'पार्सल अनुरोध पोस्ट करें' : 'Post Parcel Request',
                backgroundColor: const Color(0xFFFF7A00),
                foregroundColor: Colors.white,
                loading: _submitting,
                onPressed: () => _submit(s),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}
