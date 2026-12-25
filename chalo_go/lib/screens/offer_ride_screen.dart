import 'package:material_ui/material_ui.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../services/places_service.dart';
import '../theme/app_theme.dart';
import '../widgets/fare_breakdown_card.dart';
import '../widgets/figma_widgets.dart';
import '../widgets/place_search_field.dart';
import '../widgets/ride_popups.dart';

class OfferRideScreen extends StatefulWidget {
  final ApiService api;
  const OfferRideScreen({super.key, required this.api});

  @override
  State<OfferRideScreen> createState() => _OfferRideScreenState();
}

class _OfferRideScreenState extends State<OfferRideScreen> {
  SelectedPlace? _origin;
  SelectedPlace? _dest;
  RoadDistanceResult? _roadInfo;
  bool _detectingGps = true;
  bool _calcDistance = false;
  String _vehicleType = 'car';
  int _seats = 3;
  bool _acceptsParcel = true;
  final _notesCtrl = TextEditingController();
  bool _posting = false;

  @override
  void initState() {
    super.initState();
    _autoDetectOrigin();
  }

  Future<void> _autoDetectOrigin() async {
    setState(() => _detectingGps = true);
    final place = await PlacesService.detectCurrentPlace(widget.api);
    if (!mounted) return;
    setState(() {
      if (place != null) _origin = place;
      _detectingGps = false;
    });
    _refreshDistance();
  }

  Future<void> _refreshDistance() async {
    if (_origin == null || _dest == null) return;
    setState(() => _calcDistance = true);
    final info = await PlacesService.fetchRoadDistance(widget.api, _origin!, _dest!);
    if (!mounted) return;
    setState(() {
      _roadInfo = info;
      _calcDistance = false;
    });
  }

  Future<void> _post() async {
    if (_origin == null || _dest == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('कृपया प्रस्थान और गंतव्य दोनों स्थान खोजकर चुनें।')),
      );
      return;
    }
    setState(() => _posting = true);
    try {
      await widget.api.offerRide(
        origin: _origin!,
        dest: _dest!,
        vehicleType: _vehicleType,
        totalSeats: _seats,
        acceptsParcel: _acceptsParcel,
        notes: _notesCtrl.text.trim(),
      );
      if (!mounted) return;
      final dist = _roadInfo?.distanceKm ?? ApiService.estimateDistanceKm(_origin!, _dest!);
      final est = ApiService.localEstimateRide(distanceKm: dist, vehicleType: _vehicleType);
      await showRidePostedAnimatedDialog(
        context,
        vehicleType: _vehicleType,
        originName: _origin!.name,
        destName: _dest!.name,
        seats: _seats,
        fare: est.providerEarning,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.api.language);
    final double? dist = _roadInfo?.distanceKm ??
        ((_origin != null && _dest != null) ? ApiService.estimateDistanceKm(_origin!, _dest!) : null);
    final fare = dist != null
        ? ApiService.localEstimateRide(distanceKm: dist, vehicleType: _vehicleType)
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
                eyebrow: s.isHi ? '01  /  राइड दें' : '01  /  Offer Ride',
                onBack: () => Navigator.pop(context),
              ),
              const SizedBox(height: 16),
              Text(
                s.isHi ? 'अपनी यात्रा पोस्ट करें' : 'Post your ride',
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppTheme.textDark),
              ),
              const SizedBox(height: 4),
              Text(
                s.isHi ? 'कहीं की भी यात्रा खोजें और खाली सीट साझा करें।' : 'Search any origin & destination.',
                style: const TextStyle(fontSize: 13.5, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: ListView(
                  children: [
                    PlaceSearchField(
                      api: widget.api,
                      label: s.isHi ? 'प्रस्थान स्थान (From)' : 'Origin (From)',
                      placeholder: s.isHi ? 'प्रस्थान स्थान खोजें या GPS दबाएँ' : 'Search origin or tap GPS',
                      icon: Icons.trip_origin,
                      value: _origin,
                      loadingGps: _detectingGps,
                      showGpsButton: true,
                      onDetectGps: _autoDetectOrigin,
                      onSelected: (p) {
                        setState(() => _origin = p);
                        _refreshDistance();
                      },
                    ),
                    const SizedBox(height: 10),
                    PlaceSearchField(
                      api: widget.api,
                      label: s.isHi ? 'गंतव्य स्थान (To)' : 'Destination (To)',
                      placeholder: s.isHi ? 'जहाँ जाना है वहाँ का नाम लिखें...' : 'Search destination...',
                      icon: Icons.flag_outlined,
                      value: _dest,
                      biasLat: _origin?.lat,
                      biasLng: _origin?.lng,
                      onSelected: (p) {
                        setState(() => _dest = p);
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
                    DropdownButtonFormField<String>(
                      initialValue: _vehicleType,
                      decoration: InputDecoration(
                        labelText: s.isHi ? 'वाहन प्रकार' : 'Vehicle Type',
                        prefixIcon: const Icon(Icons.directions_car_outlined, color: AppTheme.textMuted),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'bike', child: Text('Bike (बाइक)')),
                        DropdownMenuItem(value: 'auto', child: Text('Auto (ऑटो)')),
                        DropdownMenuItem(value: 'car', child: Text('Car (कार)')),
                        DropdownMenuItem(value: 'suv', child: Text('SUV (एसयूवी)')),
                      ],
                      onChanged: (v) => setState(() => _vehicleType = v!),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: AppTheme.cardBorder),
                      ),
                      child: Row(
                        children: [
                          Text(s.isHi ? 'खाली सीटें:' : 'Seats:', style: const TextStyle(fontWeight: FontWeight.w600, color: AppTheme.textMuted)),
                          const Spacer(),
                          for (final n in [1, 2, 3, 4])
                            Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: ChoiceChip(
                                label: Text('$n'),
                                selected: _seats == n,
                                selectedColor: AppTheme.primaryGreen,
                                labelStyle: TextStyle(color: _seats == n ? Colors.white : AppTheme.textDark, fontWeight: FontWeight.w700),
                                visualDensity: VisualDensity.compact,
                                onSelected: (_) => setState(() => _seats = n),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: AppTheme.cardBorder),
                      ),
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        activeThumbColor: AppTheme.primaryGreen,
                        value: _acceptsParcel,
                        onChanged: (v) => setState(() => _acceptsParcel = v),
                        title: Text(
                          s.isHi ? 'रास्ते में छोटा पार्सल भी ले जाएँ?' : 'Also carry parcels on route?',
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _notesCtrl,
                      decoration: InputDecoration(
                        labelText: s.isHi ? 'यात्रा निर्देश (वैकल्पिक)' : 'Trip notes (optional)',
                        hintText: s.isHi ? 'जैसे: AC कार, समय पर प्रस्थान' : 'e.g. AC car, punctual departure',
                      ),
                    ),
                    if (fare != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        s.isHi ? 'सुझाया गया किराया और आपकी कमाई (प्रति सीट)' : 'Suggested fare & earning (per seat)',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppTheme.textDark),
                      ),
                      const SizedBox(height: 8),
                      FareBreakdownCard(fare: fare, s: s),
                    ],
                    const SizedBox(height: 10),
                  ],
                ),
              ),
              FigmaPrimaryButton(
                label: s.isHi ? 'राइड पोस्ट करें' : 'Post Ride',
                backgroundColor: const Color(0xFFFF7A00),
                foregroundColor: Colors.white,
                loading: _posting,
                onPressed: _post,
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}
