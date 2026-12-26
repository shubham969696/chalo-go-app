import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../../services/api_service.dart';
import '../../services/notification_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/figma_widgets.dart';

/// Live Incoming Orders & Requests Pool (auto-refreshes every 5s!).
class DriverOrdersPoolScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback onAccepted;

  const DriverOrdersPoolScreen({
    super.key,
    required this.api,
    required this.onAccepted,
  });

  @override
  State<DriverOrdersPoolScreen> createState() => _DriverOrdersPoolScreenState();
}

class _DriverOrdersPoolScreenState extends State<DriverOrdersPoolScreen> {
  List<Map<String, dynamic>> _requests = [];
  bool _loading = true;
  String? _acceptingId;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final dash = await widget.api.fetchDriverDashboard();
      if (!mounted) return;
      setState(() {
        _requests = ((dash['openRequests'] as List?) ?? [])
            .map((e) => (e as Map).cast<String, dynamic>())
            .toList();
      });
    } catch (_) {} finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _accept(Map<String, dynamic> r) async {
    final id = r['id'].toString();
    setState(() => _acceptingId = id);
    try {
      await widget.api.acceptRideRequest(id);
      await NotificationService.playBookingHornAlert(
        title: 'Ride Accepted! 🎉',
        body: '${r['pickupName']} → ${r['dropName']}',
      );
      if (!mounted) return;
      Navigator.pop(context);
      widget.onAccepted();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: AppTheme.danger),
      );
    } finally {
      if (mounted) setState(() => _acceptingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: FigmaTopBar(eyebrow: 'Orders & Requests (Live Pool)', onBack: () => Navigator.pop(context)),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: Color(0xFF0052CC)))
                    : RefreshIndicator(
                        onRefresh: () => _load(),
                        child: _requests.isEmpty
                            ? ListView(
                                padding: const EdgeInsets.all(24),
                                children: [
                                  const SizedBox(height: 60),
                                  LiquidGlassCard(
                                    radius: 22,
                                    opacity: 0.92,
                                    child: const Column(
                                      children: [
                                        Icon(Icons.radar_rounded, size: 54, color: Color(0xFF0052CC)),
                                        SizedBox(height: 12),
                                        Text('No incoming ride requests', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                                        SizedBox(height: 6),
                                        Text(
                                          'Pull to refresh or stay Online. New requests appear here automatically every 5 seconds.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(fontSize: 12.5, color: AppTheme.textMuted),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                                itemCount: _requests.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 10),
                                itemBuilder: (_, i) {
                                  final r = _requests[i];
                                  final id = r['id'].toString();
                                  final km = (r['distanceKm'] as num?)?.toDouble() ?? 0;
                                  final fare = (r['totalAmount'] as num?)?.toDouble() ?? 0;
                                  return LiquidGlassCard(
                                    radius: 20,
                                    opacity: 0.94,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                              decoration: BoxDecoration(color: const Color(0xFFEAF3FF), borderRadius: BorderRadius.circular(10)),
                                              child: Text((r['vehicleType'] ?? 'CAR').toString().toUpperCase(), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF0052CC))),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(child: Text(r['riderName']?.toString() ?? 'Passenger', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5))),
                                            Text('₹${fare.round()}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF16A34A))),
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            const Icon(Icons.trip_origin_rounded, size: 16, color: Color(0xFF0052CC)),
                                            const SizedBox(width: 6),
                                            Expanded(child: Text(r['pickupName']?.toString() ?? '—', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            const Icon(Icons.location_on_rounded, size: 16, color: Color(0xFFE53935)),
                                            const SizedBox(width: 6),
                                            Expanded(child: Text(r['dropName']?.toString() ?? '—', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Text('Distance: ${km.toStringAsFixed(1)} km', style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted, fontWeight: FontWeight.w700)),
                                        const SizedBox(height: 10),
                                        FigmaPrimaryButton(
                                          label: 'Accept Ride  (₹${fare.round()})',
                                          backgroundColor: const Color(0xFF16A34A),
                                          foregroundColor: Colors.white,
                                          loading: _acceptingId == id,
                                          onPressed: () => _accept(r),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Real Driver Withdrawal Requests connected to Admin Panel `💸 निकासी व कमीशन`!
class DriverWithdrawalsScreen extends StatefulWidget {
  final ApiService api;
  final double totalEarnings;

  const DriverWithdrawalsScreen({
    super.key,
    required this.api,
    required this.totalEarnings,
  });

  @override
  State<DriverWithdrawalsScreen> createState() => _DriverWithdrawalsScreenState();
}

class _DriverWithdrawalsScreenState extends State<DriverWithdrawalsScreen> {
  final _amtCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _amtCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await widget.api.fetchWithdrawals();
      if (mounted) setState(() => _items = list);
    } catch (_) {} finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _request() async {
    final amt = double.tryParse(_amtCtrl.text.trim()) ?? 0;
    if (amt < 50) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('न्यूनतम निकासी राशि ₹50 है।')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      await widget.api.requestWithdrawal(amt, note: _noteCtrl.text.trim());
      _amtCtrl.clear();
      _noteCtrl.clear();
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('निकासी अनुरोध Admin को भेज दिया गया! ✅'), backgroundColor: Color(0xFF16A34A)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: AppTheme.danger),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            children: [
              FigmaTopBar(eyebrow: 'Earnings & Withdrawals', onBack: () => Navigator.pop(context)),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: const LinearGradient(colors: [Color(0xFF042B66), Color(0xFF0052CC)]),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Total Completed Earnings', style: TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text('₹${widget.totalEarnings.toStringAsFixed(0)}', style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              LiquidGlassCard(
                radius: 20,
                opacity: 0.94,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Request Payout / Withdrawal', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _amtCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Amount (₹, minimum 50)'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _noteCtrl,
                      decoration: const InputDecoration(labelText: 'UPI ID / Bank Note (optional)'),
                    ),
                    const SizedBox(height: 12),
                    FigmaPrimaryButton(
                      label: 'Submit Withdrawal Request',
                      backgroundColor: const Color(0xFF0052CC),
                      foregroundColor: Colors.white,
                      loading: _submitting,
                      onPressed: _request,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text('Withdrawal History', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
              const SizedBox(height: 8),
              if (_loading)
                const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
              else if (_items.isEmpty)
                LiquidGlassCard(
                  radius: 18,
                  opacity: 0.88,
                  child: const Text('No withdrawal requests yet.', textAlign: TextAlign.center, style: TextStyle(color: AppTheme.textMuted)),
                )
              else
                ..._items.map(
                  (w) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: LiquidGlassCard(
                      radius: 16,
                      opacity: 0.92,
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('₹${((w['amount'] as num?) ?? 0).round()}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                                if ((w['note']?.toString() ?? '').isNotEmpty)
                                  Text(w['note'].toString(), style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                              ],
                            ),
                          ),
                          FigmaPill(
                            label: (w['status'] ?? 'pending').toString().toUpperCase(),
                            background: w['status'] == 'paid' ? const Color(0xFFD8F5E3) : const Color(0xFFFFF3CD),
                            foreground: w['status'] == 'paid' ? const Color(0xFF0C6B37) : const Color(0xFF8A5300),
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
}

/// Live Rate Card fetched straight from Admin Panel `GET /api/fares/config`!
class DriverRateCardScreen extends StatefulWidget {
  final ApiService api;
  const DriverRateCardScreen({super.key, required this.api});

  @override
  State<DriverRateCardScreen> createState() => _DriverRateCardScreenState();
}

class _DriverRateCardScreenState extends State<DriverRateCardScreen> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await widget.api.fetchLiveFareConfig();
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final entries = ApiService.liveRidePerKm.entries.toList();
    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            children: [
              FigmaTopBar(eyebrow: 'Live Rate Card (Admin Synced)', onBack: () => Navigator.pop(context)),
              const SizedBox(height: 12),
              if (_loading)
                const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
              else ...[
                LiquidGlassCard(
                  radius: 20,
                  opacity: 0.94,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Ride Fare Rates', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                      const SizedBox(height: 8),
                      _rcRow('Base Fare', '₹${ApiService.liveRideBaseFare.toStringAsFixed(0)}'),
                      _rcRow('Minimum Fare', '₹${ApiService.liveRideMinFare.toStringAsFixed(0)}'),
                      _rcRow('Platform Commission', '${(ApiService.liveCommissionRate * 100).toStringAsFixed(1)}%'),
                      const Divider(height: 18),
                      ...entries.map((e) => _rcRow(e.key.toUpperCase(), '₹${e.value.toStringAsFixed(1)} / km')),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                LiquidGlassCard(
                  radius: 20,
                  opacity: 0.94,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Parcel Delivery Rates', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                      const SizedBox(height: 8),
                      _rcRow('Base Fare', '₹${ApiService.liveParcelBaseFare.toStringAsFixed(0)}'),
                      _rcRow('Per KM', '₹${ApiService.liveParcelPerKm.toStringAsFixed(1)} / km'),
                      _rcRow('Fragile Add-on', '₹${ApiService.liveParcelFragileAddon.toStringAsFixed(0)}'),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _rcRow(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFF425B7D))),
            Text(v, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0052CC))),
          ],
        ),
      );
}
