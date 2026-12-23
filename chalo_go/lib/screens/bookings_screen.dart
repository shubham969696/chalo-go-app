import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/call_helper.dart';
import '../services/razorpay_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';
import 'chat_screen.dart';
import 'live_map_screen.dart';

/// Exact Figma Bookings screen (`2:194`: `01 / बुकिंग` -> `मेरी बुकिंग`).
/// Fully wired to live Razorpay Checkout + ride/parcel status actions.
class BookingsScreen extends StatefulWidget {
  final ApiService api;
  const BookingsScreen({super.key, required this.api});

  @override
  State<BookingsScreen> createState() => _BookingsScreenState();
}

class _BookingsScreenState extends State<BookingsScreen> {
  List<RideBookingModel> _rides = [];
  List<ParcelModel> _parcels = [];
  bool _loading = true;
  String _filter = 'upcoming';
  late final RazorpayCheckoutService _rzp;

  @override
  void initState() {
    super.initState();
    _rzp = RazorpayCheckoutService(widget.api);
    _load();
  }

  @override
  void dispose() {
    _rzp.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = await widget.api.fetchRideBookings();
      final p = await widget.api.fetchParcels(mine: true);
      setState(() {
        _rides = r;
        _parcels = p;
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _matchesFilter(String status) {
    switch (_filter) {
      case 'active':
        return ['in_progress', 'picked_up', 'in_transit'].contains(status);
      case 'completed':
        return ['completed', 'delivered'].contains(status);
      case 'cancelled':
        return ['cancelled', 'expired'].contains(status);
      default:
        return ['open', 'matched', 'requested', 'accepted', 'payment_pending', 'confirmed', 'pickup_pending'].contains(status);
    }
  }

  Future<void> _pay(String type, String id) async {
    if (widget.api.demoMode) {
      try {
        await widget.api.payBooking(bookingType: type, bookingId: id, method: 'upi');
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('डेमो UPI भुगतान पूरा हुआ!')));
        _load();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
      return;
    }

    await _rzp.startPayment(
      bookingType: type,
      bookingId: id,
      description: type == 'parcel' ? 'ChaloGo पार्सल भुगतान' : 'ChaloGo राइड भुगतान',
      onSuccess: (msg) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: AppTheme.primaryGreen));
        _load();
      },
      onError: (err) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err), backgroundColor: AppTheme.danger));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.api.language);
    final rides = _rides.where((b) => _matchesFilter(b.status)).toList();
    final parcels = _parcels.where((p) => _matchesFilter(p.status)).toList();

    final filters = [
      (key: 'upcoming', label: s.isHi ? 'आने वाली' : 'Upcoming'),
      (key: 'active', label: s.isHi ? 'चल रही' : 'Active'),
      (key: 'completed', label: s.isHi ? 'पूरी' : 'Done'),
      (key: 'cancelled', label: s.isHi ? 'रद्द' : 'Cancelled'),
    ];

    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 86),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FigmaTopBar(
                eyebrow: s.isHi ? '01  /  बुकिंग' : '01  /  Bookings',
                trailing: IconButton(icon: const Icon(Icons.refresh_rounded, color: AppTheme.textDark), onPressed: _load),
              ),
              const SizedBox(height: 12),
              Text(
                s.isHi ? 'मेरी बुकिंग' : 'My Bookings',
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: AppTheme.textDark),
              ),
              const SizedBox(height: 4),
              Text(
                s.isHi ? 'राइड और पार्सल की स्थिति एक जगह।' : 'All ride & parcel statuses in one place.',
                style: const TextStyle(fontSize: 14, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: filters.map((f) {
                    final active = _filter == f.key;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: InkWell(
                        onTap: () => setState(() => _filter = f.key),
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: active ? AppTheme.primaryGreen : AppTheme.softGreen,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            f.label,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: active ? Colors.white : AppTheme.textDark,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: AppTheme.primaryGreen))
                    : (rides.isEmpty && parcels.isEmpty)
                        ? Center(
                            child: FigmaInfoBanner(
                              icon: Icons.format_list_bulleted_rounded,
                              text: s.isHi ? 'इस श्रेणी में अभी कोई बुकिंग नहीं है।' : 'No bookings in this category yet.',
                            ),
                          )
                        : ListView(
                            children: [
                              ...rides.map((b) {
                                final isDriver = widget.api.user?.id == b.driverId;
                                final pendingPay = b.paymentStatus != 'paid' && !isDriver && b.status != 'cancelled';
                                return Container(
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
                                        label: pendingPay ? (s.isHi ? 'भुगतान बाकी' : 'Payment due') : s.statusLabel(b.status),
                                        background: pendingPay ? AppTheme.warningBg : AppTheme.softGreen,
                                        foreground: pendingPay ? AppTheme.warningText : AppTheme.textDark,
                                      ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          Container(
                                            width: 42,
                                            height: 42,
                                            decoration: BoxDecoration(color: AppTheme.softGreen, borderRadius: BorderRadius.circular(12)),
                                            child: const Icon(Icons.directions_car_filled_rounded, size: 20, color: AppTheme.textDark),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text('${s.isHi ? "राइड" : "Ride"} · ₹${b.totalAmount.toStringAsFixed(0)}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                                                Text('${b.pickupName} → ${b.dropName}', style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                                              ],
                                            ),
                                          ),
                                          const Icon(Icons.arrow_forward_rounded, size: 17, color: AppTheme.textMuted),
                                        ],
                                      ),
                                      if (b.startOtp != null)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 8),
                                          child: Text('Start OTP: ${b.startOtp}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppTheme.primaryGreen)),
                                        ),
                                      if (pendingPay || (isDriver && b.status == 'requested') || (b.status != 'cancelled' && b.status != 'completed'))
                                        Padding(
                                          padding: const EdgeInsets.only(top: 10),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.stretch,
                                            children: [
                                              OutlinedButton.icon(
                                                style: OutlinedButton.styleFrom(
                                                  minimumSize: const Size(double.infinity, 42),
                                                ),
                                                onPressed: () {
                                                  final pLat = b.pickupLat ?? 26.8318;
                                                  final pLng = b.pickupLng ?? 80.9191;
                                                  final dLat = b.dropLat ?? 26.9277;
                                                  final dLng = b.dropLng ?? 81.1835;
                                                  Navigator.push(
                                                    context,
                                                    MaterialPageRoute(
                                                      builder: (_) => LiveMapScreen(
                                                        api: widget.api,
                                                        bookingType: 'ride',
                                                        bookingId: b.id,
                                                        pickupName: b.pickupName,
                                                        pickup: LatLng(pLat, pLng),
                                                        dropName: b.dropName,
                                                        drop: LatLng(dLat, dLng),
                                                        isProvider: isDriver,
                                                      ),
                                                    ),
                                                  );
                                                },
                                                icon: const Icon(Icons.navigation_rounded, size: 16),
                                                label: Text(s.isHi ? 'लाइव मैप पर ट्रैक करें' : 'Track on Live Map'),
                                              ),
                                              const SizedBox(height: 8),
                                              // In-App Chat + Dual Call Buttons
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: OutlinedButton.icon(
                                                      onPressed: () => Navigator.push(
                                                        context,
                                                        MaterialPageRoute(
                                                          builder: (_) => ChatScreen(
                                                            api: widget.api,
                                                            bookingType: 'ride',
                                                            bookingId: b.id,
                                                            otherName: isDriver ? b.riderName : b.driverName,
                                                            otherPhone: isDriver ? b.riderPhone : b.driverPhone,
                                                            routeSummary: '${b.pickupName} → ${b.dropName}',
                                                          ),
                                                        ),
                                                      ),
                                                      icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16, color: Color(0xFF006BD6)),
                                                      label: Text(s.isHi ? 'चैट' : 'Chat', style: const TextStyle(color: Color(0xFF006BD6), fontWeight: FontWeight.w700)),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: OutlinedButton.icon(
                                                      onPressed: () => CallHelper.showCallOptions(
                                                        context,
                                                        bookingId: b.id,
                                                        otherName: isDriver ? b.riderName : b.driverName,
                                                        otherPhone: isDriver ? b.riderPhone : b.driverPhone,
                                                      ),
                                                      icon: const Icon(Icons.call_rounded, size: 16, color: AppTheme.primaryGreen),
                                                      label: Text(s.isHi ? 'कॉल' : 'Call', style: const TextStyle(color: AppTheme.primaryGreen, fontWeight: FontWeight.w700)),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 8),
                                              Row(
                                                children: [
                                              if (pendingPay)
                                                Expanded(
                                                  child: FigmaPrimaryButton(
                                                    label: s.isHi ? 'Razorpay से भुगतान' : 'Pay with Razorpay',
                                                    onPressed: () => _pay('ride', b.id),
                                                  ),
                                                ),
                                              if (isDriver && b.status == 'requested')
                                                Expanded(
                                                  child: FigmaPrimaryButton(
                                                    label: s.isHi ? 'स्वीकार करें' : 'Accept',
                                                    onPressed: () async {
                                                      await widget.api.rideBookingAction(b.id, 'accept');
                                                      _load();
                                                    },
                                                  ),
                                                ),
                                              if (b.status != 'cancelled' && b.status != 'completed') ...[
                                                const SizedBox(width: 8),
                                                TextButton(
                                                  onPressed: () async {
                                                    await widget.api.rideBookingAction(b.id, 'cancel');
                                                    _load();
                                                  },
                                                  child: Text(s.isHi ? 'रद्द' : 'Cancel', style: const TextStyle(color: AppTheme.danger, fontWeight: FontWeight.w700)),
                                                ),
                                              ],
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                );
                              }),
                              ...parcels.map((p) {
                                final pendingPay = p.paymentStatus != 'paid' && widget.api.user?.id == p.senderId;
                                return Container(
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
                                        label: p.status == 'open' ? (s.isHi ? 'मैच खोज रहे हैं' : 'Finding match') : s.statusLabel(p.status),
                                        background: AppTheme.warningBg,
                                        foreground: AppTheme.warningText,
                                      ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          Container(
                                            width: 42,
                                            height: 42,
                                            decoration: BoxDecoration(color: AppTheme.softGreen, borderRadius: BorderRadius.circular(12)),
                                            child: const Icon(Icons.inventory_2_outlined, size: 20, color: AppTheme.textDark),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text('${s.isHi ? "पार्सल" : "Parcel"} · ₹${p.totalAmount.toStringAsFixed(0)}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                                                Text('${p.pickupName} → ${p.dropName}', style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                                              ],
                                            ),
                                          ),
                                          const Icon(Icons.arrow_forward_rounded, size: 17, color: AppTheme.textMuted),
                                        ],
                                      ),
                                      if (p.pickupOtp != null || p.deliveryOtp != null)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 8),
                                          child: Text(
                                            'Pickup OTP: ${p.pickupOtp ?? "—"}   ·   Delivery OTP: ${p.deliveryOtp ?? "—"}',
                                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.primaryGreen),
                                          ),
                                        ),
                                      Padding(
                                        padding: const EdgeInsets.only(top: 10),
                                        child: OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            minimumSize: const Size(double.infinity, 42),
                                          ),
                                          onPressed: () {
                                            final pLat = p.pickupLat ?? 26.8780;
                                            final pLng = p.pickupLng ?? 81.0315;
                                            final dLat = p.dropLat ?? 26.9277;
                                            final dLng = p.dropLng ?? 81.1835;
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) => LiveMapScreen(
                                                  api: widget.api,
                                                  bookingType: 'parcel',
                                                  bookingId: p.id,
                                                  pickupName: p.pickupName,
                                                  pickup: LatLng(pLat, pLng),
                                                  dropName: p.dropName,
                                                  drop: LatLng(dLat, dLng),
                                                  isProvider: widget.api.user?.id == p.carrierId,
                                                ),
                                              ),
                                            );
                                          },
                                          icon: const Icon(Icons.navigation_rounded, size: 16),
                                          label: Text(s.isHi ? 'पार्सल लाइव ट्रैक करें' : 'Track Parcel Live'),
                                        ),
                                      ),
                                      if (p.carrierId != null && p.carrierId!.isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 8),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: OutlinedButton.icon(
                                                  onPressed: () {
                                                    final isCarrier = widget.api.user?.id == p.carrierId;
                                                    Navigator.push(
                                                      context,
                                                      MaterialPageRoute(
                                                        builder: (_) => ChatScreen(
                                                          api: widget.api,
                                                          bookingType: 'parcel',
                                                          bookingId: p.id,
                                                          otherName: isCarrier ? (p.senderName ?? 'Sender') : (p.carrierName ?? 'Carrier'),
                                                          otherPhone: isCarrier ? p.senderPhone : p.carrierPhone,
                                                          routeSummary: '${p.pickupName} → ${p.dropName}',
                                                        ),
                                                      ),
                                                    );
                                                  },
                                                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16, color: Color(0xFF006BD6)),
                                                  label: Text(s.isHi ? 'चैट' : 'Chat', style: const TextStyle(color: Color(0xFF006BD6), fontWeight: FontWeight.w700)),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: OutlinedButton.icon(
                                                  onPressed: () {
                                                    final isCarrier = widget.api.user?.id == p.carrierId;
                                                    CallHelper.showCallOptions(
                                                      context,
                                                      bookingId: p.id,
                                                      otherName: isCarrier ? (p.senderName ?? 'Sender') : (p.carrierName ?? 'Carrier'),
                                                      otherPhone: isCarrier ? p.senderPhone : p.carrierPhone,
                                                    );
                                                  },
                                                  icon: const Icon(Icons.call_rounded, size: 16, color: AppTheme.primaryGreen),
                                                  label: Text(s.isHi ? 'कॉल' : 'Call', style: const TextStyle(color: AppTheme.primaryGreen, fontWeight: FontWeight.w700)),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      if (pendingPay)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 8),
                                          child: FigmaPrimaryButton(
                                            label: s.isHi ? 'पार्सल भुगतान करें' : 'Pay Parcel',
                                            onPressed: () => _pay('parcel', p.id),
                                          ),
                                        ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}
