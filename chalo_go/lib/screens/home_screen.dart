import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../services/notification_service.dart';
import '../services/places_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';
import '../widgets/place_search_field.dart';
import '../widgets/ride_popups.dart';
import 'deliver_parcel_screen.dart';
import 'live_map_screen.dart';
import 'notifications_screen.dart';
import 'offer_ride_screen.dart';
import 'profile_manage_screen.dart';
import 'ride_booking_screen.dart';
import 'send_parcel_screen.dart';

/// Premium ChaloGo Home Screen matching the exact approved layout:
///   1. Header: Logo + ChaloGo + "Ride Bhi... Delivery Bhi..." + Bell + Profile Avatar
///   2. Segmented Switch: Book Ride ↔ Offer Ride
///   3. Dynamic Admin-Managed Banner Carousel (with layered ChaloGo default hero!)
///   4. Floating From/To Card + Swap + GPS + big royal-blue Find Ride pill button
///   5. 4 Quick Action Cards (Send Parcel, All Rides, My Bookings, Payments) w/ curved colored bottom accents
///   6. Popular Services (Car Ride, Bike Ride, Parcel Delivery) using studio renders
class HomeScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback onOpenBookings;
  final VoidCallback? onOpenPayments;

  const HomeScreen({
    super.key,
    required this.api,
    required this.onOpenBookings,
    this.onOpenPayments,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // 0 = Book Ride, 1 = Offer Ride
  int _mode = 0;

  // Locations & road info
  SelectedPlace? _from;
  SelectedPlace? _to;
  RoadDistanceResult? _roadInfo;
  bool _detectingGps = true;
  bool _calcDistance = false;

  // Offer Ride quick state
  String _vehicle = 'car';
  int _seats = 3;
  bool _acceptsParcel = true;
  bool _posting = false;

  // Dynamic Admin-Managed Home Banners
  List<Map<String, dynamic>> _adminBanners = [];
  final PageController _bannerCtrl = PageController();
  Timer? _bannerTimer;
  int _bannerIndex = 0;

  @override
  void initState() {
    super.initState();
    widget.api.fetchLiveFareConfig();
    _detectGps();
    _loadBanners();
    _bannerTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || _mode != 0 || !_bannerCtrl.hasClients) return;
      final total = _totalBannerSlides;
      if (total <= 1) return;
      final next = (_bannerIndex + 1) % total;
      _bannerCtrl.animateToPage(
        next,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _bannerCtrl.dispose();
    super.dispose();
  }

  int get _totalBannerSlides => _adminBanners.isEmpty ? 3 : _adminBanners.length;

  Future<void> _loadBanners() async {
    final banners = await widget.api.fetchHomeBanners();
    if (!mounted) return;
    setState(() {
      _adminBanners = banners;
      _bannerIndex = 0;
    });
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
    if (_from == null || _to == null) {
      setState(() {
        _roadInfo = null;
        _calcDistance = false;
      });
      return;
    }
    setState(() => _calcDistance = true);
    final info = await PlacesService.fetchRoadDistance(widget.api, _from!, _to!);
    if (!mounted) return;
    setState(() {
      _roadInfo = info;
      _calcDistance = false;
    });
  }

  void _swapLocations() {
    setState(() {
      final tmp = _from;
      _from = _to;
      _to = tmp;
    });
    _refreshDistance();
  }

  void _openBooking({int tab = 0}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RideBookingScreen(
          api: widget.api,
          initialPickup: _from,
          initialDrop: _to,
          initialTab: tab,
        ),
      ),
    );
  }

  void _handleBannerAction(String? actionType) {
    switch (actionType) {
      case 'bike_ride':
        _openBooking(tab: 1);
        break;
      case 'parcel':
        Navigator.push(context, MaterialPageRoute(builder: (_) => SendParcelScreen(api: widget.api)));
        break;
      case 'offer_ride':
        setState(() => _mode = 1);
        break;
      case 'bookings':
        widget.onOpenBookings();
        break;
      case 'payments':
        if (widget.onOpenPayments != null) widget.onOpenPayments!();
        break;
      case 'book_ride':
      default:
        _openBooking(tab: 0);
        break;
    }
  }

  Future<void> _openLocationSheet(bool isFrom) async {
    LatLng mapCenter = (isFrom ? _from?.latLng : (_to?.latLng ?? _from?.latLng)) ??
        const LatLng(26.8467, 80.9462);
    SelectedPlace? previewPlace = isFrom ? _from : _to;
    bool resolvingMap = false;
    final sheetMapCtrl = MapController();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          Future<void> resolveOnMap(LatLng pt) async {
            setSheetState(() {
              mapCenter = pt;
              resolvingMap = true;
            });
            final p = await PlacesService.reverseGeocode(widget.api, pt.latitude, pt.longitude);
            if (!ctx.mounted) return;
            setSheetState(() {
              previewPlace = p;
              resolvingMap = false;
            });
          }

          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.80,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
              decoration: BoxDecoration(
                color: const Color(0xFFF6FAFF),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF003B8E).withValues(alpha: 0.16),
                    blurRadius: 24,
                    offset: const Offset(0, -6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.black12,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    isFrom ? 'पिकअप स्थान चुनें (From)' : 'कहाँ जाना है? (To)',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppTheme.textDark),
                  ),
                  const SizedBox(height: 10),
                  PlaceSearchField(
                    api: widget.api,
                    label: isFrom ? 'From' : 'To',
                    placeholder: isFrom ? 'शहर, जगह या GPS' : 'जगह का नाम या 6-अंक PIN खोजें',
                    icon: isFrom ? Icons.my_location_rounded : Icons.location_on_rounded,
                    value: previewPlace,
                    biasLat: !isFrom ? _from?.lat : null,
                    biasLng: !isFrom ? _from?.lng : null,
                    showGpsButton: isFrom,
                    loadingGps: isFrom && _detectingGps,
                    onDetectGps: () async {
                      await _detectGps();
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    onSelected: (p) {
                      setState(() {
                        if (isFrom) {
                          _from = p;
                        } else {
                          _to = p;
                        }
                      });
                      _refreshDistance();
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                  ),
                  const SizedBox(height: 10),
                  // LIVE MAP DIRECTLY BELOW SEARCH — never empty blank space!
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Stack(
                        children: [
                          FlutterMap(
                            mapController: sheetMapCtrl,
                            options: MapOptions(
                              initialCenter: mapCenter,
                              initialZoom: 15,
                              onTap: (_, pt) {
                                resolveOnMap(pt);
                                try {
                                  sheetMapCtrl.move(pt, 16);
                                } catch (_) {}
                              },
                            ),
                            children: [
                              TileLayer(
                                urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
                                userAgentPackageName: 'com.chalogo.app',
                                fallbackUrl: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                maxNativeZoom: 18,
                              ),
                              MarkerLayer(
                                markers: [
                                  Marker(
                                    point: mapCenter,
                                    width: 44,
                                    height: 44,
                                    child: Icon(
                                      Icons.location_on_rounded,
                                      size: 40,
                                      color: isFrom ? const Color(0xFF0052CC) : const Color(0xFFE53935),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Positioned(
                            top: 8,
                            left: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text(
                                'मैप पर टैप करके सही लोकेशन चुनें',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF0B254B)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    onPressed: (previewPlace == null || resolvingMap)
                        ? null
                        : () {
                            setState(() {
                              if (isFrom) {
                                _from = previewPlace;
                              } else {
                                _to = previewPlace;
                              }
                            });
                            _refreshDistance();
                            Navigator.pop(ctx);
                          },
                    icon: const Icon(Icons.check_circle_rounded, color: Colors.white),
                    label: Text(
                      resolvingMap
                          ? 'लोकेशन पहचानी जा रही है...'
                          : (previewPlace != null ? 'यही चुनें: ${previewPlace!.name}' : 'लोकेशन चुनें'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0052CC),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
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
      final fareEst = ApiService.localEstimateRide(
        distanceKm: _roadInfo?.distanceKm ?? ApiService.estimateDistanceKm(_from!, _to!),
        vehicleType: _vehicle,
      );
      await showRidePostedAnimatedDialog(
        context,
        vehicleType: _vehicle,
        originName: _from!.name,
        destName: _to!.name,
        seats: _seats,
        fare: fareEst.providerEarning,
      );
      NotificationService.checkNow(widget.api);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.api.language);

    return Scaffold(
      backgroundColor: const Color(0xFFEAF4FF),
      body: Stack(
        children: [
          // Soft Sky-Blue Reference Backdrop w/ subtle decorative wave accents
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFFC8ECFF),
                    Color(0xFFEAF5FF),
                    Color(0xFFF5F9FF),
                    Color(0xFFE3F2FF),
                  ],
                  stops: [0.0, 0.25, 0.72, 1.0],
                ),
              ),
            ),
          ),
          Positioned(
            top: 40,
            right: -60,
            child: Container(
              width: 170,
              height: 170,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF006BD6).withValues(alpha: 0.14),
              ),
            ),
          ),
          Positioned(
            bottom: -45,
            left: -50,
            child: Container(
              width: 190,
              height: 140,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(100),
                color: const Color(0xFF0077FF).withValues(alpha: 0.14),
              ),
            ),
          ),

          SafeArea(
            child: RefreshIndicator(
              color: const Color(0xFF005BEA),
              onRefresh: () async {
                await Future.wait([
                  widget.api.fetchLiveFareConfig(),
                  _loadBanners(),
                  _detectGps(),
                  NotificationService.checkNow(widget.api),
                ]);
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 102),
                children: [
                  // 1. TOP HEADER (Logo + ChaloGo + Tagline + Bell + Profile)
                  _buildHeader(),
                  const SizedBox(height: 12),

                  // 2. TOP SEGMENTED SWITCH (Book Ride ↔ Offer Ride)
                  _buildModeSwitch(s),
                  const SizedBox(height: 12),

                  // 3. MODE BODY
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    switchInCurve: Curves.easeOutCubic,
                    child: _mode == 0 ? _buildBookRideBody(s) : _buildOfferRideBody(s),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    final userPhoto = widget.api.user?.photoUrl;
    return Row(
      children: [
        // Rounded white logo badge
        Container(
          width: 48,
          height: 48,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0052CC).withValues(alpha: 0.16),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.asset(
              'assets/images/chalogo_logo.png',
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Icon(Icons.directions_car_filled_rounded, color: Color(0xFF0052CC)),
            ),
          ),
        ),
        const SizedBox(width: 10),
        // Brand wordmark + italic tagline
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RichText(
                text: const TextSpan(
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, height: 1.0, letterSpacing: -0.4),
                  children: [
                    TextSpan(text: 'Chalo', style: TextStyle(color: Color(0xFF0047B3))),
                    TextSpan(text: 'Go', style: TextStyle(color: Color(0xFFFF6B00))),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                'Ride Bhi... Delivery Bhi...',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  fontStyle: FontStyle.italic,
                  color: Color(0xFF0F2D59),
                ),
              ),
            ],
          ),
        ),
        // Notification Bell Circle w/ live red badge
        ValueListenableBuilder<int>(
          valueListenable: NotificationService.unreadCount,
          builder: (_, count, __) => Stack(
            clipBehavior: Clip.none,
            children: [
              _CircleIconBtn(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => NotificationsScreen(api: widget.api)),
                ),
                child: const Icon(Icons.notifications_none_rounded, color: Color(0xFF0D2E5E), size: 22),
              ),
              if (count > 0)
                Positioned(
                  right: 1,
                  top: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE53935),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white, width: 1.4),
                    ),
                    child: Text(
                      count > 9 ? '9+' : '$count',
                      style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        // User Profile Circle
        _CircleIconBtn(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => ProfileManageScreen(api: widget.api)),
          ),
          child: userPhoto != null && userPhoto.isNotEmpty
              ? ClipOval(child: buildUserAvatar(userPhoto, radius: 19))
              : const Icon(Icons.person_rounded, color: Color(0xFF0052CC), size: 23),
        ),
      ],
    );
  }

  Widget _buildModeSwitch(AppStrings s) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0047B3).withValues(alpha: 0.12),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _TopSwitchPill(
              active: _mode == 0,
              icon: Icons.directions_car_filled_rounded,
              label: s.isHi ? 'Book Ride' : 'Book Ride',
              activeGradient: const [Color(0xFF0047D1), Color(0xFF007BFF)],
              onTap: () => setState(() => _mode = 0),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _TopSwitchPill(
              active: _mode == 1,
              icon: Icons.handshake_rounded,
              label: s.isHi ? 'Offer Ride' : 'Offer Ride',
              activeGradient: const [Color(0xFFFF6B00), Color(0xFFFF9E1B)],
              onTap: () => setState(() => _mode = 1),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBookRideBody(AppStrings s) {
    return Column(
      key: const ValueKey('book-ride-home'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 3. DYNAMIC ADMIN-MANAGED BANNER CAROUSEL
        _buildBannerCarousel(),
        const SizedBox(height: 12),

        // 4. FLOATING FROM / TO CARD + SWAP + GPS + FIND RIDE
        _buildLocationSearchCard(s),
        const SizedBox(height: 14),

        // 5. FOUR QUICK ACTION CARDS ROW
        _buildQuickActionRow(s),
        const SizedBox(height: 16),

        // 6. POPULAR SERVICES SECTION
        Row(
          children: [
            const Icon(Icons.star_rounded, color: Color(0xFFFFB000), size: 22),
            const SizedBox(width: 5),
            const Text(
              'Popular Services',
              style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w900, color: Color(0xFF0B254B)),
            ),
            const Spacer(),
            InkWell(
              onTap: () => _openBooking(tab: 0),
              borderRadius: BorderRadius.circular(10),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  children: [
                    Text(
                      'See All',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF0047B3)),
                    ),
                    Icon(Icons.chevron_right_rounded, size: 17, color: Color(0xFF0047B3)),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _PopularServiceCard(
                title: 'Car Ride',
                subtitle: 'Comfortable Ride',
                assetPath: 'assets/images/vehicle_mini.png',
                gradientColors: const [Color(0xFFFFFFFF), Color(0xFFDCEEFF)],
                fallbackIcon: Icons.directions_car_filled_rounded,
                onTap: () => _openBooking(tab: 0),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: _PopularServiceCard(
                title: 'Bike Ride',
                subtitle: 'Fast & Affordable',
                assetPath: 'assets/images/vehicle_bike.png',
                gradientColors: const [Color(0xFFFFFFFF), Color(0xFFD9F7E4)],
                fallbackIcon: Icons.two_wheeler_rounded,
                onTap: () => _openBooking(tab: 1),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: _PopularServiceCard(
                title: 'Parcel Delivery',
                subtitle: 'Send Anything',
                assetPath: 'assets/images/icons/icon_parcel.png',
                gradientColors: const [Color(0xFFFFECD6), Color(0xFFFFFAF2)],
                fallbackIcon: Icons.inventory_2_rounded,
                isIconAsset: true,
                onTap: () => _openBooking(tab: 2),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBannerCarousel() {
    final slides = _adminBanners.isNotEmpty
        ? _adminBanners.map((b) => _AdminBannerSlide(banner: b, onTap: () => _handleBannerAction(b['actionType']?.toString()))).toList()
        : <Widget>[
            _DefaultHeroBanner(
              headline: 'Smart Travel &\nFast Delivery',
              onTap: () => _openBooking(tab: 0),
            ),
            _DefaultHeroBanner(
              headline: 'Fast Bike Rides\nin Minutes',
              accentColors: const [Color(0xFF005C4B), Color(0xFF00A878), Color(0xFF66E2B7)],
              onTap: () => _openBooking(tab: 1),
            ),
            _DefaultHeroBanner(
              headline: 'Safe Parcel\nDoor-to-Door',
              accentColors: const [Color(0xFF1A2B7E), Color(0xFF2855D6), Color(0xFF56B4FF)],
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SendParcelScreen(api: widget.api))),
            ),
          ];

    return SizedBox(
      height: 158,
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: PageView(
              controller: _bannerCtrl,
              onPageChanged: (i) => setState(() => _bannerIndex = i),
              children: slides,
            ),
          ),
          // Pagination dots inside bottom center of banner (matching screenshot!)
          Positioned(
            bottom: 9,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(slides.length, (i) {
                final active = i == _bannerIndex;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 10 : 7,
                  height: active ? 10 : 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: active ? const Color(0xFF005BEA) : Colors.white.withValues(alpha: 0.78),
                    border: Border.all(color: Colors.white, width: active ? 1.5 : 0.8),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLocationSearchCard(AppStrings s) {
    final fromLabel = _detectingGps
        ? 'Detecting GPS...'
        : (_from?.name ?? 'Current Location');
    final toLabel = _to?.name ?? 'Where do you want to go?';

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE1EEFF), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0047B3).withValues(alpha: 0.11),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Left Column: From + To + Find Ride Button
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // FROM row
                InkWell(
                  onTap: () => _openLocationSheet(true),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        const Icon(Icons.location_on_rounded, color: Color(0xFF0066FF), size: 23),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('From', style: TextStyle(fontSize: 11, color: Color(0xFF6B7B93), fontWeight: FontWeight.w600)),
                              Text(
                                fromLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Color(0xFF0B254B)),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: Color(0xFF42628F), size: 20),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 10, color: Color(0xFFE6EEF8)),
                // TO row
                InkWell(
                  onTap: () => _openLocationSheet(false),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        const Icon(Icons.location_on_rounded, color: Color(0xFFE53935), size: 23),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('To', style: TextStyle(fontSize: 11, color: Color(0xFF6B7B93), fontWeight: FontWeight.w600)),
                              Text(
                                toLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: _to != null ? FontWeight.w800 : FontWeight.w600,
                                  color: _to != null ? const Color(0xFF0B254B) : const Color(0xFF7B8CA4),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: Color(0xFF42628F), size: 20),
                      ],
                    ),
                  ),
                ),
                if (_calcDistance || _roadInfo != null) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF3FF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _calcDistance
                          ? 'दूरी निकाली जा रही है...'
                          : '${_roadInfo!.distanceKm} km · ~${_roadInfo!.durationMin} min',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF0047B3)),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                // Big Royal Blue "Find Ride" Pill Button
                SizedBox(
                  height: 46,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(25),
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0047D1), Color(0xFF007BFF)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF005BEA).withValues(alpha: 0.34),
                          blurRadius: 12,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: ElevatedButton.icon(
                      onPressed: () => _openBooking(tab: 0),
                      icon: const Icon(Icons.search_rounded, size: 22, color: Colors.white),
                      label: Text(
                        s.isHi ? 'Find Ride' : 'Find Ride',
                        style: const TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w900),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // Right Column: Circular Swap Button + GPS Button
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              InkWell(
                onTap: _swapLocations,
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFFF3F8FF),
                    border: Border.all(color: const Color(0xFFD6E6FA), width: 1.2),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0047B3).withValues(alpha: 0.08),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.swap_vert_rounded, color: Color(0xFF0B2E66), size: 23),
                ),
              ),
              const SizedBox(height: 16),
              InkWell(
                onTap: _detectGps,
                borderRadius: BorderRadius.circular(24),
                child: Column(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFFEAF4FF),
                        border: Border.all(color: const Color(0xFFCCE2FF), width: 1.2),
                      ),
                      child: _detectingGps
                          ? const Padding(
                              padding: EdgeInsets.all(11),
                              child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0052CC)),
                            )
                          : const Icon(Icons.my_location_rounded, color: Color(0xFF0052CC), size: 21),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'GPS',
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF0B254B)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionRow(AppStrings s) {
    return Row(
      children: [
        Expanded(
          child: _QuickActionCard(
            title: 'Send Parcel',
            subtitle: 'Safe & Fast',
            accentColor: const Color(0xFF1D88FF),
            assetPath: 'assets/images/icons/icon_parcel.png',
            fallbackIcon: Icons.inventory_2_rounded,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SendParcelScreen(api: widget.api))),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _QuickActionCard(
            title: 'All Rides',
            subtitle: 'Car & Bike',
            accentColor: const Color(0xFF28B446),
            assetPath: 'assets/images/icons/icon_car.png',
            fallbackIcon: Icons.directions_car_filled_rounded,
            onTap: () => _openBooking(tab: 0),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _QuickActionCard(
            title: 'My Bookings',
            subtitle: 'View History',
            accentColor: const Color(0xFFFF7A00),
            fallbackIcon: Icons.calendar_month_rounded,
            iconTint: const Color(0xFF006BD6),
            onTap: widget.onOpenBookings,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _QuickActionCard(
            title: 'Payments',
            subtitle: 'Wallet & More',
            accentColor: const Color(0xFF8B3DFF),
            assetPath: 'assets/images/icons/icon_wallet.png',
            fallbackIcon: Icons.account_balance_wallet_rounded,
            onTap: () {
              if (widget.onOpenPayments != null) {
                widget.onOpenPayments!();
              }
            },
          ),
        ),
      ],
    );
  }

  Widget _buildOfferRideBody(AppStrings s) {
    final fareEst = _from != null && _to != null
        ? ApiService.localEstimateRide(
            distanceKm: _roadInfo?.distanceKm ?? ApiService.estimateDistanceKm(_from!, _to!),
            vehicleType: _vehicle,
          )
        : null;

    return Column(
      key: const ValueKey('offer-ride-home'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF9E4400), Color(0xFFFF7A00), Color(0xFFFFB020)],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFF7A00).withValues(alpha: 0.28),
                blurRadius: 18,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.isHi ? 'राइड दें और कमाई करें! 🚘' : 'Offer a Ride & Earn!',
                style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 4),
              Text(
                s.isHi
                    ? 'पोस्ट करते ही सभी Chalo Go यूज़र्स के फ़ोन में अलर्ट जाएगा!'
                    : 'Broadcasts instant alert to all installed users!',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.92), fontSize: 12.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        LiquidGlassCard(
          radius: 22,
          opacity: 0.92,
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
              const SizedBox(height: 10),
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
              const SizedBox(height: 6),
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
                opacity: 0.90,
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
                    const SizedBox(height: 8),
                    Text(s.isHi ? 'पार्सल पहुँचाएँ' : 'Deliver Parcel', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                    Text(s.isHi ? 'रास्ते में अतिरिक्त कमाई' : 'Extra route earning', style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: LiquidGlassCard(
                radius: 20,
                opacity: 0.90,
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
                    const SizedBox(height: 8),
                    Text(s.isHi ? 'पूरा फॉर्म' : 'Full Form', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                    Text(s.isHi ? 'समय व नोट्स जोड़ें' : 'Add time & notes', style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        LiquidGlassCard(
          radius: 20,
          opacity: 0.90,
          padding: const EdgeInsets.all(13),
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
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF006BD6), Color(0xFF00B4FF)]),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.map_rounded, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('लाइव मैप देखें', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                    Text('रूट, दूरी और ETA चेक करें', style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios_rounded, size: 15, color: Color(0xFF006BD6)),
            ],
          ),
        ),
      ],
    );
  }
}

class _CircleIconBtn extends StatelessWidget {
  final Widget child;
  final VoidCallback onTap;

  const _CircleIconBtn({required this.child, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0047B3).withValues(alpha: 0.12),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Center(child: child),
      ),
    );
  }
}

class _TopSwitchPill extends StatelessWidget {
  final bool active;
  final IconData icon;
  final String label;
  final List<Color> activeGradient;
  final VoidCallback onTap;

  const _TopSwitchPill({
    required this.active,
    required this.icon,
    required this.label,
    required this.activeGradient,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: active ? LinearGradient(colors: activeGradient) : null,
          color: active ? null : Colors.transparent,
          boxShadow: active
              ? [
                  BoxShadow(
                    color: activeGradient.first.withValues(alpha: 0.30),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 19, color: active ? Colors.white : const Color(0xFF0B3D91)),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: active ? Colors.white : const Color(0xFF0B254B),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Renders an Admin-uploaded dynamic banner (base64 data URI or HTTPS URL) with optional caption overlay.
class _AdminBannerSlide extends StatelessWidget {
  final Map<String, dynamic> banner;
  final VoidCallback onTap;

  const _AdminBannerSlide({required this.banner, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final imageUrl = banner['imageUrl']?.toString().trim() ?? '';
    final title = banner['title']?.toString().trim() ?? '';
    final subtitle = banner['subtitle']?.toString().trim() ?? '';

    Widget? img;
    if (imageUrl.startsWith('data:image')) {
      try {
        img = Image.memory(
          base64Decode(imageUrl.split(',').last),
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        );
      } catch (_) {}
    } else if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      img = Image.network(
        imageUrl,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    }

    if (img == null) {
      return _DefaultHeroBanner(
        headline: title.isNotEmpty ? title : 'Smart Travel &\nFast Delivery',
        onTap: onTap,
      );
    }

    return GestureDetector(
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          img,
          if (title.isNotEmpty || subtitle.isNotEmpty)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 18, 14, 24),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.black.withValues(alpha: 0.62)],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (title.isNotEmpty)
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w900),
                      ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.90), fontSize: 11.5, fontWeight: FontWeight.w600),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Built-in crisp layered ChaloGo Hero Banner shown whenever no custom Admin banner is active.
class _DefaultHeroBanner extends StatelessWidget {
  final String headline;
  final List<Color> accentColors;
  final VoidCallback onTap;

  const _DefaultHeroBanner({
    required this.headline,
    this.accentColors = const [Color(0xFF0052CC), Color(0xFF1990FF), Color(0xFF96E4FF)],
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: accentColors,
          ),
        ),
        child: Stack(
          children: [
            // Bottom-right layered clean white studio horizon fade so vehicle studio renders blend seamlessly
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 84,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    stops: const [0.0, 0.34, 0.56, 1.0],
                    colors: [
                      Colors.white.withValues(alpha: 0.0),
                      Colors.white.withValues(alpha: 0.08),
                      Colors.white.withValues(alpha: 0.96),
                      Colors.white,
                    ],
                  ),
                ),
              ),
            ),
            // Crisp dark road accent stripe right along the bottom edge
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 16,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFF0A2A66).withValues(alpha: 0.72),
                      const Color(0xFF0E3A85).withValues(alpha: 0.85),
                    ],
                  ),
                ),
              ),
            ),
            // Soft cloud glow circle
            Positioned(
              right: 30,
              top: -28,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.22),
                ),
              ),
            ),
            // Left copy block
            Positioned(
              left: 14,
              top: 14,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RichText(
                    text: const TextSpan(
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, height: 1.0),
                      children: [
                        TextSpan(text: 'Chalo', style: TextStyle(color: Colors.white)),
                        TextSpan(text: 'Go', style: TextStyle(color: Color(0xFFFFD000))),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Ride Bhi... Delivery Bhi...',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10.8,
                      fontStyle: FontStyle.italic,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final item in ['Car Ride', 'Bike Ride', 'Parcel Delivery'])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2.5),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.check_circle_rounded, color: Color(0xFFFFE15D), size: 13),
                          const SizedBox(width: 4),
                          Text(
                            item,
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            // Top-right angled promo pill
            Positioned(
              right: 12,
              top: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFD400),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.16),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Text(
                  headline,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF0A2A66),
                    fontSize: 10.2,
                    height: 1.15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
            // Bottom-right layered real studio vehicle & parcel renders
            Positioned(
              right: 92,
              bottom: 12,
              width: 112,
              height: 70,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.asset(
                  'assets/images/vehicle_sedan.png',
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
            Positioned(
              right: 34,
              bottom: 16,
              width: 68,
              height: 58,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.asset(
                  'assets/images/vehicle_bike.png',
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
            Positioned(
              right: 5,
              bottom: 24,
              width: 40,
              height: 40,
              child: Image.asset(
                'assets/images/icons/icon_parcel.png',
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Quick Action Card matching screenshot: rounded white card + 3D icon + bold title + sub + colored bottom arc & round arrow!
class _QuickActionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color accentColor;
  final String? assetPath;
  final IconData fallbackIcon;
  final Color? iconTint;
  final VoidCallback onTap;

  const _QuickActionCard({
    required this.title,
    required this.subtitle,
    required this.accentColor,
    this.assetPath,
    required this.fallbackIcon,
    this.iconTint,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        height: 116,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: accentColor.withValues(alpha: 0.14),
              blurRadius: 12,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            // Soft bottom colored wash matching screenshot
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 30,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      accentColor.withValues(alpha: 0.0),
                      accentColor.withValues(alpha: 0.22),
                    ],
                  ),
                ),
              ),
            ),
            // Solid colored curved accent bar along bottom edge
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 7,
              child: Container(color: accentColor),
            ),
            // Content
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 9, 6, 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    height: 38,
                    child: assetPath != null
                        ? Image.asset(
                            assetPath!,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => Icon(fallbackIcon, size: 30, color: iconTint ?? accentColor),
                          )
                        : Icon(fallbackIcon, size: 32, color: iconTint ?? accentColor),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11.2, fontWeight: FontWeight.w900, color: Color(0xFF0B254B)),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 9.2, fontWeight: FontWeight.w600, color: Color(0xFF5E718A)),
                  ),
                ],
              ),
            ),
            // Small circular colored arrow badge on bottom right
            Positioned(
              right: 6,
              bottom: 10,
              child: Container(
                width: 17,
                height: 17,
                decoration: BoxDecoration(
                  color: accentColor,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Popular Service Card matching screenshot: pastel tint card + studio render + title + subtitle + blue `>` circle.
class _PopularServiceCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String assetPath;
  final List<Color> gradientColors;
  final IconData fallbackIcon;
  final bool isIconAsset;
  final VoidCallback onTap;

  const _PopularServiceCard({
    required this.title,
    required this.subtitle,
    required this.assetPath,
    required this.gradientColors,
    required this.fallbackIcon,
    this.isIconAsset = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        height: 120,
        padding: const EdgeInsets.fromLTRB(8, 8, 7, 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradientColors,
          ),
          border: Border.all(color: Colors.white, width: 1.4),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0A3A70).withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: isIconAsset ? Colors.transparent : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                clipBehavior: Clip.antiAlias,
                child: Center(
                  child: Image.asset(
                    assetPath,
                    height: isIconAsset ? 48 : 58,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => Icon(fallbackIcon, size: 38, color: const Color(0xFF0052CC)),
                  ),
                ),
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.4, fontWeight: FontWeight.w900, color: Color(0xFF0B254B)),
                      ),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 9.0, fontWeight: FontWeight.w600, color: Color(0xFF5A6D85)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 2),
                Container(
                  width: 19,
                  height: 19,
                  decoration: const BoxDecoration(
                    color: Color(0xFF0052CC),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 14),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
