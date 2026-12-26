import 'dart:async';
import 'dart:convert';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../services/call_service.dart';
import '../../services/location_service.dart';
import '../../services/notification_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/figma_widgets.dart';
import '../../widgets/ride_popups.dart';
import '../bookings_screen.dart';
import '../help_safety_screen.dart';
import '../kyc_documents_screen.dart';
import '../notifications_screen.dart';
import '../profile_manage_screen.dart';
import '../wallet_screen.dart';
import 'driver_extras.dart';
import 'driver_id_card_screen.dart';
import 'driver_verification_screen.dart';

/// Complete ChaloGo Driver Partner Dashboard Shell (reference layout in ChaloGo blue/white/orange theme):
/// Bottom Nav: Home | Active Ride | My Rides | Profile
class DriverShell extends StatefulWidget {
  final ApiService api;
  final VoidCallback onSwitchToCustomer;

  const DriverShell({
    super.key,
    required this.api,
    required this.onSwitchToCustomer,
  });

  @override
  State<DriverShell> createState() => _DriverShellState();
}

class _DriverShellState extends State<DriverShell> {
  int _index = 0;
  int _myRidesFilter = 0; // 0 = Completed, 1 = Cancelled
  bool _hasLocationPerm = true;
  bool _isOnline = false;
  bool _loading = true;

  Map<String, dynamic> _profile = {};
  Map<String, dynamic> _metrics = {};
  Map<String, dynamic>? _activeRide;
  List<Map<String, dynamic>> _openRequests = [];
  List<RideBookingModel> _driverHistory = [];
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    NotificationService.init(widget.api);
    CallService.startIncomingListener(() => context, widget.api);
    _checkLocationPerm();
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showAdminPromoPopupIfAvailable(context, widget.api, role: 'driver');
    });
    _refreshTimer = Timer.periodic(const Duration(seconds: 12), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    NotificationService.stop();
    CallService.stop();
    super.dispose();
  }

  Future<void> _checkLocationPerm() async {
    try {
      final perm = await Geolocator.checkPermission();
      final ok = perm == LocationPermission.whileInUse || perm == LocationPermission.always;
      if (mounted) setState(() => _hasLocationPerm = ok);
    } catch (_) {}
  }

  Future<void> _grantLocation() async {
    final ok = await LocationService.ensurePermission();
    if (mounted) setState(() => _hasLocationPerm = ok);
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final dash = await widget.api.fetchDriverDashboard();
      final bookings = await widget.api.fetchRideBookings().catchError((_) => <RideBookingModel>[]);
      if (!mounted) return;
      final myId = widget.api.user?.id ?? '';
      setState(() {
        _profile = (dash['profile'] as Map?)?.cast<String, dynamic>() ?? {};
        _metrics = (dash['metrics'] as Map?)?.cast<String, dynamic>() ?? {};
        _activeRide = (dash['activeRide'] as Map?)?.cast<String, dynamic>();
        _openRequests = ((dash['openRequests'] as List?) ?? [])
            .map((e) => (e as Map).cast<String, dynamic>())
            .toList();
        _driverHistory = bookings.where((b) => b.driverId == myId).toList();
        _isOnline = _profile['isOnline'] == true;
      });
    } catch (_) {} finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleOnline(bool val) async {
    setState(() => _isOnline = val);
    double? lat;
    double? lng;
    if (val) {
      final pos = await LocationService.getCurrentPosition();
      lat = pos?.latitude;
      lng = pos?.longitude;
      if (pos != null && mounted) setState(() => _hasLocationPerm = true);
    }
    try {
      await widget.api.setDriverOnline(isOnline: val, lat: lat, lng: lng);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(val ? 'You are now ONLINE! Ready for rides. 🟢' : 'You are now OFFLINE.'),
          backgroundColor: val ? const Color(0xFF16A34A) : Colors.blueGrey,
        ),
      );
    } catch (_) {}
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good Morning';
    if (h < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  Widget _avatar(double size, {bool roundedSquare = false}) {
    final photo = _profile['photoUrl']?.toString() ?? widget.api.user?.photoUrl;
    ImageProvider? img;
    if (photo != null && photo.startsWith('data:image')) {
      try {
        img = MemoryImage(base64Decode(photo.split(',').last));
      } catch (_) {}
    } else if (photo != null && photo.startsWith('http')) {
      img = NetworkImage(photo);
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFFEAF3FF),
        borderRadius: BorderRadius.circular(roundedSquare ? 16 : size / 2),
        border: Border.all(color: Colors.white, width: 2),
        image: img != null ? DecorationImage(image: img, fit: BoxFit.cover) : null,
      ),
      child: img == null ? Icon(Icons.person_rounded, size: size * 0.52, color: const Color(0xFF0052CC)) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _buildHome(),
      _buildActiveRideTab(),
      _buildMyRidesTab(),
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
          BottomNavigationBarItem(icon: Icon(Icons.directions_car_filled_rounded), label: 'Active Ride'),
          BottomNavigationBarItem(icon: Icon(Icons.receipt_long_rounded), label: 'My Ride'),
          BottomNavigationBarItem(icon: Icon(Icons.person_rounded), label: 'Profile'),
        ],
      ),
    );
  }

  Widget _buildHome() {
    final fullName = _profile['name']?.toString().isNotEmpty == true
        ? _profile['name'].toString()
        : (widget.api.user?.name ?? 'Partner');
    final totalEarnings = (_metrics['totalEarnings'] as num?)?.toDouble() ?? 0;
    final todayRides = (_metrics['todayRides'] as num?)?.toInt() ?? 0;
    final todayCancelled = (_metrics['todayCancelled'] as num?)?.toInt() ?? 0;
    final todayKm = (_metrics['todayDistanceKm'] as num?)?.toDouble() ?? 0;

    return LiquidGlassBackground(
      child: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: Color(0xFF0052CC)))
            : RefreshIndicator(
                onRefresh: () => _load(),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [
                    // Top Bar: Photo + Greeting + Online/Offline Switch
                    Row(
                      children: [
                        _avatar(48),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _greeting(),
                                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Color(0xFF0052CC)),
                              ),
                              Text(
                                fullName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF0B254B)),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: _isOnline,
                          activeThumbColor: const Color(0xFF16A34A),
                          onChanged: _toggleOnline,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Live Online / Offline Status Bar right below the header!
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 240),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: _isOnline ? const Color(0xFFE6F9EE) : const Color(0xFFFFECEB),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _isOnline ? const Color(0xFF16A34A) : const Color(0xFFE53935),
                          width: 1.3,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _isOnline ? const Color(0xFF16A34A) : const Color(0xFFE53935),
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              _isOnline
                                  ? 'ONLINE — Ready to receive incoming ride requests'
                                  : 'OFFLINE — Turn Online switch ON to receive rides',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w900,
                                color: _isOnline ? const Color(0xFF0C6B37) : const Color(0xFFB71C1C),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Location Permission Warning Card (matches reference!)
                    if (!_hasLocationPerm) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF8E1),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0xFFFFD54F), width: 1.4),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.warning_amber_rounded, color: Color(0xFFE65100), size: 22),
                                SizedBox(width: 8),
                                Text('Location Permission Required', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, color: Color(0xFFE65100))),
                              ],
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Without location permission, you will NOT receive any rides (Location access ke bina rides nahi aayengi).',
                              style: TextStyle(fontSize: 11.8, color: Color(0xFF6D4C00)),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: _grantLocation,
                                icon: const Icon(Icons.verified_user_rounded, size: 17),
                                label: const Text('GRANT LOCATION PERMISSION', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFFF9800),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // 2x2 Colored Left-Accent Metric Grid (reference layout in light ChaloGo glass!)
                    Row(
                      children: [
                        Expanded(
                          child: _AccentStatCard(
                            accent: const Color(0xFF16A34A),
                            icon: Icons.payments_outlined,
                            value: '₹${totalEarnings.toStringAsFixed(0)}',
                            label: 'TODAY EARNING',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _AccentStatCard(
                            accent: const Color(0xFF0052CC),
                            icon: Icons.directions_car_filled_outlined,
                            value: '$todayRides',
                            label: 'TODAY RIDE',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _AccentStatCard(
                            accent: const Color(0xFFE53935),
                            icon: Icons.cancel_outlined,
                            value: '$todayCancelled',
                            label: 'TODAY CANCEL',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _AccentStatCard(
                            accent: const Color(0xFFFF9800),
                            icon: Icons.near_me_outlined,
                            value: '${todayKm.toStringAsFixed(1)} km',
                            label: 'TODAY DISTANCE',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Orders & Requests Pool Card (taps open live auto-refreshing Orders Pool!)
                    LiquidGlassCard(
                      radius: 20,
                      opacity: 0.94,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => DriverOrdersPoolScreen(
                            api: widget.api,
                            onAccepted: () {
                              _load();
                              setState(() => _index = 1);
                            },
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(colors: [Color(0xFF0052CC), Color(0xFF0099FF)]),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(Icons.two_wheeler_rounded, color: Colors.white, size: 26),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Text('Orders & Requests', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                                    if (_openRequests.isNotEmpty) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(color: const Color(0xFFFF6B00), borderRadius: BorderRadius.circular(10)),
                                        child: Text('${_openRequests.length}', style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w900)),
                                      ),
                                    ],
                                  ],
                                ),
                                const Text('Tap to view live incoming order pool', style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, color: Color(0xFF0052CC)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    if (_activeRide != null) ...[
                      LiquidGlassCard(
                        radius: 18,
                        opacity: 0.94,
                        borderColor: const Color(0xFF16A34A),
                        onTap: () => setState(() => _index = 1),
                        child: Row(
                          children: [
                            const Icon(Icons.navigation_rounded, color: Color(0xFF16A34A), size: 26),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Ongoing Active Ride', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF16A34A))),
                                  Text('${_activeRide!['pickupName']} → ${_activeRide!['dropName']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],

                    if (_isOnline && _openRequests.isNotEmpty)
                      ..._openRequests.map(
                        (r) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: LiquidGlassCard(
                            radius: 18,
                            opacity: 0.94,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text('${r['riderName']} • ${(r['vehicleType'] ?? '').toString().toUpperCase()}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5)),
                                    Text('₹${((r['totalAmount'] as num?) ?? 0).round()}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF16A34A))),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Text('${r['pickupName']} → ${r['dropName']}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                                const SizedBox(height: 10),
                                FigmaPrimaryButton(
                                  label: 'Accept Ride',
                                  backgroundColor: const Color(0xFF16A34A),
                                  foregroundColor: Colors.white,
                                  onPressed: () async {
                                    try {
                                      await widget.api.acceptRideRequest(r['id'].toString());
                                      await NotificationService.playBookingHornAlert(
                                        title: 'Ride Accepted! 🎉',
                                        body: '${r['pickupName']} → ${r['dropName']}',
                                      );
                                      _load();
                                      if (mounted) setState(() => _index = 1);
                                    } catch (e) {
                                      if (!mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: AppTheme.danger),
                                      );
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildActiveRideTab() {
    if (_activeRide != null) {
      return BookingsScreen(api: widget.api);
    }
    return LiquidGlassBackground(
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Ongoing Ride', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                  ),
                  IconButton(
                    style: IconButton.styleFrom(backgroundColor: Colors.white),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HelpSafetyScreen(api: widget.api))),
                    icon: const Icon(Icons.help_outline_rounded, color: Color(0xFF0052CC)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 112,
                        height: 112,
                        decoration: BoxDecoration(color: const Color(0xFFEAF3FF), shape: BoxShape.circle),
                        child: const Icon(Icons.no_crash_outlined, size: 58, color: Color(0xFF0052CC)),
                      ),
                      const SizedBox(height: 18),
                      const Text('No Active Ride Found.', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                      const SizedBox(height: 8),
                      const Text(
                        'You do not have any ongoing rides at the moment. Please go back to the dashboard to accept new ride requests.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: AppTheme.textMuted, height: 1.4),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton(
                        onPressed: () => setState(() => _index = 0),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0052CC),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 13),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        ),
                        child: const Text('Go to Dashboard', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMyRidesTab() {
    return LiquidGlassBackground(
      child: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('My Rides', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
              ),
            ),
            // Completed / Cancelled segmented toggle
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFD6E6FA)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _myRidesFilter = 0),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: _myRidesFilter == 0 ? const Color(0xFF0052CC) : Colors.transparent,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            'Completed',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontWeight: FontWeight.w900, color: _myRidesFilter == 0 ? Colors.white : const Color(0xFF425B7D)),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _myRidesFilter = 1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: _myRidesFilter == 1 ? const Color(0xFFE53935) : Colors.transparent,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            'Cancelled',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontWeight: FontWeight.w900, color: _myRidesFilter == 1 ? Colors.white : const Color(0xFF425B7D)),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Builder(
                builder: (_) {
                  final filtered = _driverHistory
                      .where((b) => _myRidesFilter == 0 ? b.status == 'completed' : b.status == 'cancelled')
                      .toList();
                  if (filtered.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 104,
                              height: 104,
                              decoration: const BoxDecoration(color: Color(0xFFFFECEB), shape: BoxShape.circle),
                              child: const Icon(Icons.two_wheeler_rounded, size: 54, color: Color(0xFFE53935)),
                            ),
                            const SizedBox(height: 14),
                            const Text('No Rides History', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                            const SizedBox(height: 6),
                            Text(
                              _myRidesFilter == 0
                                  ? 'You do not have any completed rides in your log yet.'
                                  : 'You do not have any cancelled rides.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final b = filtered[i];
                      return LiquidGlassCard(
                        radius: 18,
                        opacity: 0.92,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(child: Text(b.riderName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900))),
                                Text('₹${b.providerEarning.round()}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Color(0xFF16A34A))),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text('${b.pickupName} → ${b.dropName}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            Text('Seats: ${b.seatsRequested}  •  ${b.paymentStatus.toUpperCase()}  •  ${b.status.toUpperCase()}', style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfile() {
    final name = _profile['name']?.toString() ?? widget.api.user?.name ?? 'Driver Partner';
    final phone = _profile['phone']?.toString() ?? widget.api.user?.phone ?? '';
    final rating = (_metrics['ratingAvg'] as num?)?.toDouble() ?? 5.0;
    final verified = _profile['verificationStatus'] == 'approved';

    return LiquidGlassBackground(
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Row(
              children: [
                const Text('Welcome back 👋', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                const Spacer(),
                FigmaPill(
                  label: _isOnline ? '● Online' : '● Offline',
                  background: _isOnline ? const Color(0xFFD8F5E3) : const Color(0xFFFFECEB),
                  foreground: _isOnline ? const Color(0xFF0C6B37) : AppTheme.danger,
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Profile Card w/ Rating Box
            LiquidGlassCard(
              radius: 22,
              opacity: 0.94,
              child: Row(
                children: [
                  _avatar(62, roundedSquare: true),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                        Text(phone, style: const TextStyle(fontSize: 12.2, color: AppTheme.textMuted)),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(Icons.check_circle_rounded, size: 15, color: verified ? const Color(0xFF16A34A) : const Color(0xFFFF9800)),
                            const SizedBox(width: 4),
                            Text(
                              verified ? 'Verified Partner' : 'Under Review',
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: verified ? const Color(0xFF16A34A) : const Color(0xFF8A5300)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF6FAFF),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFD6E6FA)),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star_rounded, color: Color(0xFFFFB000), size: 17),
                            const SizedBox(width: 2),
                            Text(rating.toStringAsFixed(1), style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900)),
                          ],
                        ),
                        const Text('Rating', style: TextStyle(fontSize: 10, color: AppTheme.textMuted, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: 'ACCOUNT & VERIFICATION',
              items: [
                _MenuItem(Icons.person_outline_rounded, const Color(0xFF0052CC), 'Profile Info', () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileManageScreen(api: widget.api)))),
                _MenuItem(Icons.credit_card_rounded, const Color(0xFFFF9800), 'ChaloGo ID Card', () => Navigator.push(context, MaterialPageRoute(builder: (_) => DriverIdCardScreen(profile: _profile)))),
                _MenuItem(
                  Icons.description_outlined,
                  const Color(0xFF5E35B1),
                  'Documents',
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => DriverVerificationScreen(api: widget.api, onOpenDashboard: () => Navigator.pop(context))),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: 'FINANCE & EARNINGS',
              items: [
                _MenuItem(Icons.account_balance_wallet_outlined, const Color(0xFF16A34A), 'Earnings', () => Navigator.push(context, MaterialPageRoute(builder: (_) => DriverEarningsBreakdownScreen(api: widget.api)))),
                _MenuItem(Icons.emoji_events_outlined, const Color(0xFFE53935), 'Incentives', () => Navigator.push(context, MaterialPageRoute(builder: (_) => DriverIncentivesScreen(todayRides: (_metrics['todayRides'] as num?)?.toInt() ?? 0, totalCompleted: (_metrics['totalCompleted'] as num?)?.toInt() ?? 0)))),
                _MenuItem(Icons.assignment_late_outlined, const Color(0xFF00897B), 'Claims', () => Navigator.push(context, MaterialPageRoute(builder: (_) => HelpSafetyScreen(api: widget.api)))),
                _MenuItem(Icons.payments_outlined, const Color(0xFF0288D1), 'Payments', () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalletScreen(api: widget.api)))),
                _MenuItem(Icons.history_rounded, const Color(0xFF5E35B1), 'Payment History', () => Navigator.push(context, MaterialPageRoute(builder: (_) => DriverPaymentHistoryScreen(api: widget.api)))),
                _MenuItem(Icons.list_alt_rounded, const Color(0xFFFF7A00), 'Rate Card', () => Navigator.push(context, MaterialPageRoute(builder: (_) => DriverRateCardScreen(api: widget.api)))),
                _MenuItem(Icons.card_giftcard_rounded, const Color(0xFF0052CC), 'Refer & Earn', () => Navigator.push(context, MaterialPageRoute(builder: (_) => DriverReferScreen(referralCode: _profile['referralCode']?.toString() ?? '')))),
              ],
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: 'PREFERENCES',
              items: [
                _MenuItem(Icons.notifications_outlined, const Color(0xFF0052CC), 'Notifications', () => Navigator.push(context, MaterialPageRoute(builder: (_) => NotificationsScreen(api: widget.api)))),
                _MenuItem(Icons.settings_outlined, const Color(0xFF0B254B), 'Settings', () => Navigator.push(context, MaterialPageRoute(builder: (_) => DriverSettingsScreen(api: widget.api)))),
                _MenuItem(Icons.verified_user_outlined, const Color(0xFF16A34A), 'KYC Documents', () => Navigator.push(context, MaterialPageRoute(builder: (_) => KycDocumentsScreen(api: widget.api)))),
                _MenuItem(Icons.support_agent_rounded, const Color(0xFFFF7A00), 'Support', () => Navigator.push(context, MaterialPageRoute(builder: (_) => HelpSafetyScreen(api: widget.api)))),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton.icon(
                onPressed: _confirmSignOut,
                icon: const Icon(Icons.logout_rounded, color: AppTheme.danger),
                label: const Text('Sign Out', style: TextStyle(color: AppTheme.danger, fontSize: 15.5, fontWeight: FontWeight.w900)),
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFFF3C6C6), width: 1.4),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmSignOut() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Sign Out?', style: TextStyle(fontWeight: FontWeight.w900)),
        content: const Text('क्या आप अपने Driver Partner खाते से बाहर निकलना (Sign Out) चाहते हैं?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('नहीं')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.api.handleSessionExpired();
    }
  }
}

class _AccentStatCard extends StatelessWidget {
  final Color accent;
  final IconData icon;
  final String value;
  final String label;

  const _AccentStatCard({
    required this.accent,
    required this.icon,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border(left: BorderSide(color: accent, width: 4.5)),
        boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.10), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: accent, size: 22),
          const SizedBox(height: 8),
          Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: accent)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 10.2, fontWeight: FontWeight.w800, color: Color(0xFF5A6D85), letterSpacing: 0.4)),
        ],
      ),
    );
  }
}

class _MenuItem {
  final IconData icon;
  final Color color;
  final String title;
  final VoidCallback onTap;
  _MenuItem(this.icon, this.color, this.title, this.onTap);
}

class _SectionCard extends StatelessWidget {
  final String title;
  final List<_MenuItem> items;
  const _SectionCard({required this.title, required this.items});

  @override
  Widget build(BuildContext context) {
    return LiquidGlassCard(
      radius: 20,
      opacity: 0.94,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, letterSpacing: 0.8, color: Color(0xFF5A6D85))),
          const SizedBox(height: 4),
          ...items.map(
            (m) => ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: m.color.withValues(alpha: 0.13), shape: BoxShape.circle),
                child: Icon(m.icon, color: m.color, size: 18),
              ),
              title: Text(m.title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Color(0xFF0B254B))),
              trailing: const Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted),
              onTap: m.onTap,
            ),
          ),
        ],
      ),
    );
  }
}
