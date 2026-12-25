import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../services/notification_service.dart';
import '../services/places_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';
import '../widgets/place_search_field.dart';
import 'deliver_parcel_screen.dart';
import 'live_map_screen.dart';
import 'notifications_screen.dart';
import 'offer_ride_screen.dart';
import 'ride_booking_screen.dart';
import 'send_parcel_screen.dart';

/// Liquid Glass Home Screen with a single-page top Mode Switch:
///   - `कहीं जाना है` (Passenger)
///   - `राइड देना है` (Rider / Driver)
/// Switching transforms the entire Home interface smoothly in-place!
class HomeScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback onOpenBookings;

  const HomeScreen({super.key, required this.api, required this.onOpenBookings});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // 0 = कहीं जाना है (Passenger), 1 = राइड देना है (Rider)
  int _mode = 0;

  // Quick inline route inputs shared cleanly across both modes
  SelectedPlace? _from;
  SelectedPlace? _to;
  RoadDistanceResult? _roadInfo;
  bool _detectingGps = true;
  bool _calcDistance = false;

  // Quick Offer Ride controls (Rider mode)
  String _vehicle = 'car';
  int _seats = 3;
  bool _acceptsParcel = true;
  bool _posting = false;

  // Rotating animated company ad / tagline carousel inside centered Hero
  Timer? _adTimer;
  int _adIndex = 0;

  static const List<({String badge, String headline, String sub})> _companyAds = [
    (
      badge: 'CHALO GO · आपका भरोसेमंद साथी',
      headline: 'सफ़र हो या पार्सल — सब कुछ एक ही ऐप में!',
      sub: 'कम किराया · सुरक्षित सफ़र · सीधा Cash / UPI / QR भुगतान',
    ),
    (
      badge: 'तेज़ और स्मार्ट रूट मैचिंग',
      headline: 'अपने रास्ते पर राइड पाएँ या खाली सीट से कमाएँ!',
      sub: 'बाइक · ऑटो · कार · SUV — हर सफ़र को बनाएँ आसान',
    ),
    (
      badge: 'सुरक्षा सबसे पहले · 24×7 सहायता',
      headline: 'OTP वेरिफ़िकेशन, लाइव मैप और सीधा कॉल सपोर्ट!',
      sub: 'सत्यापित साथी और रीयल-टाइम लोकेशन ट्रैकिंग के साथ',
    ),
    (
      badge: 'सीधा भुगतान · कोई झंझट नहीं',
      headline: 'किराया सीधे ड्राइवर के बैंक, UPI या QR में!',
      sub: 'यात्रा पर Cash दें या ऑनलाइन तुरंत पेमेंट करें',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _detectGps();
    _adTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (mounted) {
        setState(() => _adIndex = (_adIndex + 1) % _companyAds.length);
      }
    });
  }

  @override
  void dispose() {
    _adTimer?.cancel();
    super.dispose();
  }

  Future<void> _detectGps() async {
    setState(() => _detectingGps = true);
    final place = await PlacesService.detectCurrentPlace(widget.api);
    if (!mounted) return;
    setState(() {
      if (place != null) _from = place;
      _detectingGps = false;
    });
    _refreshDistance();
  }

  Future<void> _refreshDistance() async {
    if (_from == null || _to == null) return;
    setState(() => _calcDistance = true);
    final info = await PlacesService.fetchRoadDistance(widget.api, _from!, _to!);
    if (!mounted) return;
    setState(() {
      _roadInfo = info;
      _calcDistance = false;
    });
  }

  Future<void> _quickPostRide() async {
    if (_from == null || _to == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('कृपया कहाँ से और कहाँ जाना है दोनों स्थान चुनें।')),
      );
      return;
    }
    setState(() => _posting = true);
    try {
      await widget.api.offerRide(
        origin: _from!,
        dest: _to!,
        vehicleType: _vehicle,
        totalSeats: _seats,
        acceptsParcel: _acceptsParcel,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('राइड पोस्ट हो गई! सभी यूज़र्स को नोटिफिकेशन भेज दिया गया। 🚗'),
          backgroundColor: Color(0xFF006BD6),
        ),
      );
      NotificationService.checkNow(widget.api);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.api.language);
    final firstName = (widget.api.user?.name ?? '').split(' ').first;

    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 100),
            children: [
              // Top Bar: Custom ChaloGo Logo + Notification Bell + Status
              Row(
                children: [
                  const ChaloGoWordmark(fontSize: 21),
                  const Spacer(),
                  // Notification Bell with Live Red Unread Badge
                  ValueListenableBuilder<int>(
                    valueListenable: NotificationService.unreadCount,
                    builder: (_, count, __) => Stack(
                      clipBehavior: Clip.none,
                      children: [
                        LiquidGlassCard(
                          radius: 14,
                          padding: const EdgeInsets.all(9),
                          opacity: 0.78,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => NotificationsScreen(api: widget.api)),
                          ),
                          child: const Icon(Icons.notifications_active_outlined, size: 21, color: AppTheme.textDark),
                        ),
                        if (count > 0)
                          Positioned(
                            right: -3,
                            top: -3,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                              decoration: const BoxDecoration(color: AppTheme.danger, shape: BoxShape.circle),
                              child: Text(
                                count > 9 ? '9+' : '$count',
                                style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // TOP SINGLE-PAGE MODE SWITCH (`कहीं जाना है` <-> `राइड देना है`)
              LiquidGlassCard(
                radius: 20,
                opacity: 0.72,
                padding: const EdgeInsets.all(5),
                child: Row(
                  children: [
                    Expanded(
                      child: _ModeTab(
                        active: _mode == 0,
                        icon: Icons.directions_car_filled_rounded,
                        label: s.isHi ? 'कहीं जाना है' : 'Book Ride',
                        activeColors: const [Color(0xFF005BEA), Color(0xFF00B4FF)],
                        onTap: () => setState(() => _mode = 0),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _ModeTab(
                        active: _mode == 1,
                        icon: Icons.volunteer_activism_rounded,
                        label: s.isHi ? 'राइड देना है' : 'Offer Ride',
                        activeColors: const [Color(0xFFFF7A00), Color(0xFFFFB020)],
                        onTap: () => setState(() => _mode = 1),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Greeting + Animated Mode Hero
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                switchInCurve: Curves.easeOutCubic,
                child: _mode == 0
                    ? _buildPassengerView(s, firstName)
                    : _buildRiderView(s, firstName),
              ),

              const SizedBox(height: 16),

              // Shared Live Map Glass Banner
              LiquidGlassCard(
                radius: 22,
                opacity: 0.72,
                padding: const EdgeInsets.all(14),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => (_from != null && _to != null)
                        ? LiveMapScreen(
                            api: widget.api,
                            pickupName: _from!.name,
                            pickup: _from!.latLng,
                            dropName: _to!.name,
                            drop: _to!.latLng,
                          )
                        : LiveMapScreen.explore(widget.api),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFF006BD6), Color(0xFF00B4FF)]),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: const Icon(Icons.map_rounded, color: Colors.white, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.isHi ? 'लाइव मैप और Google Navigation' : 'Live Map & Google Navigation',
                            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            s.isHi ? 'रूट, ETA और असली Google Maps देखें' : 'Track route, ETA & open Google Maps',
                            style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Color(0xFF006BD6)),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Recent Bookings / Chat shortcut
              LiquidGlassCard(
                radius: 20,
                opacity: 0.68,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                onTap: widget.onOpenBookings,
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppTheme.primaryGreen.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(Icons.chat_rounded, size: 20, color: AppTheme.primaryGreen),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.isHi ? 'मेरी बुकिंग · चैट · कॉल' : 'My Bookings · Chat · Call',
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            s.isHi ? 'राइड स्थिति देखें और सीधे बात करें' : 'View status, chat & call directly',
                            style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPassengerView(AppStrings s, String firstName) {
    final ad = _companyAds[_adIndex];
    return Column(
      key: const ValueKey('passenger'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Centered Stylish Hero Greeting + Animated Company Ad Banner
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF042B5E), Color(0xFF006BD6), Color(0xFF00A8E8)],
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.25), width: 1.2),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF006BD6).withValues(alpha: 0.34),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Animated subtle badge pill
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 450),
                child: Container(
                  key: ValueKey('badge-$_adIndex'),
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
                  ),
                  child: Text(
                    ad.badge,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFFFE082),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // Centered Stylish "नमस्ते जी!" Greeting
              Text(
                firstName.isNotEmpty ? '✨ नमस्ते $firstName जी! ✨' : '✨ नमस्ते जी! ✨',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.4,
                  height: 1.15,
                  shadows: [
                    Shadow(color: Color(0x55001A40), blurRadius: 10, offset: Offset(0, 3)),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              // Smoothly Rotating Animated Company Promo Ad Text
              SizedBox(
                height: 50,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 520),
                  transitionBuilder: (child, anim) {
                    final offset = Tween<Offset>(
                      begin: const Offset(0, 0.35),
                      end: Offset.zero,
                    ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic));
                    return FadeTransition(
                      opacity: anim,
                      child: SlideTransition(position: offset, child: child),
                    );
                  },
                  child: Column(
                    key: ValueKey('ad-$_adIndex'),
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        ad.headline,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        ad.sub,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.86),
                          fontSize: 11.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // Smooth animated dot indicators
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_companyAds.length, (i) {
                  final active = i == _adIndex;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: active ? 20 : 6,
                    height: 5,
                    decoration: BoxDecoration(
                      color: active ? const Color(0xFFFFC107) : Colors.white.withValues(alpha: 0.38),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Inline Liquid Glass Search Card
        LiquidGlassCard(
          radius: 24,
          opacity: 0.78,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PlaceSearchField(
                api: widget.api,
                label: s.isHi ? 'कहाँ से (From)' : 'From',
                placeholder: s.isHi ? 'Auto GPS या नाम लिखें' : 'Auto GPS or search',
                icon: Icons.my_location_rounded,
                value: _from,
                loadingGps: _detectingGps,
                showGpsButton: true,
                onDetectGps: _detectGps,
                onSelected: (p) {
                  setState(() => _from = p);
                  _refreshDistance();
                },
              ),
              const SizedBox(height: 10),
              PlaceSearchField(
                api: widget.api,
                label: s.isHi ? 'कहाँ जाना है (To)' : 'To',
                placeholder: s.isHi ? 'शहर, जगह या 6-अंक PIN खोजें' : 'Search place or PIN code',
                icon: Icons.location_on_rounded,
                value: _to,
                biasLat: _from?.lat,
                biasLng: _from?.lng,
                onSelected: (p) {
                  setState(() => _to = p);
                  _refreshDistance();
                },
              ),
              if (_calcDistance || _roadInfo != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF006BD6).withValues(alpha: 0.11),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.route_rounded, size: 17, color: Color(0xFF006BD6)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _calcDistance
                              ? 'असली सड़क दूरी निकाली जा रही है...'
                              : 'दूरी: ${_roadInfo!.distanceKm} km · लगभग ${_roadInfo!.durationMin} मिनट',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF042B5E)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              FigmaPrimaryButton(
                label: s.isHi ? 'राइड खोजें (Book Ride)' : 'Book Ride',
                backgroundColor: const Color(0xFF006BD6),
                foregroundColor: Colors.white,
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => RideBookingScreen(
                      api: widget.api,
                      initialPickup: _from,
                      initialDrop: _to,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Quick Passenger Action Grid
        Row(
          children: [
            Expanded(
              child: LiquidGlassCard(
                radius: 20,
                opacity: 0.72,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SendParcelScreen(api: widget.api))),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF9800).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(Icons.inventory_2_rounded, color: Color(0xFFE67E00), size: 21),
                    ),
                    const SizedBox(height: 10),
                    Text(s.isHi ? 'पार्सल भेजें' : 'Send Parcel', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                    Text(s.isHi ? 'PIN से तेज़ पता' : 'Fast PIN lookup', style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: LiquidGlassCard(
                radius: 20,
                opacity: 0.72,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => RideBookingScreen(
                      api: widget.api,
                      initialPickup: _from,
                      initialDrop: _to,
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.emerald.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(Icons.groups_rounded, color: AppTheme.emerald, size: 21),
                    ),
                    const SizedBox(height: 10),
                    Text(s.isHi ? 'सभी राइड्स' : 'All Rides', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                    Text(s.isHi ? 'सीधी मैचिंग सीटें' : 'Matched route seats', style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRiderView(AppStrings s, String firstName) {
    final fareEst = _from != null && _to != null
        ? ApiService.localEstimateRide(
            distanceKm: _roadInfo?.distanceKm ?? ApiService.estimateDistanceKm(_from!, _to!),
            vehicleType: _vehicle,
          )
        : null;

    return Column(
      key: const ValueKey('rider'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF9E4400), Color(0xFFFF7A00), Color(0xFFFFB020)],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFF7A00).withValues(alpha: 0.28),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.isHi ? 'राइड दें और कमाई करें! 🚘' : 'Offer a Ride & Earn!',
                style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 4),
              Text(
                s.isHi
                    ? 'पोस्ट करते ही सभी Chalo Go यूज़र्स के फ़ोन में अलर्ट जाएगा!'
                    : 'Broadcasts instant alert to all installed users!',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.90), fontSize: 12.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        LiquidGlassCard(
          radius: 24,
          opacity: 0.78,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PlaceSearchField(
                api: widget.api,
                label: s.isHi ? 'प्रस्थान (Origin)' : 'Origin',
                placeholder: s.isHi ? 'Auto GPS या नाम लिखें' : 'Auto GPS or search',
                icon: Icons.my_location_rounded,
                value: _from,
                loadingGps: _detectingGps,
                showGpsButton: true,
                onDetectGps: _detectGps,
                onSelected: (p) {
                  setState(() => _from = p);
                  _refreshDistance();
                },
              ),
              const SizedBox(height: 10),
              PlaceSearchField(
                api: widget.api,
                label: s.isHi ? 'गंतव्य (Destination)' : 'Destination',
                placeholder: s.isHi ? 'जहाँ तक जा रहे हैं वहाँ खोजें' : 'Search destination',
                icon: Icons.flag_rounded,
                value: _to,
                biasLat: _from?.lat,
                biasLng: _from?.lng,
                onSelected: (p) {
                  setState(() => _to = p);
                  _refreshDistance();
                },
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final v in [('bike', 'बाइक'), ('auto', 'ऑटो'), ('car', 'कार'), ('suv', 'SUV')])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(v.$2),
                          selected: _vehicle == v.$1,
                          selectedColor: const Color(0xFFFF7A00),
                          labelStyle: TextStyle(
                            color: _vehicle == v.$1 ? Colors.white : AppTheme.textDark,
                            fontWeight: FontWeight.w700,
                          ),
                          onSelected: (_) => setState(() => _vehicle = v.$1),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(s.isHi ? 'खाली सीटें:' : 'Seats:', style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.textDark)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline_rounded),
                    onPressed: _seats > 1 ? () => setState(() => _seats--) : null,
                  ),
                  Text('$_seats', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline_rounded),
                    onPressed: _seats < 6 ? () => setState(() => _seats++) : null,
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                activeThumbColor: const Color(0xFFFF7A00),
                value: _acceptsParcel,
                onChanged: (v) => setState(() => _acceptsParcel = v),
                title: Text(
                  s.isHi ? 'रास्ते में पार्सल भी ले जा सकता हूँ' : 'Can also carry a parcel',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
              if (fareEst != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    'अनुमानित किराया: ₹${fareEst.totalAmount.toStringAsFixed(0)} · आपकी कमाई: ₹${fareEst.providerEarning.toStringAsFixed(0)}',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppTheme.emerald),
                  ),
                ),
              FigmaPrimaryButton(
                label: s.isHi ? 'अभी राइड पोस्ट करें (अलर्ट भेजें)' : 'Post Ride Now (Broadcast)',
                loading: _posting,
                backgroundColor: const Color(0xFFFF7A00),
                foregroundColor: Colors.white,
                onPressed: _quickPostRide,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        Row(
          children: [
            Expanded(
              child: LiquidGlassCard(
                radius: 20,
                opacity: 0.72,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DeliverParcelScreen(api: widget.api))),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF006BD6).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(Icons.local_shipping_rounded, color: Color(0xFF006BD6), size: 21),
                    ),
                    const SizedBox(height: 10),
                    Text(s.isHi ? 'पार्सल पहुँचाएँ' : 'Deliver Parcel', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                    Text(s.isHi ? 'रास्ते में अतिरिक्त कमाई' : 'Extra route earning', style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: LiquidGlassCard(
                radius: 20,
                opacity: 0.72,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OfferRideScreen(api: widget.api))),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryGreen.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(Icons.tune_rounded, color: AppTheme.primaryGreen, size: 21),
                    ),
                    const SizedBox(height: 10),
                    Text(s.isHi ? 'पूरा फॉर्म' : 'Full Form', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                    Text(s.isHi ? 'समय व नोट्स जोड़ें' : 'Add time & notes', style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ModeTab extends StatelessWidget {
  final bool active;
  final IconData icon;
  final String label;
  final List<Color> activeColors;
  final VoidCallback onTap;

  const _ModeTab({
    required this.active,
    required this.icon,
    required this.label,
    required this.activeColors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: active ? LinearGradient(colors: activeColors) : null,
          color: active ? null : Colors.transparent,
          boxShadow: active
              ? [BoxShadow(color: activeColors.first.withValues(alpha: 0.30), blurRadius: 12, offset: const Offset(0, 4))]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: active ? Colors.white : AppTheme.textMuted),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: active ? Colors.white : AppTheme.textDark,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
