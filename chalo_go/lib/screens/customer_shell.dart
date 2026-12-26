import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_service.dart';
import '../services/call_service.dart';
import '../services/notification_service.dart';
import '../services/places_service.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';
import '../widgets/place_search_field.dart';
import '../widgets/ride_popups.dart';
import 'bookings_screen.dart';
import 'help_safety_screen.dart';
import 'notifications_screen.dart';
import 'profile_manage_screen.dart';
import 'ride_booking_screen.dart';
import 'send_parcel_screen.dart';
import 'wallet_screen.dart';

/// Complete ChaloGo Customer Dashboard Shell:
/// Bottom Nav: Home | Services | My Rides | Profile
class CustomerShell extends StatefulWidget {
  final ApiService api;
  final VoidCallback onSwitchToDriver;

  const CustomerShell({
    super.key,
    required this.api,
    required this.onSwitchToDriver,
  });

  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell> {
  static const _recentKey = 'cg_recent_destinations_v1';

  int _index = 0;
  final MapController _mapCtrl = MapController();

  SelectedPlace? _currentPlace;
  LatLng _center = const LatLng(26.8467, 80.9462);
  bool _detectingGps = true;
  List<Map<String, dynamic>> _nearbyDrivers = [];
  List<Map<String, dynamic>> _services = [];
  List<Map<String, dynamic>> _banners = [];
  List<String> _recentSearches = [];
  Timer? _driversTimer;

  @override
  void initState() {
    super.initState();
    NotificationService.onIncomingRideRequest = (item) {
      if (!mounted) return;
      showIncomingRideRequestDialog(
        context,
        title: item.title,
        body: item.body,
        onOpenBookings: () {
          if (!mounted) return;
          if (item.type == 'open_ride_request') {
            Navigator.push(context, MaterialPageRoute(builder: (_) => NotificationsScreen(api: widget.api)));
          } else {
            setState(() => _index = 2);
          }
        },
      );
    };
    NotificationService.init(widget.api);
    CallService.startIncomingListener(() => context, widget.api);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        UpdateService.checkAndPrompt(context, widget.api);
        showAdminPromoPopupIfAvailable(context, widget.api, role: 'customer');
      }
    });
    _bootstrapHome();
    _driversTimer = Timer.periodic(const Duration(seconds: 12), (_) => _loadNearbyDrivers());
  }

  @override
  void dispose() {
    _driversTimer?.cancel();
    NotificationService.onIncomingRideRequest = null;
    NotificationService.stop();
    CallService.stop();
    super.dispose();
  }

  Future<void> _bootstrapHome() async {
    await Future.wait([
      widget.api.fetchLiveFareConfig(),
      _detectGps(),
      _loadServices(),
      _loadBanners(),
      _loadNearbyDrivers(),
      _loadRecents(),
    ]);
  }

  Future<void> _detectGps() async {
    setState(() => _detectingGps = true);
    final p = await PlacesService.detectCurrentPlace(widget.api);
    if (!mounted) return;
    setState(() {
      if (p != null) {
        _currentPlace = p;
        _center = p.latLng;
      }
      _detectingGps = false;
    });
    if (p != null) {
      try {
        _mapCtrl.move(p.latLng, 14.5);
      } catch (_) {}
    }
  }

  Future<void> _loadServices() async {
    final list = await widget.api.fetchServices();
    if (!mounted) return;
    setState(() => _services = list);
  }

  Future<void> _loadBanners() async {
    final list = await widget.api.fetchHomeBanners();
    if (!mounted) return;
    setState(() => _banners = list);
  }

  Future<void> _loadNearbyDrivers() async {
    final list = await widget.api.fetchNearbyDrivers();
    if (!mounted) return;
    setState(() => _nearbyDrivers = list);
  }

  Future<void> _loadRecents() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() => _recentSearches = prefs.getStringList(_recentKey) ?? []);
    } catch (_) {}
  }

  Future<void> _saveRecent(String placeName) async {
    final name = placeName.trim();
    if (name.isEmpty) return;
    final updated = [name, ..._recentSearches.where((e) => e != name)].take(6).toList();
    setState(() => _recentSearches = updated);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_recentKey, updated);
    } catch (_) {}
  }

  void _openBooking({int tab = 0, SelectedPlace? drop}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RideBookingScreen(
          api: widget.api,
          initialPickup: _currentPlace,
          initialDrop: drop,
          initialTab: tab,
        ),
      ),
    );
  }

  /// "Where do you want to go?" interactive sheet with:
  ///   - Pickup / Drop fields
  ///   - Select on Map option
  ///   - Add Stop option
  ///   - Recent Searches list
  Future<void> _openDestinationSheet() async {
    SelectedPlace? pickup = _currentPlace;
    SelectedPlace? drop;
    bool showStop = false;
    final stopCtrl = TextEditingController();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(12, 12, 12, MediaQuery.of(ctx).viewInsets.bottom + 14),
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
            decoration: const BoxDecoration(
              color: Color(0xFFF6FAFF),
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(child: Container(width: 44, height: 4, decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(4)))),
                  const SizedBox(height: 12),
                  const Text('कहाँ जाना है? (Where do you want to go?)', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                  const SizedBox(height: 12),
                  PlaceSearchField(
                    api: widget.api,
                    label: 'Pickup (From)',
                    placeholder: 'Current GPS Location',
                    icon: Icons.my_location_rounded,
                    value: pickup,
                    showGpsButton: true,
                    onDetectGps: () async {
                      final p = await PlacesService.detectCurrentPlace(widget.api);
                      if (p != null) setS(() => pickup = p);
                    },
                    onSelected: (p) => setS(() => pickup = p),
                  ),
                  const SizedBox(height: 10),
                  if (showStop) ...[
                    TextField(
                      controller: stopCtrl,
                      decoration: const InputDecoration(
                        labelText: 'बीच का स्टॉप (Add Stop)',
                        prefixIcon: Icon(Icons.add_location_alt_rounded, color: Color(0xFFFF7A00)),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  PlaceSearchField(
                    api: widget.api,
                    label: 'Drop (To)',
                    placeholder: 'Search destination or PIN code',
                    icon: Icons.location_on_rounded,
                    value: drop,
                    biasLat: pickup?.lat,
                    biasLng: pickup?.lng,
                    onSelected: (p) {
                      setS(() => drop = p);
                      _saveRecent(p.name);
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            _openBooking(tab: 0, drop: drop);
                          },
                          icon: const Icon(Icons.map_rounded, size: 18, color: Color(0xFF0052CC)),
                          label: const Text('Select on Map', style: TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => setS(() => showStop = !showStop),
                          icon: Icon(showStop ? Icons.remove_circle_outline : Icons.add_circle_outline, size: 18, color: const Color(0xFFFF7A00)),
                          label: Text(showStop ? 'Remove Stop' : 'Add Stop', style: const TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ],
                  ),
                  if (_recentSearches.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const Text('Recent Searches', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: AppTheme.textMuted)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _recentSearches
                          .map(
                            (r) => ActionChip(
                              avatar: const Icon(Icons.history_rounded, size: 15, color: Color(0xFF0052CC)),
                              label: Text(r, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                              onPressed: () {
                                Navigator.pop(ctx);
                                _openBooking(tab: 0);
                              },
                            ),
                          )
                          .toList(),
                    ),
                  ],
                  const SizedBox(height: 14),
                  FigmaPrimaryButton(
                    label: 'राइड चुनें (Continue) →',
                    backgroundColor: const Color(0xFF0052CC),
                    foregroundColor: Colors.white,
                    onPressed: () {
                      Navigator.pop(ctx);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => RideBookingScreen(
                            api: widget.api,
                            initialPickup: pickup,
                            initialDrop: drop,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  IconData _iconForService(String iconKey) {
    switch (iconKey) {
      case 'bike':
      case 'women_bike':
        return Icons.two_wheeler_rounded;
      case 'auto':
      case 'e_rickshaw':
        return Icons.electric_rickshaw_rounded;
      case 'parcel':
        return Icons.inventory_2_rounded;
      default:
        return Icons.directions_car_filled_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _buildHome(),
      _buildServices(),
      BookingsScreen(api: widget.api),
      _buildProfile(),
    ];

    return Scaffold(
      body: pages[_index],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _index,
        onTap: (i) => setState(() => _index = i),
        type: BottomNavigationBarType.fixed,
        selectedItemColor: const Color(0xFF0052CC),
        unselectedItemColor: AppTheme.textMuted,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.grid_view_rounded), label: 'Services'),
          BottomNavigationBarItem(icon: Icon(Icons.history_rounded), label: 'My Rides'),
          BottomNavigationBarItem(icon: Icon(Icons.person_rounded), label: 'Profile'),
        ],
      ),
    );
  }

  Widget _buildHome() {
    final locTitle = _detectingGps ? 'Detecting live location...' : (_currentPlace?.name ?? 'Current Location');

    return LiquidGlassBackground(
      child: SafeArea(
        child: RefreshIndicator(
          onRefresh: _bootstrapHome,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 20),
            children: [
              // Top Bar: Current Live Location Name + Notification Bell
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.location_on_rounded, color: Color(0xFF0052CC), size: 22),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Your Location', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppTheme.textMuted)),
                        Text(
                          locTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF0B254B)),
                        ),
                      ],
                    ),
                  ),
                  ValueListenableBuilder<int>(
                    valueListenable: NotificationService.unreadCount,
                    builder: (_, count, __) => Stack(
                      clipBehavior: Clip.none,
                      children: [
                        IconButton(
                          style: IconButton.styleFrom(backgroundColor: Colors.white),
                          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NotificationsScreen(api: widget.api))),
                          icon: const Icon(Icons.notifications_none_rounded, color: Color(0xFF0B254B)),
                        ),
                        if (count > 0)
                          Positioned(
                            right: 2,
                            top: 2,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: const BoxDecoration(color: Color(0xFFE53935), shape: BoxShape.circle),
                              child: Text(count > 9 ? '9+' : '$count', style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900)),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Live Customer Map with Blue Dot + Nearby Online Drivers (Cars/Bikes)!
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: SizedBox(
                  height: 215,
                  child: Stack(
                    children: [
                      FlutterMap(
                        mapController: _mapCtrl,
                        options: MapOptions(initialCenter: _center, initialZoom: 14.5),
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
                                point: _center,
                                width: 30,
                                height: 30,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0066FF).withValues(alpha: 0.25),
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Container(
                                    width: 14,
                                    height: 14,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF0066FF),
                                      shape: BoxShape.circle,
                                      border: Border.all(color: Colors.white, width: 2.5),
                                    ),
                                  ),
                                ),
                              ),
                              ..._nearbyDrivers.map((d) {
                                final lat = (d['lat'] as num).toDouble();
                                final lng = (d['lng'] as num).toDouble();
                                final isBike = (d['serviceType']?.toString() ?? '').contains('bike');
                                return Marker(
                                  point: LatLng(lat, lng),
                                  width: 34,
                                  height: 34,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: const Color(0xFF16A34A), width: 2),
                                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 6)],
                                    ),
                                    child: Icon(
                                      isBike ? Icons.two_wheeler_rounded : Icons.directions_car_filled_rounded,
                                      color: const Color(0xFF0052CC),
                                      size: 18,
                                    ),
                                  ),
                                );
                              }),
                            ],
                          ),
                        ],
                      ),
                      Positioned(
                        right: 10,
                        bottom: 10,
                        child: FloatingActionButton.small(
                          heroTag: 'cust_home_gps',
                          backgroundColor: Colors.white,
                          onPressed: _detectGps,
                          child: const Icon(Icons.my_location_rounded, color: Color(0xFF0052CC)),
                        ),
                      ),
                      Positioned(
                        left: 10,
                        top: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(14)),
                          child: Text(
                            _nearbyDrivers.isNotEmpty
                                ? '🟢 ${_nearbyDrivers.length} राइडर पास में उपलब्ध'
                                : '📍 लाइव लोकेशन सक्रिय',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF0B254B)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // "Where do you want to go?" Search Bar
              InkWell(
                onTap: _openDestinationSheet,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFCCE2FF), width: 1.5),
                    boxShadow: [
                      BoxShadow(color: const Color(0xFF0052CC).withValues(alpha: 0.12), blurRadius: 14, offset: const Offset(0, 5)),
                    ],
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.search_rounded, color: Color(0xFF0052CC), size: 25),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Where do you want to go?',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF425B7D)),
                        ),
                      ),
                      Icon(Icons.arrow_forward_rounded, color: Color(0xFF0052CC)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Admin-managed Dynamic Banner strip if available
              if (_banners.isNotEmpty) ...[
                SizedBox(
                  height: 115,
                  child: PageView.builder(
                    itemCount: _banners.length,
                    itemBuilder: (_, i) {
                      final img = _banners[i]['imageUrl']?.toString() ?? '';
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: img.startsWith('data:image')
                            ? Image.memory(base64Decode(img.split(',').last), fit: BoxFit.cover)
                            : Image.network(img, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // Services Grid (Admin-managed!)
              Row(
                children: [
                  const Text('Services', style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                  const Spacer(),
                  TextButton(onPressed: () => setState(() => _index = 1), child: const Text('See All')),
                ],
              ),
              _servicesGrid(limit: 6),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildServices() {
    return LiquidGlassBackground(
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            const Text('सभी सेवाएँ (Services)', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
            const SizedBox(height: 4),
            const Text('Admin Panel से सीधे नियंत्रित लाइव सर्विस', style: TextStyle(fontSize: 12.5, color: AppTheme.textMuted)),
            const SizedBox(height: 14),
            _servicesGrid(limit: 50),
          ],
        ),
      ),
    );
  }

  Widget _servicesGrid({int limit = 12}) {
    final items = (_services.isNotEmpty
            ? _services
            : [
                {'id': 'bike', 'name': 'Bike', 'subtitle': 'Fast', 'icon': 'bike'},
                {'id': 'car', 'name': 'Car', 'subtitle': 'Comfort', 'icon': 'car'},
                {'id': 'auto', 'name': 'Auto', 'subtitle': 'Easy', 'icon': 'auto'},
                {'id': 'e_rickshaw', 'name': 'E-Rickshaw', 'subtitle': 'Eco', 'icon': 'e_rickshaw'},
                {'id': 'women_bike', 'name': 'Women Bike', 'subtitle': 'Safe', 'icon': 'women_bike'},
                {'id': 'parcel', 'name': 'Parcel', 'subtitle': 'Send Fast', 'icon': 'parcel'},
              ])
        .take(limit)
        .toList();

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.95,
      ),
      itemBuilder: (_, i) {
        final s = items[i];
        final id = s['id']?.toString() ?? 'car';
        final iconKey = s['icon']?.toString() ?? id;
        return InkWell(
          onTap: () {
            if (id == 'parcel') {
              Navigator.push(context, MaterialPageRoute(builder: (_) => SendParcelScreen(api: widget.api)));
            } else if (id == 'bike' || id == 'women_bike') {
              _openBooking(tab: 1);
            } else {
              _openBooking(tab: 0);
            }
          },
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE0ECFA)),
              boxShadow: [BoxShadow(color: const Color(0xFF0052CC).withValues(alpha: 0.06), blurRadius: 8, offset: const Offset(0, 3))],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: const Color(0xFFEAF3FF), borderRadius: BorderRadius.circular(14)),
                  child: Icon(_iconForService(iconKey), color: const Color(0xFF0052CC), size: 24),
                ),
                const SizedBox(height: 6),
                Text(s['name']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                Text(s['subtitle']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 9.5, color: AppTheme.textMuted)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildProfile() {
    final u = widget.api.user;
    return LiquidGlassBackground(
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          children: [
            LiquidGlassCard(
              radius: 22,
              opacity: 0.92,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileManageScreen(api: widget.api))),
              child: Row(
                children: [
                  buildUserAvatar(u?.photoUrl, radius: 32),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(u?.name ?? 'ChaloGo यात्री', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                        Text(u?.phone ?? '', style: const TextStyle(fontSize: 12.5, color: AppTheme.textMuted)),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(Icons.star_rounded, color: Color(0xFFFFB000), size: 17),
                            Text(' ${(u?.ratingAvg ?? 5.0).toStringAsFixed(1)} Rating', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.edit_rounded, color: Color(0xFF0052CC)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            LiquidGlassCard(
              radius: 22,
              opacity: 0.92,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Column(
                children: [
                  _pTile(Icons.help_outline_rounded, 'Help & Support', () => Navigator.push(context, MaterialPageRoute(builder: (_) => HelpSafetyScreen(api: widget.api)))),
                  _pTile(Icons.account_balance_wallet_outlined, 'Payment & Wallet', () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalletScreen(api: widget.api)))),
                  _pTile(Icons.shield_outlined, 'Safety & SOS', () => Navigator.push(context, MaterialPageRoute(builder: (_) => HelpSafetyScreen(api: widget.api)))),
                  _pTile(Icons.card_giftcard_rounded, 'Refer & Earn', () {
                    final code = 'CG${(u?.id ?? '1234').replaceAll('-', '').substring(0, 5).toUpperCase()}';
                    Clipboard.setData(ClipboardData(text: code));
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('आपका रेफरल कोड कॉपी हो गया: $code')));
                  }),
                  _pTile(Icons.emoji_events_outlined, 'My Rewards', () {
                    showDialog<void>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('My Rewards'),
                        content: const Text('हर सफल राइड पर रिवार्ड पॉइंट्स और डिस्काउंट कूपन जल्द जुड़ेंगे!'),
                        actions: [ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
                      ),
                    );
                  }),
                  _pTile(Icons.notifications_outlined, 'Notifications', () => Navigator.push(context, MaterialPageRoute(builder: (_) => NotificationsScreen(api: widget.api)))),
                  _pTile(Icons.report_problem_outlined, 'Claims', () => Navigator.push(context, MaterialPageRoute(builder: (_) => HelpSafetyScreen(api: widget.api)))),
                  _pTile(Icons.settings_outlined, 'Settings', () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileManageScreen(api: widget.api)))),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.logout_rounded, color: AppTheme.danger),
                    title: const Text('Sign Out', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppTheme.danger)),
                    onTap: () => widget.api.handleSessionExpired(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pTile(IconData icon, String title, VoidCallback onTap) {
    return ListTile(
      dense: true,
      leading: Icon(icon, color: const Color(0xFF0052CC)),
      title: Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
      trailing: const Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted),
      onTap: onTap,
    );
  }
}
