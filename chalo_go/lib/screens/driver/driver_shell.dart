import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import '../../services/api_service.dart';
import '../../services/call_service.dart';
import '../../services/location_service.dart';
import '../../services/notification_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/figma_widgets.dart';
import '../bookings_screen.dart';
import '../help_safety_screen.dart';
import '../kyc_documents_screen.dart';
import '../notifications_screen.dart';
import '../profile_manage_screen.dart';
import '../wallet_screen.dart';
import 'driver_id_card_screen.dart';
import 'driver_verification_screen.dart';

/// Complete ChaloGo Driver Partner Dashboard Shell:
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
  Map<String, dynamic> _profile = {};
  Map<String, dynamic> _metrics = {};
  Map<String, dynamic>? _activeRide;
  List<Map<String, dynamic>> _openRequests = [];
  bool _isOnline = false;
  bool _loading = true;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    NotificationService.init(widget.api);
    CallService.startIncomingListener(() => context, widget.api);
    _load();
    _refreshTimer = Timer.periodic(const Duration(seconds: 12), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    NotificationService.stop();
    CallService.stop();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final dash = await widget.api.fetchDriverDashboard();
      if (!mounted) return;
      setState(() {
        _profile = (dash['profile'] as Map?)?.cast<String, dynamic>() ?? {};
        _metrics = (dash['metrics'] as Map?)?.cast<String, dynamic>() ?? {};
        _activeRide = (dash['activeRide'] as Map?)?.cast<String, dynamic>();
        _openRequests = ((dash['openRequests'] as List?) ?? [])
            .map((e) => (e as Map).cast<String, dynamic>())
            .toList();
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
    }
    try {
      await widget.api.setDriverOnline(isOnline: val, lat: lat, lng: lng);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(val ? 'आप अब ONLINE हैं! नई राइड रिक्वेस्ट आएँगी। 🟢' : 'आप अब OFFLINE हैं।'),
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

  Widget _avatar(double radius) {
    final photo = _profile['photoUrl']?.toString() ?? widget.api.user?.photoUrl;
    ImageProvider? img;
    if (photo != null && photo.startsWith('data:image')) {
      try {
        img = MemoryImage(base64Decode(photo.split(',').last));
      } catch (_) {}
    } else if (photo != null && photo.startsWith('http')) {
      img = NetworkImage(photo);
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFFEAF3FF),
      backgroundImage: img,
      child: img == null ? Icon(Icons.person_rounded, size: radius, color: const Color(0xFF0052CC)) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _buildHome(),
      _buildActiveRideTab(),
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
          BottomNavigationBarItem(icon: Icon(Icons.navigation_rounded), label: 'Active Ride'),
          BottomNavigationBarItem(icon: Icon(Icons.history_rounded), label: 'My Rides'),
          BottomNavigationBarItem(icon: Icon(Icons.person_rounded), label: 'Profile'),
        ],
      ),
    );
  }

  Widget _buildHome() {
    final name = (_profile['name']?.toString().isNotEmpty == true
            ? _profile['name'].toString()
            : widget.api.user?.name ?? 'Partner')
        .split(' ')
        .first;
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
                    // Top Bar: Photo + Time-Based Greeting + Online/Offline Switch
                    Row(
                      children: [
                        _avatar(24),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_greeting()} $name Ji!',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900, color: Color(0xFF0B254B)),
                              ),
                              Text(
                                _isOnline ? '🟢 Online — राइड लेने के लिए तैयार' : '⚪ Offline',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: _isOnline ? const Color(0xFF16A34A) : AppTheme.textMuted,
                                ),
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
                    const SizedBox(height: 14),

                    // Total Earnings Card
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        gradient: const LinearGradient(
                          colors: [Color(0xFF042B66), Color(0xFF0052CC), Color(0xFF0099FF)],
                        ),
                        boxShadow: [
                          BoxShadow(color: const Color(0xFF0047B3).withValues(alpha: 0.28), blurRadius: 18, offset: const Offset(0, 7)),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Total Earnings', style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          Text(
                            '₹${totalEarnings.toStringAsFixed(0)}',
                            style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              _MetricPill(label: 'Today Rides', value: '$todayRides'),
                              const SizedBox(width: 8),
                              _MetricPill(label: 'Cancelled', value: '$todayCancelled'),
                              const SizedBox(width: 8),
                              _MetricPill(label: 'Distance', value: '${todayKm.toStringAsFixed(1)} km'),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    if (_activeRide != null) ...[
                      LiquidGlassCard(
                        radius: 20,
                        opacity: 0.92,
                        borderColor: const Color(0xFF16A34A),
                        onTap: () => setState(() => _index = 1),
                        child: Row(
                          children: [
                            const Icon(Icons.navigation_rounded, color: Color(0xFF16A34A), size: 28),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('सक्रिय राइड (Active Ride)', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF16A34A))),
                                  Text('${_activeRide!['pickupName']} → ${_activeRide!['dropName']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    const Text('Orders & Requests', style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                    const SizedBox(height: 8),
                    if (!_isOnline)
                      LiquidGlassCard(
                        radius: 18,
                        opacity: 0.84,
                        child: const Text(
                          'नई राइड रिक्वेस्ट पाने के लिए ऊपर से ONLINE स्विच चालू करें।',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.textMuted),
                        ),
                      )
                    else if (_openRequests.isEmpty)
                      LiquidGlassCard(
                        radius: 18,
                        opacity: 0.84,
                        child: const Text(
                          'अभी कोई नई राइड रिक्वेस्ट नहीं है। जैसे ही कोई बुक करेगा, यहाँ और नोटिफिकेशन में तुरंत दिखेगा।',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
                        ),
                      )
                    else
                      ..._openRequests.map(
                        (r) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: LiquidGlassCard(
                            radius: 18,
                            opacity: 0.92,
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
                                const SizedBox(height: 6),
                                Text('${r['pickupName']} → ${r['dropName']}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                                const SizedBox(height: 10),
                                FigmaPrimaryButton(
                                  label: 'स्वीकार करें (Accept Ride)',
                                  backgroundColor: const Color(0xFF16A34A),
                                  foregroundColor: Colors.white,
                                  onPressed: () async {
                                    try {
                                      await widget.api.acceptRideRequest(r['id'].toString());
                                      await NotificationService.playBookingHornAlert(
                                        title: 'राइड स्वीकार हो गई! 🎉',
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
    if (_activeRide == null) {
      return LiquidGlassBackground(
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: LiquidGlassCard(
                radius: 24,
                opacity: 0.90,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.directions_car_outlined, size: 54, color: Color(0xFF0052CC)),
                    const SizedBox(height: 12),
                    const Text(
                      'अभी कोई सक्रिय राइड नहीं है',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF0B254B)),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'जब आप किसी राइड अनुरोध को स्वीकार करेंगे, तो वह यहाँ लाइव दिखेगी।',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
                    ),
                    const SizedBox(height: 14),
                    FigmaPrimaryButton(
                      label: 'Home पर जाएँ',
                      backgroundColor: const Color(0xFF0052CC),
                      foregroundColor: Colors.white,
                      onPressed: () => setState(() => _index = 0),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    return BookingsScreen(api: widget.api);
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
                const Text('Welcome Back', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                const Spacer(),
                FigmaPill(
                  label: _isOnline ? '● ONLINE' : '● OFFLINE',
                  background: _isOnline ? const Color(0xFFD8F5E3) : const Color(0xFFE5E7EB),
                  foreground: _isOnline ? const Color(0xFF0C6B37) : Colors.black54,
                ),
              ],
            ),
            const SizedBox(height: 12),
            LiquidGlassCard(
              radius: 22,
              opacity: 0.92,
              child: Row(
                children: [
                  _avatar(34),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                        Text(phone, style: const TextStyle(fontSize: 12.5, color: AppTheme.textMuted)),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: verified ? const Color(0xFFD8F5E3) : const Color(0xFFFFF3CD),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                verified ? 'Verified Partner ✓' : 'Verification Pending',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w900,
                                  color: verified ? const Color(0xFF0C6B37) : const Color(0xFF8A5300),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(Icons.star_rounded, color: Color(0xFFFFB000), size: 17),
                            Text(' ${rating.toStringAsFixed(1)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _SectionCard(
              title: 'Account & Verification',
              items: [
                _MenuItem(Icons.person_outline_rounded, 'Profile Info', () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileManageScreen(api: widget.api)))),
                _MenuItem(Icons.badge_rounded, 'ChaloGo ID Card', () => Navigator.push(context, MaterialPageRoute(builder: (_) => DriverIdCardScreen(profile: _profile)))),
                _MenuItem(
                  Icons.description_outlined,
                  'Documents & Vehicle',
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DriverVerificationScreen(
                        api: widget.api,
                        onOpenDashboard: () => Navigator.pop(context),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: 'Finance & Earnings',
              items: [
                _MenuItem(Icons.account_balance_wallet_outlined, 'Earnings & Payments', () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalletScreen(api: widget.api)))),
                _MenuItem(Icons.emoji_events_outlined, 'Incentives', () => _showInfo('Incentives', 'जल्द ही Admin द्वारा निर्धारित दैनिक बोनस व टारगेट यहाँ दिखेंगे।')),
                _MenuItem(Icons.report_problem_outlined, 'Claims', () => Navigator.push(context, MaterialPageRoute(builder: (_) => HelpSafetyScreen(api: widget.api)))),
                _MenuItem(Icons.receipt_long_outlined, 'Rate Card', () => _showInfo('Rate Card', 'वर्तमान बेस किराया: ₹${ApiService.liveRideBaseFare.round()} | कमीशन: ${(ApiService.liveCommissionRate * 100).round()}%')),
                _MenuItem(Icons.card_giftcard_rounded, 'Refer & Earn', () => _showInfo('Refer & Earn', 'आपका रेफरल कोड: ${_profile['referralCode'] ?? '—'}\nदोस्तों को शेयर करें और बोनस पाएँ!')),
              ],
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: 'Preferences',
              items: [
                _MenuItem(Icons.notifications_outlined, 'Notifications', () => Navigator.push(context, MaterialPageRoute(builder: (_) => NotificationsScreen(api: widget.api)))),
                _MenuItem(Icons.verified_user_outlined, 'KYC Documents', () => Navigator.push(context, MaterialPageRoute(builder: (_) => KycDocumentsScreen(api: widget.api)))),
                _MenuItem(Icons.support_agent_rounded, 'Support & Help', () => Navigator.push(context, MaterialPageRoute(builder: (_) => HelpSafetyScreen(api: widget.api)))),
                _MenuItem(Icons.swap_horiz_rounded, 'Switch to Customer Mode', widget.onSwitchToCustomer),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showInfo(String title, String body) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
        content: Text(body),
        actions: [ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('ठीक है'))],
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  final String label;
  final String value;
  const _MetricPill({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(value, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900)),
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 10.5, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _MenuItem {
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  _MenuItem(this.icon, this.title, this.onTap);
}

class _SectionCard extends StatelessWidget {
  final String title;
  final List<_MenuItem> items;
  const _SectionCard({required this.title, required this.items});

  @override
  Widget build(BuildContext context) {
    return LiquidGlassCard(
      radius: 20,
      opacity: 0.90,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: Color(0xFF0052CC))),
          const SizedBox(height: 6),
          ...items.map(
            (m) => ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(m.icon, color: const Color(0xFF0B254B), size: 22),
              title: Text(m.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              trailing: const Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted),
              onTap: m.onTap,
            ),
          ),
        ],
      ),
    );
  }
}
