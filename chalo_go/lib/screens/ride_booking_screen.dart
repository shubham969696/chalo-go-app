import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../services/notification_service.dart';
import '../services/places_service.dart';
import '../theme/app_theme.dart';
import '../widgets/place_search_field.dart';
import '../widgets/ride_booking_widgets.dart';
import 'bookings_screen.dart';
import 'chat_screen.dart';
import 'live_map_screen.dart';
import 'notifications_screen.dart';
import 'offer_ride_screen.dart';
import 'profile_manage_screen.dart';

/// Premium Ola/Uber-inspired ChaloGo Ride Booking Screen.
/// ONLY opened from the `Book Ride / राइड खोजें` action — preserves existing Home & Offer Ride screens!
class RideBookingScreen extends StatefulWidget {
  final ApiService api;
  final SelectedPlace? initialPickup;
  final SelectedPlace? initialDrop;
  final int initialTab;

  const RideBookingScreen({
    super.key,
    required this.api,
    this.initialPickup,
    this.initialDrop,
    this.initialTab = 0,
  });

  @override
  State<RideBookingScreen> createState() => _RideBookingScreenState();
}

class _RideBookingScreenState extends State<RideBookingScreen> {
  final MapController _mapCtrl = MapController();
  final DraggableScrollableController _sheetCtrl = DraggableScrollableController();

  // Pickup & Destination state
  SelectedPlace? _pickup;
  SelectedPlace? _drop;
  bool _detectingGps = false;
  bool _pickOnMapMode = false;
  bool _pickOnMapForPickup = false;

  // Live Map route state
  List<LatLng> _routePoints = [];
  double? _roadDistanceKm;
  int? _roadDurationMin;
  bool _loadingRoute = false;

  // Service tab: 0 = Car Ride, 1 = Bike Ride, 2 = Parcel
  int _serviceTab = 0;
  String _selectedCategoryId = 'mini';

  // Live dynamic backend fare quotes keyed by category id (NO hardcoded ₹420/₹520!)
  final Map<String, FareBreakdown> _rideQuotes = {};
  bool _loadingQuotes = false;
  String? _quoteError;

  // Parcel tab state
  String _parcelType = 'document';
  String _parcelSize = 'small';
  double _parcelWeightKg = 1.5;
  bool _parcelFragile = false;
  bool _prohibitedConfirmed = false;
  final _recvNameCtrl = TextEditingController();
  final _recvPhoneCtrl = TextEditingController();
  final _parcelDescCtrl = TextEditingController();
  FareBreakdown? _parcelQuote;
  bool _loadingParcelQuote = false;

  // Payment & Coupon state
  double _walletBalance = 0;
  String _paymentMethod = 'cash'; // cash | upi | qr | wallet | razorpay
  String? _appliedCoupon;

  // Booking lock & state
  bool _bookingInProgress = false;

  @override
  void initState() {
    super.initState();
    _pickup = widget.initialPickup;
    _drop = widget.initialDrop;
    _serviceTab = widget.initialTab.clamp(0, 2);
    if (_serviceTab == 1) {
      _selectedCategoryId = 'bike';
    }
    _walletBalance = widget.api.user?.walletBalance ?? 0;
    _loadWalletBalance();
    if (_pickup == null) {
      _detectCurrentLocation();
    } else if (_drop != null) {
      _refreshRouteAndFares();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _moveCamera(_pickup!.latLng, 13.5));
    }
  }

  @override
  void dispose() {
    _recvNameCtrl.dispose();
    _recvPhoneCtrl.dispose();
    _parcelDescCtrl.dispose();
    _sheetCtrl.dispose();
    super.dispose();
  }

  VehicleCategoryOption get _activeOption {
    final pool = _serviceTab == 1 ? kBikeRideCategories : kCarRideCategories;
    return pool.firstWhere((o) => o.id == _selectedCategoryId, orElse: () => pool.first);
  }

  Future<void> _loadWalletBalance() async {
    try {
      final w = await widget.api.fetchWallet();
      if (mounted) {
        setState(() => _walletBalance = (w['balance'] as num?)?.toDouble() ?? _walletBalance);
      }
    } catch (_) {}
  }

  void _moveCamera(LatLng target, double zoom) {
    try {
      _mapCtrl.move(target, zoom);
    } catch (_) {}
  }

  void _fitRoute() {
    if (_routePoints.length < 2) {
      if (_pickup != null) _moveCamera(_pickup!.latLng, 13.5);
      return;
    }
    try {
      final bounds = LatLngBounds.fromPoints(_routePoints);
      _mapCtrl.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.fromLTRB(54, 185, 54, 340),
        ),
      );
    } catch (_) {}
  }

  Future<void> _detectCurrentLocation({bool moveMap = true}) async {
    setState(() => _detectingGps = true);
    final place = await PlacesService.detectCurrentPlace(widget.api);
    if (!mounted) return;
    setState(() {
      if (place != null) _pickup = place;
      _detectingGps = false;
    });
    if (place != null) {
      if (_drop != null) {
        await _refreshRouteAndFares();
      } else if (moveMap) {
        _moveCamera(place.latLng, 14.0);
      }
    }
  }

  void _swapLocations() {
    if (_pickup == null && _drop == null) return;
    setState(() {
      final tmp = _pickup;
      _pickup = _drop;
      _drop = tmp;
    });
    _refreshRouteAndFares();
  }

  Future<void> _openLocationPicker(bool isPickup) async {
    final picked = await Navigator.push<SelectedPlace>(
      context,
      MaterialPageRoute(
        builder: (_) => _StandalonePlacePicker(
          api: widget.api,
          title: isPickup ? 'पिकअप स्थान चुनें (From)' : 'गंतव्य स्थान चुनें (To)',
          placeholder: isPickup ? 'नाम, पता या GPS से चुनें' : 'शहर, जगह या 6-अंक PIN खोजें',
          biasLat: isPickup ? _drop?.lat : _pickup?.lat,
          biasLng: isPickup ? _drop?.lng : _pickup?.lng,
          onSelectOnMap: () {
            Navigator.pop(context);
            setState(() {
              _pickOnMapMode = true;
              _pickOnMapForPickup = isPickup;
            });
            _sheetCtrl.animateTo(0.24, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
          },
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isPickup) {
        _pickup = picked;
      } else {
        _drop = picked;
      }
    });
    _refreshRouteAndFares();
  }

  Future<void> _onMapTap(TapPosition _, LatLng latLng) async {
    if (!_pickOnMapMode) return;
    setState(() {
      _pickOnMapMode = false;
      _loadingRoute = true;
    });
    final place = await PlacesService.reverseGeocode(widget.api, latLng.latitude, latLng.longitude);
    if (!mounted) return;
    setState(() {
      if (_pickOnMapForPickup) {
        _pickup = place;
      } else {
        _drop = place;
      }
      _loadingRoute = false;
    });
    _sheetCtrl.animateTo(0.50, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
    _refreshRouteAndFares();
  }

  Future<void> _refreshRouteAndFares() async {
    if (_pickup == null || _drop == null) return;
    setState(() {
      _loadingRoute = true;
      _quoteError = null;
    });

    // 1. Fetch real road distance & polyline (OSRM / backend)
    final info = await PlacesService.fetchRoadDistance(widget.api, _pickup!, _drop!);
    List<LatLng> poly = info.polyline;
    if (poly.length < 2) {
      poly = await LocationService.fetchRoadRoute(_pickup!.latLng, _drop!.latLng);
    }
    if (!mounted) return;
    setState(() {
      _roadDistanceKm = info.distanceKm;
      _roadDurationMin = info.durationMin;
      _routePoints = poly;
      _loadingRoute = false;
    });
    _fitRoute();

    // 2. Fetch live dynamic fares for ALL vehicle categories & Parcel from backend!
    await Future.wait([
      _fetchAllRideQuotes(info.distanceKm),
      _fetchParcelQuote(info.distanceKm),
    ]);
  }

  Future<void> _fetchAllRideQuotes(double distKm) async {
    setState(() {
      _loadingQuotes = true;
      _quoteError = null;
    });
    final all = [...kCarRideCategories, ...kBikeRideCategories];
    try {
      final results = await Future.wait(
        all.map((opt) async {
          final q = await widget.api.fetchFareQuote(
            serviceType: 'ride',
            distanceKm: distKm,
            vehicleType: opt.apiVehicleType,
            seats: 1,
          );
          return MapEntry(opt.id, q);
        }),
      );
      if (!mounted) return;
      setState(() {
        _rideQuotes
          ..clear()
          ..addEntries(results);
        _loadingQuotes = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingQuotes = false;
        _quoteError = 'किराया लोड नहीं हो सका। इंटरनेट जाँचें और दोबारा प्रयास करें।';
      });
    }
  }

  Future<void> _fetchParcelQuote(double? distKm) async {
    final d = distKm ?? _roadDistanceKm;
    if (d == null) return;
    setState(() => _loadingParcelQuote = true);
    try {
      final q = await widget.api.fetchFareQuote(
        serviceType: 'parcel',
        distanceKm: d,
        size: _parcelSize,
        weightKg: _parcelWeightKg,
        isFragile: _parcelFragile,
      );
      if (!mounted) return;
      setState(() {
        _parcelQuote = q;
        _loadingParcelQuote = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingParcelQuote = false);
    }
  }

  int? _etaForOption(VehicleCategoryOption opt) {
    if (_roadDistanceKm == null) return null;
    return max(3, (_roadDistanceKm! / opt.avgSpeedKmh * 60).round());
  }

  LatLng? get _routeMidpoint {
    if (_routePoints.length < 2) return null;
    return _routePoints[_routePoints.length ~/ 2];
  }

  String get _paymentLabel {
    switch (_paymentMethod) {
      case 'upi':
        return 'UPI';
      case 'qr':
        return 'QR';
      case 'wallet':
        return 'Wallet';
      case 'razorpay':
        return 'Online';
      default:
        return 'Cash';
    }
  }

  Future<void> _showCouponDialog() async {
    final ctrl = TextEditingController(text: _appliedCoupon ?? '');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFFF3F8FF),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Row(
          children: [
            Icon(Icons.local_offer_rounded, color: Color(0xFFFF7A00)),
            SizedBox(width: 8),
            Text('Apply Coupon', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: ctrl,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                hintText: 'कूपन कोड लिखें',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'नोट: अभी कोई सक्रिय प्रोमो कोड सर्वर पर सेट नहीं है। अंतिम किराया सर्वर से लागू होगा।',
              style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
            ),
          ],
        ),
        actions: [
          if (_appliedCoupon != null)
            TextButton(
              onPressed: () {
                setState(() => _appliedCoupon = null);
                Navigator.pop(ctx);
              },
              child: const Text('हटाएँ', style: TextStyle(color: AppTheme.danger)),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('रद्द')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF006BD6), foregroundColor: Colors.white),
            onPressed: () {
              final code = ctrl.text.trim().toUpperCase();
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(code.isEmpty
                      ? 'कृपया कूपन कोड दर्ज करें।'
                      : 'कूपन "$code" अभी उपलब्ध नहीं है।'),
                ),
              );
            },
            child: const Text('लागू करें'),
          ),
        ],
      ),
    );
  }

  Future<void> _showPaymentAndBreakdownSheet() async {
    final activeQuote = _serviceTab == 2 ? _parcelQuote : _rideQuotes[_activeOption.id];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(width: 44, height: 4, decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(4))),
              ),
              const SizedBox(height: 14),
              const Text('भुगतान विधि और किराया विवरण', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF0C1E33))),
              const SizedBox(height: 12),
              if (activeQuote != null) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F8FF),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFD6E6FA)),
                  ),
                  child: Column(
                    children: [
                      _FareRow('दूरी (${activeQuote.distanceKm.toStringAsFixed(1)} km)', '₹${activeQuote.distanceCharge.toStringAsFixed(0)}'),
                      _FareRow('आधार शुल्क (Base Fare)', '₹${activeQuote.baseFare.toStringAsFixed(0)}'),
                      if (activeQuote.sizeCharge > 0) _FareRow('पार्सल साइज़ शुल्क', '₹${activeQuote.sizeCharge.toStringAsFixed(0)}'),
                      if (activeQuote.weightCharge > 0) _FareRow('वज़न शुल्क', '₹${activeQuote.weightCharge.toStringAsFixed(0)}'),
                      if (activeQuote.fragileCharge > 0) _FareRow('नाज़ुक हैंडलिंग', '₹${activeQuote.fragileCharge.toStringAsFixed(0)}'),
                      _FareRow('प्लेटफ़ॉर्म शुल्क (10% शामिल)', '₹${activeQuote.commissionAmount.toStringAsFixed(0)}'),
                      if (activeQuote.taxAmount > 0) _FareRow('GST / Tax', '₹${activeQuote.taxAmount.toStringAsFixed(0)}'),
                      const Divider(height: 18),
                      _FareRow('कुल भुगतान (Estimated Total)', '₹${activeQuote.totalAmount.toStringAsFixed(0)}', bold: true),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
              const Text('भुगतान का तरीका चुनें', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF0C1E33))),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in [
                    ('cash', 'Cash (नकद)', Icons.payments_rounded),
                    ('upi', 'UPI', Icons.qr_code_rounded),
                    ('qr', 'QR Code', Icons.qr_code_scanner_rounded),
                    ('wallet', 'Wallet (₹${_walletBalance.toStringAsFixed(0)})', Icons.account_balance_wallet_rounded),
                    ('razorpay', 'Online Card/UPI', Icons.credit_card_rounded),
                  ])
                    ChoiceChip(
                      avatar: Icon(m.$3, size: 17, color: _paymentMethod == m.$1 ? Colors.white : const Color(0xFF006BD6)),
                      label: Text(m.$2),
                      selected: _paymentMethod == m.$1,
                      selectedColor: const Color(0xFF006BD6),
                      labelStyle: TextStyle(
                        color: _paymentMethod == m.$1 ? Colors.white : const Color(0xFF0C1E33),
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                      onSelected: (_) {
                        setState(() => _paymentMethod = m.$1);
                        setS(() {});
                      },
                    ),
                ],
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF006BD6),
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('ठीक है', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _onBookPressed() async {
    if (_bookingInProgress) return; // Prevent duplicate bookings
    if (_pickup == null) {
      _toast('कृपया पिकअप लोकेशन (From) चुनें।');
      _openLocationPicker(true);
      return;
    }
    if (_drop == null) {
      _toast('कृपया गंतव्य लोकेशन (To) चुनें।');
      _openLocationPicker(false);
      return;
    }

    if (_serviceTab == 2) {
      await _submitParcelBooking();
    } else {
      await _submitRideBooking();
    }
  }

  Future<void> _submitParcelBooking() async {
    if (_recvNameCtrl.text.trim().isEmpty || _recvPhoneCtrl.text.trim().length < 10) {
      _toast('कृपया प्राप्तकर्ता का सही नाम और 10-अंकों का मोबाइल नंबर डालें।');
      return;
    }
    if (!_prohibitedConfirmed) {
      _toast('कृपया पुष्टि करें कि पार्सल में कोई प्रतिबंधित सामान नहीं है।');
      return;
    }
    setState(() => _bookingInProgress = true);
    try {
      // Refresh latest quote from backend first
      final dist = _roadDistanceKm ?? ApiService.estimateDistanceKm(_pickup!, _drop!);
      final latestQuote = await widget.api.fetchFareQuote(
        serviceType: 'parcel',
        distanceKm: dist,
        size: _parcelSize,
        weightKg: _parcelWeightKg,
        isFragile: _parcelFragile,
      );
      final p = await widget.api.createParcel(
        pickup: _pickup!,
        drop: _drop!,
        receiverName: _recvNameCtrl.text.trim(),
        receiverPhone: _recvPhoneCtrl.text.trim(),
        parcelType: _parcelType,
        size: _parcelSize,
        weightKg: _parcelWeightKg,
        isFragile: _parcelFragile,
        description: _parcelDescCtrl.text.trim(),
        prohibitedConfirmed: true,
      );
      if (!mounted) return;
      _showConfirmationSheet(
        isParcel: true,
        title: 'पार्सल बुकिंग कन्फर्म! 📦',
        subtitle: '${_pickup!.name} → ${_drop!.name}',
        amount: p.totalAmount > 0 ? p.totalAmount : latestQuote.totalAmount,
        primaryOtpLabel: 'पिकअप OTP',
        primaryOtp: p.pickupOtp,
        secondaryOtpLabel: 'डिलीवरी OTP',
        secondaryOtp: p.deliveryOtp,
        bookingId: p.id,
        otherName: _recvNameCtrl.text.trim(),
      );
    } catch (e) {
      _toast(e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _bookingInProgress = false);
    }
  }

  Future<void> _submitRideBooking() async {
    setState(() => _bookingInProgress = true);
    try {
      final opt = _activeOption;
      final dist = _roadDistanceKm ?? ApiService.estimateDistanceKm(_pickup!, _drop!);
      // 1. Fetch latest authoritative fare from backend
      await widget.api.fetchFareQuote(
        serviceType: 'ride',
        distanceKm: dist,
        vehicleType: opt.apiVehicleType,
        seats: 1,
      );
      // 2. Check real available rides matching this route
      final matches = await widget.api.searchRides(
        pickup: _pickup!,
        drop: _drop!,
        seats: 1,
        maxDetourKm: 15,
      );
      if (!mounted) return;

      if (matches.isEmpty) {
        // Check if there are any open rides on other routes to show honestly
        List<RideModel> openRides = [];
        try {
          openRides = await widget.api.fetchOpenRides();
        } catch (_) {}
        if (!mounted) return;
        setState(() => _bookingInProgress = false);
        _showNoMatchSheet(openRides);
        return;
      }

      // Prefer matching vehicle type if available, else best match score
      final chosen = matches.firstWhere(
        (m) => m.ride.vehicleType == opt.apiVehicleType || (opt.id == 'mini' && m.ride.vehicleType == 'car'),
        orElse: () => matches.first,
      );

      final booking = await widget.api.bookRide(
        match: chosen,
        pickup: _pickup!,
        drop: _drop!,
        seats: 1,
      );
      if (!mounted) return;

      // If rider selected Cash upfront, record it cleanly
      if (_paymentMethod == 'cash') {
        try {
          await widget.api.selectCashPayment('ride', booking.id);
        } catch (_) {}
      }

      if (!mounted) return;
      _showConfirmationSheet(
        isParcel: false,
        title: 'राइड बुक हो गई! 🎉',
        subtitle: '${booking.driverName} · ${_pickup!.name} → ${_drop!.name}',
        amount: booking.totalAmount,
        primaryOtpLabel: 'स्टार्ट OTP (ड्राइवर को बताएँ)',
        primaryOtp: booking.startOtp,
        bookingId: booking.id,
        otherName: booking.driverName,
        otherPhone: booking.driverPhone,
      );
    } catch (e) {
      _toast(e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _bookingInProgress = false);
    }
  }

  void _showNoMatchSheet(List<RideModel> openRides) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.65),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: Container(width: 44, height: 4, decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(4)))),
            const SizedBox(height: 14),
            const Text('इस रूट पर अभी कोई राइड उपलब्ध नहीं है', style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w900, color: Color(0xFF0C1E33))),
            const SizedBox(height: 4),
            Text(
              '${_pickup?.name ?? ""} → ${_drop?.name ?? ""} पर अभी कोई ड्राइवर लाइव नहीं है।',
              style: const TextStyle(fontSize: 12.5, color: AppTheme.textMuted),
            ),
            const SizedBox(height: 12),
            if (openRides.isNotEmpty) ...[
              const Text('अन्य उपलब्ध राइड्स:', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: min(openRides.length, 5),
                  itemBuilder: (_, i) {
                    final r = openRides[i];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                      leading: const CircleAvatar(
                        backgroundColor: Color(0xFFE6F0FF),
                        child: Icon(Icons.directions_car_filled_rounded, color: Color(0xFF006BD6)),
                      ),
                      title: Text('${r.originName} → ${r.destName}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                      subtitle: Text('${r.driverName} · ${r.availableSeats} सीट · ₹${r.suggestedFare.round()}', style: const TextStyle(fontSize: 11.5)),
                      trailing: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF006BD6), foregroundColor: Colors.white),
                        onPressed: () async {
                          Navigator.pop(ctx);
                          try {
                            final b = await widget.api.bookRideById(
                              rideId: r.id,
                              pickupName: r.originName,
                              pickupLat: r.originLat,
                              pickupLng: r.originLng,
                              dropName: r.destName,
                              dropLat: r.destLat,
                              dropLng: r.destLng,
                              seats: 1,
                            );
                            if (!mounted) return;
                            _showConfirmationSheet(
                              isParcel: false,
                              title: 'राइड बुक हो गई! 🎉',
                              subtitle: '${b.driverName} · ${r.originName} → ${r.destName}',
                              amount: b.totalAmount,
                              primaryOtpLabel: 'स्टार्ट OTP',
                              primaryOtp: b.startOtp,
                              bookingId: b.id,
                              otherName: b.driverName,
                              otherPhone: b.driverPhone,
                            );
                          } catch (e) {
                            _toast(e.toString().replaceFirst('Exception: ', ''), isError: true);
                          }
                        },
                        child: const Text('बुक'),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
            ],
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF7A00),
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.push(context, MaterialPageRoute(builder: (_) => OfferRideScreen(api: widget.api)));
              },
              icon: const Icon(Icons.add_circle_outline_rounded),
              label: const Text('खुद की राइड पोस्ट करें (Offer Ride)', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    );
  }

  void _showConfirmationSheet({
    required bool isParcel,
    required String title,
    required String subtitle,
    required double amount,
    required String primaryOtpLabel,
    String? primaryOtp,
    String? secondaryOtpLabel,
    String? secondaryOtp,
    required String bookingId,
    required String otherName,
    String? otherPhone,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isDismissible: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFEAF5FF), Color(0xFFFFFFFF), Color(0xFFEAF7F1)],
          ),
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 64,
                height: 64,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(colors: [Color(0xFF1F9D55), Color(0xFF39C673)]),
                ),
                child: const Icon(Icons.check_rounded, color: Colors.white, size: 38),
              ),
            ),
            const SizedBox(height: 12),
            Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF0C1E33))),
            const SizedBox(height: 4),
            Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: AppTheme.textMuted)),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFDCE8F8)),
              ),
              child: Column(
                children: [
                  Text('कुल किराया · $_paymentLabel', style: const TextStyle(fontSize: 12, color: AppTheme.textMuted, fontWeight: FontWeight.w700)),
                  Text('₹${amount.round()}', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: Color(0xFF005BEA))),
                  if (primaryOtp != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF3FF),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '$primaryOtpLabel: $primaryOtp',
                        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, color: Color(0xFF042B5E)),
                      ),
                    ),
                  ],
                  if (secondaryOtp != null && secondaryOtpLabel != null) ...[
                    const SizedBox(height: 6),
                    Text('$secondaryOtpLabel: $secondaryOtp', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.textMuted)),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (!isParcel) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ChatScreen(
                              api: widget.api,
                              bookingType: 'ride',
                              bookingId: bookingId,
                              otherName: otherName,
                              otherPhone: otherPhone,
                              routeSummary: '${_pickup?.name ?? ""} → ${_drop?.name ?? ""}',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.chat_rounded, color: Color(0xFF006BD6)),
                      label: const Text('चैट / कॉल'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => LiveMapScreen(
                              api: widget.api,
                              bookingType: 'ride',
                              bookingId: bookingId,
                              pickupName: _pickup?.name ?? 'Pickup',
                              pickup: _pickup!.latLng,
                              dropName: _drop?.name ?? 'Drop',
                              drop: _drop!.latLng,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.map_rounded, color: AppTheme.emerald),
                      label: const Text('लाइव ट्रैक'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF006BD6),
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 50),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.push(context, MaterialPageRoute(builder: (_) => BookingsScreen(api: widget.api)));
              },
              child: const Text('मेरी बुकिंग देखें', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      ),
    );
  }

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppTheme.danger : const Color(0xFF006BD6),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenH = MediaQuery.of(context).size.height;
    final currentCenter = _pickup?.latLng ?? const LatLng(26.8467, 80.9462);
    final mid = _routeMidpoint;

    return Scaffold(
      body: Stack(
        children: [
          // 1. FULL-SCREEN INTERACTIVE LIVE MAP
          FlutterMap(
            mapController: _mapCtrl,
            options: MapOptions(
              initialCenter: currentCenter,
              initialZoom: 12.0,
              minZoom: 4,
              maxZoom: 19,
              onTap: _onMapTap,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
                userAgentPackageName: 'com.chalogo.app',
                fallbackUrl: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                maxNativeZoom: 18,
              ),
              if (_routePoints.length >= 2)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _routePoints,
                      color: const Color(0xFF003B99).withValues(alpha: 0.28),
                      strokeWidth: 9.0,
                    ),
                    Polyline(
                      points: _routePoints,
                      color: const Color(0xFF006BD6),
                      strokeWidth: 5.2,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  if (_pickup != null)
                    Marker(
                      point: _pickup!.latLng,
                      width: 120,
                      height: 62,
                      alignment: Alignment.topCenter,
                      child: RoutePinMarker(label: _pickup!.name, isPickup: true),
                    ),
                  if (_drop != null)
                    Marker(
                      point: _drop!.latLng,
                      width: 120,
                      height: 62,
                      alignment: Alignment.topCenter,
                      child: RoutePinMarker(label: _drop!.name, isPickup: false),
                    ),
                  if (mid != null && _pickup != null && _drop != null)
                    Marker(
                      point: mid,
                      width: 44,
                      height: 44,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFF006BD6), width: 2),
                          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 3))],
                        ),
                        child: const Icon(Icons.directions_car_filled_rounded, color: Color(0xFF006BD6), size: 24),
                      ),
                    ),
                ],
              ),
            ],
          ),

          // Manual map-pick helper banner
          if (_pickOnMapMode)
            Positioned(
              top: 205,
              left: 24,
              right: 24,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: const Color(0xFF042B5E),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.touch_app_rounded, color: Color(0xFFFFD54F), size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _pickOnMapForPickup ? 'मैप पर पिकअप पॉइंट टैप करें' : 'मैप पर गंतव्य पॉइंट टैप करें',
                        style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      constraints: const BoxConstraints(),
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
                      onPressed: () => setState(() => _pickOnMapMode = false),
                    ),
                  ],
                ),
              ),
            ),

          // 2. FLOATING GLASS HEADER + PICKUP/DESTINATION CARD
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Top Header Pill (ChaloGo Logo | Bell | Profile)
                  Row(
                    children: [
                      // Back + Brand Logo Pill
                      Container(
                        padding: const EdgeInsets.fromLTRB(6, 5, 14, 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(28),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.10), blurRadius: 14, offset: const Offset(0, 4))],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            InkWell(
                              onTap: () => Navigator.pop(context),
                              borderRadius: BorderRadius.circular(20),
                              child: const Padding(
                                padding: EdgeInsets.all(6),
                                child: Icon(Icons.arrow_back_ios_new_rounded, size: 17, color: Color(0xFF005BEA)),
                              ),
                            ),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.asset('assets/images/chalogo_logo.png', width: 30, height: 30, fit: BoxFit.contain),
                            ),
                            const SizedBox(width: 7),
                            RichText(
                              text: const TextSpan(
                                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: -0.4),
                                children: [
                                  TextSpan(text: 'Chalo', style: TextStyle(color: Color(0xFF005BEA))),
                                  TextSpan(text: 'Go', style: TextStyle(color: Color(0xFFFF7A00))),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      // Notification Bell
                      ValueListenableBuilder<int>(
                        valueListenable: NotificationService.unreadCount,
                        builder: (_, count, __) => Stack(
                          clipBehavior: Clip.none,
                          children: [
                            _RoundHeaderBtn(
                              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NotificationsScreen(api: widget.api))),
                              child: const Icon(Icons.notifications_none_rounded, color: Color(0xFF005BEA), size: 24),
                            ),
                            if (count > 0)
                              Positioned(
                                right: 2,
                                top: 2,
                                child: Container(
                                  width: 11,
                                  height: 11,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE53935),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 1.5),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Profile Icon
                      _RoundHeaderBtn(
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileManageScreen(api: widget.api))),
                        child: const ChaloGo3DIcon(
                          assetPath: 'assets/images/icons/icon_profile.png',
                          fallback: Icons.person_rounded,
                          size: 26,
                          fallbackColor: Color(0xFF005BEA),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Floating Glass From / To Card + Circular Swap Button
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.white, width: 1.4),
                            boxShadow: [BoxShadow(color: const Color(0xFF003B99).withValues(alpha: 0.12), blurRadius: 18, offset: const Offset(0, 6))],
                          ),
                          child: Column(
                            children: [
                              InkWell(
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                                onTap: () => _openLocationPicker(true),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(14, 10, 12, 9),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 14,
                                        height: 14,
                                        decoration: const BoxDecoration(color: Color(0xFF1DB954), shape: BoxShape.circle),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Text('From', style: TextStyle(fontSize: 10.5, color: AppTheme.textMuted, fontWeight: FontWeight.w700)),
                                            Text(
                                              _detectingGps
                                                  ? 'GPS लोकेशन ढूँढी जा रही है...'
                                                  : (_pickup?.name ?? 'पिकअप लोकेशन चुनें'),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Color(0xFF0C1E33)),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const Icon(Icons.chevron_right_rounded, color: Color(0xFF006BD6), size: 20),
                                    ],
                                  ),
                                ),
                              ),
                              const Divider(height: 1, indent: 40, endIndent: 14, color: Color(0xFFE7EEF7)),
                              InkWell(
                                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20)),
                                onTap: () => _openLocationPicker(false),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(14, 9, 12, 10),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.location_on_rounded, color: Color(0xFFE53935), size: 18),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Text('To', style: TextStyle(fontSize: 10.5, color: AppTheme.textMuted, fontWeight: FontWeight.w700)),
                                            Text(
                                              _drop?.name ?? 'कहाँ जाना है? (नाम या PIN खोजें)',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 14.5,
                                                fontWeight: FontWeight.w800,
                                                color: _drop != null ? const Color(0xFF0C1E33) : AppTheme.textMuted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const Icon(Icons.chevron_right_rounded, color: Color(0xFF006BD6), size: 20),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Swap Button
                      GestureDetector(
                        onTap: _swapLocations,
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.95),
                            shape: BoxShape.circle,
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 12, offset: const Offset(0, 4))],
                          ),
                          child: const Center(
                            child: ChaloGo3DIcon(
                              assetPath: 'assets/images/icons/icon_swap.png',
                              fallback: Icons.swap_vert_rounded,
                              size: 26,
                              fallbackColor: Color(0xFF005BEA),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // 3. FLOATING MAP CONTROLS (above collapsed bottom sheet)
          Positioned(
            left: 14,
            bottom: screenH * 0.50 + 10,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_roadDistanceKm != null && _roadDurationMin != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF042B5E),
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8)],
                    ),
                    child: Text(
                      _loadingRoute
                          ? 'रूट निकाला जा रहा है...'
                          : '${_roadDistanceKm!.toStringAsFixed(1)} km · ~$_roadDurationMin min',
                      style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                Material(
                  color: Colors.white.withValues(alpha: 0.95),
                  borderRadius: BorderRadius.circular(24),
                  elevation: 4,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: _detectCurrentLocation,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.my_location_rounded, color: Color(0xFF005BEA), size: 18),
                          SizedBox(width: 6),
                          Text('Current Location', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF0C1E33))),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            right: 14,
            bottom: screenH * 0.50 + 10,
            child: Column(
              children: [
                _ZoomBtn(
                  icon: Icons.add_rounded,
                  onTap: () => _moveCamera(_mapCtrl.camera.center, min(19, _mapCtrl.camera.zoom + 1)),
                ),
                const SizedBox(height: 6),
                _ZoomBtn(
                  icon: Icons.remove_rounded,
                  onTap: () => _moveCamera(_mapCtrl.camera.center, max(4, _mapCtrl.camera.zoom - 1)),
                ),
                const SizedBox(height: 6),
                _ZoomBtn(
                  icon: Icons.gps_fixed_rounded,
                  onTap: _drop != null ? _fitRoute : _detectCurrentLocation,
                ),
              ],
            ),
          ),

          // 4. INTERACTIVE DRAGGABLE BOTTOM SHEET (Ola / Uber Style)
          DraggableScrollableSheet(
            controller: _sheetCtrl,
            initialChildSize: 0.50,
            minChildSize: 0.25,
            maxChildSize: 0.86,
            builder: (context, scrollCtrl) {
              final activeQuote = _serviceTab == 2 ? _parcelQuote : _rideQuotes[_activeOption.id];
              return Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF6F9FE),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
                  boxShadow: [BoxShadow(color: const Color(0xFF042B5E).withValues(alpha: 0.16), blurRadius: 24, offset: const Offset(0, -6))],
                ),
                child: Column(
                  children: [
                    // Grab handle
                    Padding(
                      padding: const EdgeInsets.only(top: 10, bottom: 8),
                      child: Center(
                        child: Container(
                          width: 44,
                          height: 4.5,
                          decoration: BoxDecoration(
                            color: const Color(0xFFC5D2E3),
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),

                    // Scrollable Body inside Bottom Sheet
                    Expanded(
                      child: ListView(
                        controller: scrollCtrl,
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                        children: [
                          BookingServiceTabs(
                            activeIndex: _serviceTab,
                            onChanged: (i) {
                              setState(() {
                                _serviceTab = i;
                                if (i == 0 && !kCarRideCategories.any((c) => c.id == _selectedCategoryId)) {
                                  _selectedCategoryId = kCarRideCategories.first.id;
                                } else if (i == 1 && !kBikeRideCategories.any((c) => c.id == _selectedCategoryId)) {
                                  _selectedCategoryId = kBikeRideCategories.first.id;
                                }
                              });
                            },
                          ),
                          const SizedBox(height: 14),

                          if (_quoteError != null)
                            Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFECEA),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.error_outline_rounded, color: AppTheme.danger, size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(_quoteError!, style: const TextStyle(fontSize: 12, color: AppTheme.danger))),
                                  TextButton(
                                    onPressed: _roadDistanceKm != null ? () => _fetchAllRideQuotes(_roadDistanceKm!) : null,
                                    child: const Text('Retry'),
                                  ),
                                ],
                              ),
                            ),

                          if (_serviceTab == 0)
                            ...kCarRideCategories.map((opt) => VehicleOptionCard(
                                  option: opt,
                                  selected: _selectedCategoryId == opt.id,
                                  fareAmount: _rideQuotes[opt.id]?.totalAmount,
                                  loadingFare: _loadingQuotes,
                                  etaMin: _etaForOption(opt),
                                  onTap: () => setState(() => _selectedCategoryId = opt.id),
                                ))
                          else if (_serviceTab == 1)
                            ...kBikeRideCategories.map((opt) => VehicleOptionCard(
                                  option: opt,
                                  selected: _selectedCategoryId == opt.id,
                                  fareAmount: _rideQuotes[opt.id]?.totalAmount,
                                  loadingFare: _loadingQuotes,
                                  etaMin: _etaForOption(opt),
                                  onTap: () => setState(() => _selectedCategoryId = opt.id),
                                ))
                          else
                            _buildParcelSection(),
                        ],
                      ),
                    ),

                    // Fixed Payment/Coupon Strip + Full-Width Book Ride Button
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: const Border(top: BorderSide(color: Color(0xFFE7EFFA))),
                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, -3))],
                      ),
                      child: SafeArea(
                        top: false,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Wallet Balance | Apply Coupon
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF3F8FF),
                                borderRadius: BorderRadius.circular(15),
                                border: Border.all(color: const Color(0xFFE0ECFB)),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: InkWell(
                                      onTap: _showPaymentAndBreakdownSheet,
                                      child: Row(
                                        children: [
                                          const ChaloGo3DIcon(
                                            assetPath: 'assets/images/icons/icon_wallet.png',
                                            fallback: Icons.account_balance_wallet_rounded,
                                            size: 28,
                                            fallbackColor: Color(0xFF005BEA),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '₹${_walletBalance.toStringAsFixed(0)} · $_paymentLabel',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: Color(0xFF0C1E33)),
                                                ),
                                                const Text(
                                                  'Wallet & Fare Details',
                                                  style: TextStyle(fontSize: 10.5, color: AppTheme.textMuted, fontWeight: FontWeight.w600),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Container(width: 1, height: 28, color: const Color(0xFFD5E2F2), margin: const EdgeInsets.symmetric(horizontal: 8)),
                                  Expanded(
                                    child: InkWell(
                                      onTap: _showCouponDialog,
                                      child: const Row(
                                        children: [
                                          ChaloGo3DIcon(
                                            assetPath: 'assets/images/icons/icon_coupon.png',
                                            fallback: Icons.local_offer_rounded,
                                            size: 26,
                                            fallbackColor: Color(0xFFFF7A00),
                                          ),
                                          SizedBox(width: 7),
                                          Expanded(
                                            child: Text(
                                              'Apply Coupon',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF0C1E33)),
                                            ),
                                          ),
                                          Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFF006BD6)),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),

                            // Premium Full-Width Book Ride Button
                            Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(28),
                                onTap: _bookingInProgress ? null : _onBookPressed,
                                child: Ink(
                                  height: 54,
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [Color(0xFF005BEA), Color(0xFF007BFF)],
                                    ),
                                    borderRadius: BorderRadius.circular(28),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF005BEA).withValues(alpha: 0.34),
                                        blurRadius: 16,
                                        offset: const Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 20),
                                    child: _bookingInProgress
                                        ? const Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5)))
                                        : Row(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              Icon(
                                                _serviceTab == 2
                                                    ? Icons.inventory_2_rounded
                                                    : _serviceTab == 1
                                                        ? Icons.two_wheeler_rounded
                                                        : Icons.directions_car_filled_rounded,
                                                color: Colors.white,
                                                size: 22,
                                              ),
                                              const SizedBox(width: 10),
                                              Text(
                                                _serviceTab == 2
                                                    ? (activeQuote != null ? 'Book Parcel · ₹${activeQuote.totalAmount.round()}' : 'Book Parcel')
                                                    : _serviceTab == 1
                                                        ? (activeQuote != null ? 'Book Bike · ₹${activeQuote.totalAmount.round()}' : 'Book Bike')
                                                        : (activeQuote != null ? 'Book Ride · ₹${activeQuote.totalAmount.round()}' : 'Book Ride'),
                                                style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900, letterSpacing: 0.2),
                                              ),
                                              const Spacer(),
                                              const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 22),
                                            ],
                                          ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildParcelSection() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE3ECFA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const ChaloGo3DIcon(
                assetPath: 'assets/images/icons/icon_parcel.png',
                fallback: Icons.inventory_2_rounded,
                size: 46,
                fallbackColor: Color(0xFFFF7A00),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('ChaloGo Parcel Delivery', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, color: Color(0xFF0C1E33))),
                    Text(
                      _loadingParcelQuote
                          ? 'डिलीवरी शुल्क निकाला जा रहा है...'
                          : (_parcelQuote != null
                              ? 'अनुमानित डिलीवरी शुल्क: ₹${_parcelQuote!.totalAmount.round()}'
                              : 'पिकअप और डिलीवरी लोकेशन चुनें'),
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFFFF7A00)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Size Chips
          Row(
            children: [
              for (final sz in [('small', 'Small'), ('medium', 'Medium'), ('large', 'Large')])
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: sz.$1 != 'large' ? 6 : 0),
                    child: ChoiceChip(
                      label: SizedBox(width: double.infinity, child: Text(sz.$2, textAlign: TextAlign.center)),
                      selected: _parcelSize == sz.$1,
                      selectedColor: const Color(0xFFFF7A00),
                      labelStyle: TextStyle(color: _parcelSize == sz.$1 ? Colors.white : AppTheme.textDark, fontWeight: FontWeight.w700),
                      onSelected: (_) {
                        setState(() => _parcelSize = sz.$1);
                        _fetchParcelQuote(null);
                      },
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('वज़न (Weight)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              Text('${_parcelWeightKg.toStringAsFixed(1)} kg', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: Color(0xFF005BEA))),
            ],
          ),
          Slider(
            value: _parcelWeightKg,
            min: 0.5,
            max: 20,
            divisions: 39,
            activeColor: const Color(0xFFFF7A00),
            onChanged: (v) => setState(() => _parcelWeightKg = v),
            onChangeEnd: (_) => _fetchParcelQuote(null),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            activeThumbColor: const Color(0xFFFF7A00),
            value: _parcelFragile,
            onChanged: (v) {
              setState(() => _parcelFragile = v);
              _fetchParcelQuote(null);
            },
            title: const Text('नाज़ुक सामान (+₹20 हैंडलिंग)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            initialValue: _parcelType,
            decoration: const InputDecoration(labelText: 'सामान प्रकार', isDense: true),
            items: const [
              DropdownMenuItem(value: 'document', child: Text('दस्तावेज़')),
              DropdownMenuItem(value: 'food', child: Text('खाना')),
              DropdownMenuItem(value: 'clothes', child: Text('कपड़े')),
              DropdownMenuItem(value: 'medicine', child: Text('दवाइयाँ')),
              DropdownMenuItem(value: 'electronics', child: Text('इलेक्ट्रॉनिक्स')),
              DropdownMenuItem(value: 'other', child: Text('अन्य')),
            ],
            onChanged: (v) => setState(() => _parcelType = v ?? 'document'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _recvNameCtrl,
            decoration: const InputDecoration(labelText: 'प्राप्तकर्ता का नाम *', isDense: true, prefixIcon: Icon(Icons.person_outline_rounded)),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _recvPhoneCtrl,
            keyboardType: TextInputType.phone,
            maxLength: 10,
            decoration: const InputDecoration(labelText: 'प्राप्तकर्ता का मोबाइल *', prefixText: '+91 ', counterText: '', isDense: true, prefixIcon: Icon(Icons.phone_outlined)),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _parcelDescCtrl,
            decoration: const InputDecoration(labelText: 'सामान का विवरण (वैकल्पिक)', isDense: true),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: _prohibitedConfirmed,
            activeColor: const Color(0xFF006BD6),
            onChanged: (v) => setState(() => _prohibitedConfirmed = v ?? false),
            title: const Text('कोई प्रतिबंधित/खतरनाक सामान नहीं है।', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

class _RoundHeaderBtn extends StatelessWidget {
  final Widget child;
  final VoidCallback onTap;

  const _RoundHeaderBtn({required this.child, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.94),
      shape: const CircleBorder(),
      elevation: 4,
      shadowColor: Colors.black26,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 44, height: 44, child: Center(child: child)),
      ),
    );
  }
}

class _ZoomBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _ZoomBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.95),
      shape: const CircleBorder(),
      elevation: 3,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 38, height: 38, child: Icon(icon, size: 20, color: const Color(0xFF005BEA))),
      ),
    );
  }
}

class _FareRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;

  const _FareRow(this.label, this.value, {this.bold = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: bold ? 14 : 12.5, fontWeight: bold ? FontWeight.w900 : FontWeight.w600, color: bold ? const Color(0xFF0C1E33) : AppTheme.textMuted)),
          Text(value, style: TextStyle(fontSize: bold ? 16 : 13, fontWeight: bold ? FontWeight.w900 : FontWeight.w800, color: bold ? const Color(0xFF005BEA) : const Color(0xFF0C1E33))),
        ],
      ),
    );
  }
}

/// Wrapper reusing our existing PlaceSearchField picker UX plus a "Pick on Map" shortcut.
class _StandalonePlacePicker extends StatefulWidget {
  final ApiService api;
  final String title;
  final String placeholder;
  final double? biasLat;
  final double? biasLng;
  final VoidCallback onSelectOnMap;

  const _StandalonePlacePicker({
    required this.api,
    required this.title,
    required this.placeholder,
    this.biasLat,
    this.biasLng,
    required this.onSelectOnMap,
  });

  @override
  State<_StandalonePlacePicker> createState() => _StandalonePlacePickerState();
}

class _StandalonePlacePickerState extends State<_StandalonePlacePicker> {
  final MapController _mapCtrl = MapController();
  SelectedPlace? _temp;
  LatLng _center = const LatLng(26.8467, 80.9462);
  bool _resolving = false;
  DateTime _lastMoveRev = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    if (widget.biasLat != null && widget.biasLng != null) {
      _center = LatLng(widget.biasLat!, widget.biasLng!);
    }
    _resolveCenter(_center);
  }

  Future<void> _resolveCenter(LatLng target) async {
    setState(() => _resolving = true);
    final p = await PlacesService.reverseGeocode(widget.api, target.latitude, target.longitude);
    if (!mounted) return;
    setState(() {
      _temp = p;
      _resolving = false;
    });
  }

  Future<void> _goToGps() async {
    setState(() => _resolving = true);
    final p = await PlacesService.detectCurrentPlace(widget.api);
    if (!mounted) return;
    if (p != null) {
      setState(() {
        _center = p.latLng;
        _temp = p;
        _resolving = false;
      });
      try {
        _mapCtrl.move(p.latLng, 16);
      } catch (_) {}
    } else {
      setState(() => _resolving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F8FF),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0C1E33),
        elevation: 0,
        title: Text(widget.title, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: PlaceSearchField(
              api: widget.api,
              label: widget.title,
              placeholder: widget.placeholder,
              icon: Icons.search_rounded,
              value: _temp,
              showGpsButton: true,
              biasLat: widget.biasLat ?? _center.latitude,
              biasLng: widget.biasLng ?? _center.longitude,
              onDetectGps: _goToGps,
              onSelected: (p) {
                setState(() {
                  _temp = p;
                  _center = p.latLng;
                });
                Navigator.pop(context, p);
              },
            ),
          ),
          // LIVE MAP FILLING ALL SPACE BELOW SEARCH — zero blank empty screen!
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapCtrl,
                  options: MapOptions(
                    initialCenter: _center,
                    initialZoom: 15,
                    onPositionChanged: (pos, hasGesture) {
                      if (hasGesture) {
                        _center = pos.center;
                        final now = DateTime.now();
                        if (now.difference(_lastMoveRev).inMilliseconds > 650) {
                          _lastMoveRev = now;
                          _resolveCenter(_center);
                        }
                      }
                    },
                    onTap: (_, latLng) {
                      _center = latLng;
                      try {
                        _mapCtrl.move(latLng, 16);
                      } catch (_) {}
                      _resolveCenter(latLng);
                    },
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
                      userAgentPackageName: 'com.chalogo.app',
                      fallbackUrl: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      maxNativeZoom: 18,
                    ),
                  ],
                ),
                // Center fixed pin marker
                const IgnorePointer(
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 34),
                      child: Icon(Icons.location_on_rounded, size: 44, color: Color(0xFFE53935)),
                    ),
                  ),
                ),
                // Floating GPS re-center button
                Positioned(
                  right: 14,
                  bottom: 112,
                  child: FloatingActionButton.small(
                    heroTag: 'picker_gps_btn',
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF0052CC),
                    onPressed: _goToGps,
                    child: const Icon(Icons.my_location_rounded),
                  ),
                ),
                // Bottom confirm bar
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 14,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.14),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.pin_drop_rounded, color: Color(0xFF0052CC), size: 22),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _resolving ? 'लोकेशन पहचानी जा रही है...' : (_temp?.name ?? 'मैप हिलाएँ या टैप करें'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: Color(0xFF0C1E33)),
                              ),
                              Text(
                                _temp?.address ?? '${_center.latitude.toStringAsFixed(4)}, ${_center.longitude.toStringAsFixed(4)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11, color: Color(0xFF5E718A)),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: _temp == null ? null : () => Navigator.pop(context, _temp),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0052CC),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text('चुनें', style: TextStyle(fontWeight: FontWeight.w900)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
