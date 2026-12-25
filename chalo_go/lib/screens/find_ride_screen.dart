import 'package:material_ui/material_ui.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/places_service.dart';
import '../theme/app_theme.dart';
import '../widgets/fare_breakdown_card.dart';
import '../widgets/figma_widgets.dart';
import '../widgets/place_search_field.dart';

/// Find a ride (`01 / राइड बुकिंग`) & Ride results (`02 / राइड बुकिंग`)
/// with real GPS auto-detect for `From`, Google-style autocomplete search for `From`/`To`,
/// and real road distance calculation (no hardcoded dropdowns!).
class FindRideScreen extends StatefulWidget {
  final ApiService api;
  const FindRideScreen({super.key, required this.api});

  @override
  State<FindRideScreen> createState() => _FindRideScreenState();
}

class _FindRideScreenState extends State<FindRideScreen> {
  SelectedPlace? _pickup;
  SelectedPlace? _drop;
  RoadDistanceResult? _roadInfo;
  bool _detectingGps = true;
  bool _calcDistance = false;
  int _seats = 1;
  double _maxDetourKm = 12;
  bool _loading = false;
  bool _showResults = false;
  String _sortBy = 'match';
  List<RideMatch> _matches = [];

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
    _refreshRoadDistance();
  }

  Future<void> _refreshRoadDistance() async {
    if (_pickup == null || _drop == null) return;
    setState(() => _calcDistance = true);
    final info = await PlacesService.fetchRoadDistance(widget.api, _pickup!, _drop!);
    if (!mounted) return;
    setState(() {
      _roadInfo = info;
      _calcDistance = false;
    });
  }

  Future<void> _search() async {
    if (_pickup == null || _drop == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('कृपया पिकअप और गंतव्य दोनों स्थान चुनें।')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      final res = await widget.api.searchRides(
        pickup: _pickup!,
        drop: _drop!,
        seats: _seats,
        maxDetourKm: _maxDetourKm,
      );
      setState(() {
        _matches = res;
        _showResults = true;
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<RideMatch> get _sortedMatches {
    final copy = [..._matches];
    if (_sortBy == 'fare') {
      copy.sort((a, b) => a.fare.totalAmount.compareTo(b.fare.totalAmount));
    } else if (_sortBy == 'detour') {
      copy.sort((a, b) => a.detourMin.compareTo(b.detourMin));
    } else {
      copy.sort((a, b) => b.matchScore.compareTo(a.matchScore));
    }
    return copy;
  }

  Future<void> _book(RideMatch m, AppStrings s) async {
    if (_pickup == null || _drop == null) return;
    final confirm = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.isHi ? 'बुकिंग की पुष्टि और किराया विवरण' : 'Confirm Booking & Fare',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.textDark),
            ),
            const SizedBox(height: 6),
            Text('${_pickup!.name} → ${_drop!.name} · $_seats सीट', style: const TextStyle(color: AppTheme.textMuted, fontSize: 13)),
            const SizedBox(height: 12),
            FareBreakdownCard(fare: m.fare, s: s),
            const SizedBox(height: 16),
            FigmaPrimaryButton(
              label: s.isHi ? 'राइड अनुरोध भेजें' : 'Send Ride Request',
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        ),
      ),
    );
    if (confirm != true) return;
    try {
      final booking = await widget.api.bookRide(match: m, pickup: _pickup!, drop: _drop!, seats: _seats);
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: AppTheme.surfaceBg,
          title: Text(s.isHi ? 'बुकिंग अनुरोध भेजा गया!' : 'Booking Requested!'),
          content: Text(
            s.isHi
                ? 'ड्राइवर: ${booking.driverName}\nकुल किराया: ₹${booking.totalAmount.toStringAsFixed(0)}\nस्टार्ट OTP: ${booking.startOtp ?? "—"}\n\nबुकिंग टैब से स्थिति देखें और भुगतान करें।'
                : 'Driver: ${booking.driverName}\nTotal: ₹${booking.totalAmount.toStringAsFixed(0)}\nStart OTP: ${booking.startOtp ?? "—"}',
          ),
          actions: [
            ElevatedButton(onPressed: () => Navigator.pop(context), child: const Text('OK')),
          ],
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.api.language);
    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FigmaTopBar(
                eyebrow: _showResults
                    ? (s.isHi ? '02  /  राइड बुकिंग' : '02  /  Ride Results')
                    : (s.isHi ? '01  /  राइड बुकिंग' : '01  /  Find Ride'),
                onBack: () {
                  if (_showResults) {
                    setState(() => _showResults = false);
                  } else {
                    Navigator.pop(context);
                  }
                },
              ),
              const SizedBox(height: 18),
              if (!_showResults) ...[
                Text(
                  s.isHi ? 'राइड खोजें' : 'Find a Ride',
                  style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                ),
                const SizedBox(height: 4),
                Text(
                  s.isHi ? 'कहीं भी जाने के लिए लोकेशन खोजें — From अपने आप डिटेक्ट होता है।' : 'Search any location across India.',
                  style: const TextStyle(fontSize: 13.5, color: AppTheme.textMuted),
                ),
                const SizedBox(height: 18),
                Expanded(
                  child: ListView(
                    children: [
                      PlaceSearchField(
                        api: widget.api,
                        label: s.isHi ? 'कहाँ से (From)' : 'From (Pickup)',
                        placeholder: s.isHi ? 'पिकअप स्थान खोजें या GPS दबाएँ' : 'Search pickup or tap GPS',
                        icon: Icons.my_location_rounded,
                        value: _pickup,
                        loadingGps: _detectingGps,
                        showGpsButton: true,
                        onDetectGps: _autoDetectPickup,
                        onSelected: (place) {
                          setState(() => _pickup = place);
                          _refreshRoadDistance();
                        },
                      ),
                      const SizedBox(height: 10),
                      PlaceSearchField(
                        api: widget.api,
                        label: s.isHi ? 'कहाँ जाना है? (To)' : 'To (Drop)',
                        placeholder: s.isHi ? 'शहर, गाँव, स्टेशन या जगह खोजें...' : 'Search city, village, station...',
                        icon: Icons.location_on_outlined,
                        value: _drop,
                        biasLat: _pickup?.lat,
                        biasLng: _pickup?.lng,
                        onSelected: (place) {
                          setState(() => _drop = place);
                          _refreshRoadDistance();
                        },
                      ),
                      if (_calcDistance || _roadInfo != null) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                          decoration: BoxDecoration(
                            color: const Color(0xFF006BD6).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFF006BD6).withValues(alpha: 0.25)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.route_rounded, size: 19, color: Color(0xFF006BD6)),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  _calcDistance
                                      ? (s.isHi ? 'असली सड़क दूरी निकाली जा रही है...' : 'Calculating road distance...')
                                      : '${s.isHi ? "असली सड़क दूरी" : "Road distance"}: ${_roadInfo!.distanceKm} km · ~${_roadInfo!.durationMin} min (${_roadInfo!.provider.toUpperCase()})',
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF042B5E)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(color: AppTheme.cardBorder),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.person_outline_rounded, color: AppTheme.textMuted, size: 20),
                            const SizedBox(width: 12),
                            Text(s.isHi ? 'यात्री' : 'Seats', style: const TextStyle(fontSize: 13, color: AppTheme.textMuted, fontWeight: FontWeight.w600)),
                            const Spacer(),
                            for (final n in [1, 2, 3])
                              Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: ChoiceChip(
                                  label: Text('$n'),
                                  selected: _seats == n,
                                  selectedColor: AppTheme.primaryGreen,
                                  labelStyle: TextStyle(
                                    color: _seats == n ? Colors.white : AppTheme.textDark,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  onSelected: (_) => setState(() => _seats = n),
                                ),
                              ),
                          ],
                        ),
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
                                Text(s.isHi ? 'अधिकतम अतिरिक्त दूरी' : 'Max extra detour', style: const TextStyle(fontSize: 12, color: AppTheme.textMuted, fontWeight: FontWeight.w600)),
                                Text('${_maxDetourKm.round()} km', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                              ],
                            ),
                            Slider(
                              value: _maxDetourKm,
                              min: 3,
                              max: 20,
                              divisions: 17,
                              activeColor: AppTheme.primaryGreen,
                              onChanged: (v) => setState(() => _maxDetourKm = v),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      FigmaInfoBanner(
                        icon: Icons.alt_route_rounded,
                        text: s.isHi
                            ? 'मैच वास्तविक सड़क रूट, समय और उपलब्ध सीटों के आधार पर दिखते हैं।'
                            : 'Matches are ranked by road route, timing and available seats.',
                      ),
                    ],
                  ),
                ),
                FigmaPrimaryButton(
                  label: s.isHi ? 'राइड खोजें' : 'Search Rides',
                  backgroundColor: const Color(0xFF006BD6),
                  foregroundColor: Colors.white,
                  loading: _loading,
                  onPressed: _search,
                ),
              ] else ...[
                Text(
                  s.isHi ? 'मिलती हुई राइडें' : 'Matching Rides',
                  style: const TextStyle(fontSize: 29, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_pickup?.name ?? ""} → ${_drop?.name ?? ""} · $_seats ${s.isHi ? "यात्री" : "seat"}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _SortPill(label: s.isHi ? 'सबसे अच्छा मैच' : 'Best match', active: _sortBy == 'match', onTap: () => setState(() => _sortBy = 'match')),
                    const SizedBox(width: 8),
                    _SortPill(label: s.isHi ? 'समय' : 'Detour', active: _sortBy == 'detour', onTap: () => setState(() => _sortBy = 'detour')),
                    const SizedBox(width: 8),
                    _SortPill(label: s.isHi ? 'किराया' : 'Fare', active: _sortBy == 'fare', onTap: () => setState(() => _sortBy = 'fare')),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: _sortedMatches.isEmpty
                      ? Center(
                          child: FigmaInfoBanner(
                            icon: Icons.search_off_rounded,
                            text: s.isHi
                                ? 'इस रूट के लिए अभी कोई राइड नहीं मिली। अतिरिक्त दूरी सीमा बढ़ाकर फिर खोजें।'
                                : 'No rides matched. Try increasing the detour radius.',
                          ),
                        )
                      : ListView(
                          children: [
                            ..._sortedMatches.map((m) => InkWell(
                                  onTap: () => _book(m, s),
                                  borderRadius: BorderRadius.circular(16),
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 12),
                                    padding: const EdgeInsets.all(15),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: AppTheme.cardBorder),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        FigmaPill(
                                          label: s.isHi ? 'मैच · +${m.detourMin} मिनट' : 'Match · +${m.detourMin} min',
                                          background: AppTheme.lime,
                                          foreground: AppTheme.textDark,
                                        ),
                                        const SizedBox(height: 12),
                                        Row(
                                          children: [
                                            Container(
                                              width: 44,
                                              height: 44,
                                              decoration: BoxDecoration(
                                                color: AppTheme.softGreen,
                                                borderRadius: BorderRadius.circular(13),
                                              ),
                                              child: const Icon(Icons.directions_car_filled_rounded, color: AppTheme.textDark, size: 22),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      Flexible(
                                                        child: Text(
                                                          m.ride.driverName,
                                                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                                                        ),
                                                      ),
                                                      if (m.ride.driverVerified) ...[
                                                        const SizedBox(width: 4),
                                                        const Icon(Icons.verified_rounded, size: 15, color: AppTheme.emerald),
                                                      ],
                                                    ],
                                                  ),
                                                  Text(
                                                    '${s.isHi ? "सत्यापित चालक" : "Driver"} · ${m.ride.driverRating} ★',
                                                    style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Text(
                                              '₹${m.fare.totalAmount.toStringAsFixed(0)}',
                                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        Text(
                                          '${m.ride.vehicleModel} · ${m.ride.availableSeats} ${s.isHi ? "सीटें" : "seats"} · +${m.totalDetourKm} km',
                                          style: const TextStyle(fontSize: 12.5, color: AppTheme.textMuted),
                                        ),
                                      ],
                                    ),
                                  ),
                                )),
                            const SizedBox(height: 4),
                            FigmaInfoBanner(
                              icon: Icons.verified_user_outlined,
                              text: s.isHi
                                  ? 'कुल किराया दिखाया गया है। बुकिंग से पहले चालक की मंज़ूरी ज़रूरी है।'
                                  : 'Total fare shown upfront. Driver approval required before confirmation.',
                            ),
                          ],
                        ),
                ),
              ],
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _SortPill extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _SortPill({required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF006BD6) : Colors.white.withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: active ? Colors.transparent : Colors.white.withValues(alpha: 0.9)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : AppTheme.textDark,
          ),
        ),
      ),
    );
  }
}
