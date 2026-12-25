import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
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

/// Full Liquid Glass Bookings screen with Cash on Payment, Direct Driver UPI/QR & Razorpay checkout.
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
      if (!mounted) return;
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

  bool _isSettledOrCash(String paymentStatus) {
    return paymentStatus == 'paid' || paymentStatus == 'cash_on_ride' || paymentStatus == 'cash_on_delivery';
  }

  Future<void> _showPaymentOptions(String type, String id, double amount, AppStrings s) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFE6F4FF), Color(0xFFF6FAFF), Color(0xFFFFF5E8)],
          ),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(width: 44, height: 4, decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(4))),
            ),
            const SizedBox(height: 14),
            Text(
              'भुगतान विकल्प चुनें · ₹${amount.toStringAsFixed(0)}',
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: AppTheme.textDark),
            ),
            const SizedBox(height: 4),
            const Text(
              'सीधे ड्राइवर को Cash, UPI/QR से या ऑनलाइन पेमेंट करें।',
              style: TextStyle(fontSize: 12.5, color: AppTheme.textMuted),
            ),
            const SizedBox(height: 16),

            // 1. Direct Driver UPI / QR Code
            LiquidGlassCard(
              radius: 18,
              opacity: 0.88,
              padding: const EdgeInsets.all(14),
              onTap: () {
                Navigator.pop(ctx);
                _openDriverQrSheet(type, id, amount);
              },
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFF005BEA), Color(0xFF00B4FF)]),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ड्राइवर के UPI / QR से सीधे पे', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                        Text('सीधे ड्राइवर के अपने बैंक/QR पर भुगतान', style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Color(0xFF006BD6)),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // 2. Cash on Payment (Ride / Delivery)
            LiquidGlassCard(
              radius: 18,
              opacity: 0.88,
              padding: const EdgeInsets.all(14),
              onTap: () {
                Navigator.pop(ctx);
                _chooseCash(type, id);
              },
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFF1F9D55), Color(0xFF42C577)]),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(Icons.payments_rounded, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          type == 'ride' ? 'कैश ऑन पेमेंट (Cash on Ride)' : 'कैश ऑन डिलीवरी (Cash)',
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                        ),
                        const Text('यात्रा/डिलीवरी पर सीधे नकद भुगतान करें', style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: AppTheme.emerald),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // 3. Razorpay Online Payment
            LiquidGlassCard(
              radius: 18,
              opacity: 0.88,
              padding: const EdgeInsets.all(14),
              onTap: () {
                Navigator.pop(ctx);
                _payRazorpay(type, id);
              },
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFFFF7A00), Color(0xFFFFB020)]),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(Icons.credit_card_rounded, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ऑनलाइन भुगतान (UPI / कार्ड)', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                        Text('सुरक्षित Razorpay पेमेंट गेटवे', style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Color(0xFFFF7A00)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _chooseCash(String type, String id) async {
    try {
      final res = await widget.api.selectCashPayment(type, id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message']?.toString() ?? 'कैश भुगतान चुना गया! 💵'),
          backgroundColor: AppTheme.emerald,
        ),
      );
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: AppTheme.danger),
      );
    }
  }

  Future<void> _openDriverQrSheet(String type, String id, double amount) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator(color: Color(0xFF006BD6))),
    );
    Map<String, dynamic>? info;
    String? err;
    try {
      info = await widget.api.fetchPayeeInfo(type, id);
    } catch (e) {
      err = e.toString().replaceFirst('Exception: ', '');
    }
    if (!mounted) return;
    Navigator.pop(context); // close loader

    if (err != null || info == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err ?? 'ड्राइवर की UPI/QR जानकारी लोड नहीं हो सकी।'), backgroundColor: AppTheme.danger),
      );
      return;
    }

    final payeeName = info['payeeName']?.toString() ?? 'Driver';
    final bank = (info['bank'] as Map?)?.cast<String, dynamic>();
    final upiId = (bank?['upiId'] ?? '').toString().trim();
    final bankName = (bank?['bankName'] ?? '').toString().trim();
    final ifsc = (bank?['ifscCode'] ?? '').toString().trim();
    final qrImg = bank?['qrImage']?.toString();

    Widget? qrWidget;
    if (qrImg != null && qrImg.isNotEmpty) {
      try {
        final b64 = qrImg.contains(',') ? qrImg.split(',').last : qrImg;
        qrWidget = ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Image.memory(base64Decode(b64), width: 210, height: 210, fit: BoxFit.contain),
        );
      } catch (_) {}
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFE6F4FF), Color(0xFFF6FAFF), Color(0xFFFFF5E8)],
          ),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 44, height: 4, decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(4))),
            const SizedBox(height: 12),
            Text('$payeeName को सीधे पेमेंट करें', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppTheme.textDark)),
            Text('कुल राशि: ₹${amount.toStringAsFixed(0)}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF006BD6))),
            const SizedBox(height: 14),
            if (qrWidget != null) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
                child: qrWidget,
              ),
              const SizedBox(height: 12),
            ],
            if (upiId.isNotEmpty)
              LiquidGlassCard(
                radius: 14,
                opacity: 0.90,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.qr_code_rounded, color: Color(0xFF006BD6)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(upiId, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF042B5E))),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: upiId));
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('UPI ID कॉपी हो गया! ✓')));
                      },
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: const Text('कॉपी'),
                    ),
                  ],
                ),
              ),
            if (bankName.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('$bankName${ifsc.isNotEmpty ? " · $ifsc" : ""}', style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
              ),
            if (qrWidget == null && upiId.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  'ड्राइवर ने अभी अपना UPI ID या QR कोड नहीं जोड़ा है। कृपया नकद (Cash) या ऑनलाइन पेमेंट चुनें।',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
                ),
              ),
            const SizedBox(height: 14),
            FigmaPrimaryButton(
              label: 'ठीक है / बंद करें',
              backgroundColor: const Color(0xFF006BD6),
              foregroundColor: Colors.white,
              onPressed: () => Navigator.pop(ctx),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _payRazorpay(String type, String id) async {
    await _rzp.startPayment(
      bookingType: type,
      bookingId: id,
      description: type == 'parcel' ? 'ChaloGo पार्सल भुगतान' : 'ChaloGo राइड भुगतान',
      onSuccess: (msg) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: const Color(0xFF006BD6)));
        _load();
      },
      onError: (err) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err), backgroundColor: AppTheme.danger));
      },
    );
  }

  Future<void> _showStartRideOtpDialog(RideBookingModel b) async {
    final otpCtrl = TextEditingController();
    bool starting = false;
    String? err;
    await showDialog<void>(
      context: context,
      barrierDismissible: !starting,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: const Color(0xFFF3F8FF),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: const Row(
            children: [
              Icon(Icons.verified_user_rounded, color: Color(0xFF006BD6)),
              SizedBox(width: 8),
              Expanded(child: Text('राइड शुरू करने के लिए OTP डालें', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900))),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${b.riderName} से 4-अंकों का स्टार्ट OTP पूछकर यहाँ दर्ज करें।',
                style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: otpCtrl,
                autofocus: true,
                keyboardType: TextInputType.number,
                maxLength: 4,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 10),
                decoration: InputDecoration(
                  hintText: '••••',
                  counterText: '',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              if (err != null) ...[
                const SizedBox(height: 8),
                Text(err!, style: const TextStyle(color: AppTheme.danger, fontSize: 12.5, fontWeight: FontWeight.w700)),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: starting ? null : () => Navigator.pop(ctx), child: const Text('रद्द')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF006BD6),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: starting
                  ? null
                  : () async {
                      final otp = otpCtrl.text.trim();
                      if (otp.length != 4) {
                        setD(() => err = 'कृपया सही 4-अंकों का OTP डालें।');
                        return;
                      }
                      setD(() {
                        starting = true;
                        err = null;
                      });
                      try {
                        await widget.api.rideBookingAction(b.id, 'start', body: {'otp': otp});
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('OTP सत्यापित! यात्रा शुरू हो गई है। 🚗'),
                            backgroundColor: AppTheme.emerald,
                          ),
                        );
                        setState(() => _filter = 'active');
                        _load();
                      } catch (e) {
                        setD(() {
                          starting = false;
                          err = e.toString().replaceFirst('Exception: ', '');
                        });
                      }
                    },
              child: starting
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('राइड शुरू करें', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _completeRideAndShowPayment(RideBookingModel b) async {
    try {
      final res = await widget.api.completeRideBooking(b.id);
      if (!mounted) return;
      final sum = (res['paymentSummary'] as Map?)?.cast<String, dynamic>();
      final total = (sum?['totalAmount'] as num?)?.toDouble() ?? b.totalAmount;
      final comm = (sum?['commissionAmount'] as num?)?.toDouble() ?? b.commissionAmount;
      final earn = (sum?['providerEarning'] as num?)?.toDouble() ?? b.providerEarning;
      final pStatus = sum?['paymentStatus']?.toString() ?? b.paymentStatus;
      setState(() => _filter = 'completed');
      await _load();
      if (!mounted) return;
      await _showPaymentSummarySheet(
        bookingId: b.id,
        pickup: b.pickupName,
        drop: b.dropName,
        totalAmount: total,
        commission: comm,
        earning: earn,
        paymentStatus: pStatus,
        isDriver: true,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: AppTheme.danger),
      );
    }
  }

  Future<void> _showPaymentSummarySheet({
    required String bookingId,
    required String pickup,
    required String drop,
    required double totalAmount,
    required double commission,
    required double earning,
    required String paymentStatus,
    required bool isDriver,
  }) async {
    final isPaid = paymentStatus == 'paid';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFE6F4FF), Color(0xFFF6FAFF), Color(0xFFEAF7F1)],
          ),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(width: 44, height: 4, decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(4))),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF1F9D55), Color(0xFF42C577)]),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: const Icon(Icons.check_circle_rounded, color: Colors.white, size: 28),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('राइड पूरी हुई! 🎉', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppTheme.textDark)),
                      Text('भुगतान विवरण (Payment Summary)', style: TextStyle(fontSize: 12.5, color: AppTheme.textMuted)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            LiquidGlassCard(
              radius: 20,
              opacity: 0.90,
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text('$pickup → $drop', textAlign: TextAlign.center, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppTheme.textMuted)),
                  const SizedBox(height: 8),
                  const Text('कुल किराया (Total Payment)', style: TextStyle(fontSize: 12.5, color: AppTheme.textMuted, fontWeight: FontWeight.w700)),
                  Text(
                    '₹${totalAmount.toStringAsFixed(0)}',
                    style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w900, color: Color(0xFF042B5E)),
                  ),
                  const SizedBox(height: 8),
                  FigmaPill(
                    label: isPaid
                        ? 'भुगतान पूरा हो चुका है ✓'
                        : paymentStatus == 'cash_on_ride'
                            ? 'यात्री से कैश (Cash) लेना है'
                            : 'भुगतान बाकी है (Cash / UPI / QR)',
                    background: isPaid ? const Color(0xFFD8F5E3) : const Color(0xFFFFF0D9),
                    foreground: isPaid ? const Color(0xFF0C6B37) : const Color(0xFF9A5800),
                  ),
                  if (isDriver) ...[
                    const Divider(height: 22),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('ऐप शुल्क (10%)', style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
                        Text('- ₹${commission.toStringAsFixed(0)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.danger)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('आपकी शुद्ध कमाई', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                        Text('₹${earning.toStringAsFixed(0)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppTheme.emerald)),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (isDriver && !isPaid)
              FigmaPrimaryButton(
                label: 'कैश / पेमेंट मिल गया (Confirm Paid) ✓',
                backgroundColor: AppTheme.emerald,
                foregroundColor: Colors.white,
                onPressed: () async {
                  try {
                    await widget.api.confirmCashReceived('ride', bookingId);
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('भुगतान प्राप्त होने की पुष्टि हो गई! ✅'), backgroundColor: AppTheme.emerald),
                    );
                    _load();
                  } catch (e) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
                  }
                },
              )
            else if (!isDriver && !isPaid)
              FigmaPrimaryButton(
                label: 'अभी भुगतान करें (Cash / UPI / QR)',
                backgroundColor: const Color(0xFF006BD6),
                foregroundColor: Colors.white,
                onPressed: () {
                  Navigator.pop(ctx);
                  _showPaymentOptions('ride', bookingId, totalAmount, AppStrings(widget.api.language));
                },
              )
            else
              FigmaPrimaryButton(
                label: 'ठीक है',
                backgroundColor: const Color(0xFF006BD6),
                foregroundColor: Colors.white,
                onPressed: () => Navigator.pop(ctx),
              ),
          ],
        ),
      ),
    );
  }

  Widget _paymentBadge(String paymentStatus, bool pendingPay, AppStrings s) {
    if (paymentStatus == 'cash_on_ride' || paymentStatus == 'cash_on_delivery') {
      return FigmaPill(
        label: s.statusLabel(paymentStatus),
        background: const Color(0xFFD8F5E3),
        foreground: const Color(0xFF0C6B37),
      );
    }
    if (pendingPay) {
      return FigmaPill(
        label: s.isHi ? 'भुगतान बाकी' : 'Payment due',
        background: const Color(0xFFFFF0D9),
        foreground: const Color(0xFF9A5800),
      );
    }
    return const SizedBox.shrink();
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
                const SizedBox(height: 10),
                Text(
                  s.isHi ? 'मेरी बुकिंग' : 'My Bookings',
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: AppTheme.textDark),
                ),
                const SizedBox(height: 3),
                Text(
                  s.isHi ? 'राइड और पार्सल की स्थिति, चैट, कॉल और Cash/UPI पेमेंट।' : 'Track status, chat, call & pay via Cash/UPI.',
                  style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
                ),
                const SizedBox(height: 14),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: filters.map((f) {
                      final active = _filter == f.key;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: GestureDetector(
                          onTap: () => setState(() => _filter = f.key),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
                            decoration: BoxDecoration(
                              gradient: active
                                  ? const LinearGradient(colors: [Color(0xFF005BEA), Color(0xFF00B4FF)])
                                  : null,
                              color: active ? null : Colors.white.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: active ? Colors.transparent : Colors.white.withValues(alpha: 0.85),
                              ),
                              boxShadow: active
                                  ? [BoxShadow(color: const Color(0xFF006BD6).withValues(alpha: 0.25), blurRadius: 10, offset: const Offset(0, 3))]
                                  : null,
                            ),
                            child: Text(
                              f.label,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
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
                      ? const Center(child: CircularProgressIndicator(color: Color(0xFF006BD6)))
                      : (rides.isEmpty && parcels.isEmpty)
                          ? Center(
                              child: LiquidGlassCard(
                                opacity: 0.78,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF006BD6).withValues(alpha: 0.12),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.receipt_long_rounded, size: 30, color: Color(0xFF006BD6)),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      s.isHi ? 'इस श्रेणी में अभी कोई बुकिंग नहीं है।' : 'No bookings in this category yet.',
                                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.textDark),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : RefreshIndicator(
                              onRefresh: _load,
                              child: ListView(
                                children: [
                                  ...rides.map((b) {
                                    final isDriver = widget.api.user?.id == b.driverId;
                                    final pendingPay = !_isSettledOrCash(b.paymentStatus) && !isDriver && b.status != 'cancelled';
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 12),
                                      child: LiquidGlassCard(
                                        radius: 22,
                                        opacity: 0.80,
                                        padding: const EdgeInsets.all(15),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 6,
                                              children: [
                                                FigmaPill(
                                                  label: s.statusLabel(b.status),
                                                  background: const Color(0xFFE3F2FD),
                                                  foreground: const Color(0xFF042B5E),
                                                ),
                                                _paymentBadge(b.paymentStatus, pendingPay, s),
                                              ],
                                            ),
                                            const SizedBox(height: 10),
                                            Row(
                                              children: [
                                                Container(
                                                  width: 44,
                                                  height: 44,
                                                  decoration: BoxDecoration(
                                                    gradient: const LinearGradient(colors: [Color(0xFF005BEA), Color(0xFF00B4FF)]),
                                                    borderRadius: BorderRadius.circular(14),
                                                  ),
                                                  child: const Icon(Icons.directions_car_filled_rounded, size: 22, color: Colors.white),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Text(
                                                        '${s.isHi ? "राइड" : "Ride"} · ₹${b.totalAmount.toStringAsFixed(0)}',
                                                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppTheme.textDark),
                                                      ),
                                                      Text(
                                                        '${b.pickupName} → ${b.dropName}',
                                                        style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                            if (b.startOtp != null && b.status != 'cancelled' && b.status != 'completed')
                                              Container(
                                                margin: const EdgeInsets.only(top: 10),
                                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFF006BD6).withValues(alpha: 0.12),
                                                  borderRadius: BorderRadius.circular(12),
                                                  border: Border.all(color: const Color(0xFF006BD6).withValues(alpha: 0.30)),
                                                ),
                                                child: Row(
                                                  children: [
                                                    const Icon(Icons.key_rounded, size: 17, color: Color(0xFF005BEA)),
                                                    const SizedBox(width: 7),
                                                    Text(
                                                      'स्टार्ट OTP: ${b.startOtp}',
                                                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF005BEA), letterSpacing: 1.5),
                                                    ),
                                                    const Spacer(),
                                                    const Text(
                                                      'ड्राइवर को बताएँ',
                                                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF042B5E)),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            if (b.status == 'completed')
                                              Padding(
                                                padding: const EdgeInsets.only(top: 10),
                                                child: FigmaPrimaryButton(
                                                  label: b.paymentStatus == 'paid'
                                                      ? 'किराया रसीद देखें (₹${b.totalAmount.toStringAsFixed(0)} Paid ✓)'
                                                      : 'कुल भुगतान देखें: ₹${b.totalAmount.toStringAsFixed(0)}',
                                                  backgroundColor: b.paymentStatus == 'paid' ? AppTheme.emerald : const Color(0xFFFF7A00),
                                                  foregroundColor: Colors.white,
                                                  onPressed: () => _showPaymentSummarySheet(
                                                    bookingId: b.id,
                                                    pickup: b.pickupName,
                                                    drop: b.dropName,
                                                    totalAmount: b.totalAmount,
                                                    commission: b.commissionAmount,
                                                    earning: b.providerEarning,
                                                    paymentStatus: b.paymentStatus,
                                                    isDriver: isDriver,
                                                  ),
                                                ),
                                              ),
                                            if (pendingPay || (isDriver && b.status != 'cancelled' && b.status != 'completed') || (b.status != 'cancelled' && b.status != 'completed'))
                                              Padding(
                                                padding: const EdgeInsets.only(top: 12),
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                                  children: [
                                                    OutlinedButton.icon(
                                                      style: OutlinedButton.styleFrom(
                                                        backgroundColor: Colors.white.withValues(alpha: 0.72),
                                                        minimumSize: const Size(double.infinity, 42),
                                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                                                      ),
                                                      onPressed: () => Navigator.push(
                                                        context,
                                                        MaterialPageRoute(
                                                          builder: (_) => LiveMapScreen(
                                                            api: widget.api,
                                                            bookingType: 'ride',
                                                            bookingId: b.id,
                                                            pickupName: b.pickupName,
                                                            pickup: LatLng(b.pickupLat ?? 26.8318, b.pickupLng ?? 80.9191),
                                                            dropName: b.dropName,
                                                            drop: LatLng(b.dropLat ?? 26.9277, b.dropLng ?? 81.1835),
                                                            isProvider: isDriver,
                                                          ),
                                                        ),
                                                      ),
                                                      icon: const Icon(Icons.navigation_rounded, size: 16, color: Color(0xFF006BD6)),
                                                      label: Text(
                                                        s.isHi ? 'लाइव मैप पर ट्रैक करें' : 'Track on Live Map',
                                                        style: const TextStyle(color: Color(0xFF042B5E), fontWeight: FontWeight.w700),
                                                      ),
                                                    ),
                                                    const SizedBox(height: 8),
                                                    if (['accepted', 'payment_pending', 'confirmed', 'in_progress'].contains(b.status))
                                                      Row(
                                                        children: [
                                                          Expanded(
                                                            child: OutlinedButton.icon(
                                                              style: OutlinedButton.styleFrom(
                                                                backgroundColor: Colors.white.withValues(alpha: 0.72),
                                                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                                                              ),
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
                                                              label: Text(s.isHi ? 'चैट' : 'Chat', style: const TextStyle(color: Color(0xFF006BD6), fontWeight: FontWeight.w800)),
                                                            ),
                                                          ),
                                                          const SizedBox(width: 8),
                                                          Expanded(
                                                            child: OutlinedButton.icon(
                                                              style: OutlinedButton.styleFrom(
                                                                backgroundColor: Colors.white.withValues(alpha: 0.72),
                                                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                                                              ),
                                                              onPressed: () => CallHelper.showCallOptions(
                                                                context,
                                                                api: widget.api,
                                                                bookingType: 'ride',
                                                                bookingId: b.id,
                                                                otherName: isDriver ? b.riderName : b.driverName,
                                                                otherPhone: isDriver ? b.riderPhone : b.driverPhone,
                                                              ),
                                                              icon: const Icon(Icons.call_rounded, size: 16, color: AppTheme.emerald),
                                                              label: Text(s.isHi ? 'कॉल' : 'Call', style: const TextStyle(color: AppTheme.emerald, fontWeight: FontWeight.w800)),
                                                            ),
                                                          ),
                                                        ],
                                                      )
                                                    else if (b.status == 'requested')
                                                      Container(
                                                        width: double.infinity,
                                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                                        decoration: BoxDecoration(
                                                          color: const Color(0xFFFFF4DE),
                                                          borderRadius: BorderRadius.circular(12),
                                                          border: Border.all(color: const Color(0xFFFFD580)),
                                                        ),
                                                        child: const Text(
                                                          '⏳ राइड स्वीकार होने के बाद ही चैट और कॉल खुलेगा',
                                                          textAlign: TextAlign.center,
                                                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF8A5300)),
                                                        ),
                                                      ),
                                                    const SizedBox(height: 8),
                                                    // Driver Start Ride (with OTP) & Complete Ride (with Payment Summary!)
                                                    if (isDriver && ['accepted', 'payment_pending', 'confirmed'].contains(b.status)) ...[
                                                      FigmaPrimaryButton(
                                                        label: s.isHi ? 'राइड शुरू करें (OTP डालें)' : 'Start Ride (Enter OTP)',
                                                        backgroundColor: const Color(0xFF006BD6),
                                                        foregroundColor: Colors.white,
                                                        onPressed: () => _showStartRideOtpDialog(b),
                                                      ),
                                                      const SizedBox(height: 8),
                                                    ],
                                                    if (isDriver && b.status == 'in_progress') ...[
                                                      FigmaPrimaryButton(
                                                        label: s.isHi ? 'राइड समाप्त करें (₹${b.totalAmount.toStringAsFixed(0)} देखें)' : 'Complete Ride',
                                                        backgroundColor: AppTheme.emerald,
                                                        foregroundColor: Colors.white,
                                                        onPressed: () => _completeRideAndShowPayment(b),
                                                      ),
                                                      const SizedBox(height: 8),
                                                    ],
                                                    Row(
                                                      children: [
                                                        if (pendingPay)
                                                          Expanded(
                                                            child: FigmaPrimaryButton(
                                                              label: s.isHi ? 'भुगतान (Cash / UPI / QR)' : 'Pay (Cash / UPI)',
                                                              backgroundColor: const Color(0xFF006BD6),
                                                              foregroundColor: Colors.white,
                                                              onPressed: () => _showPaymentOptions('ride', b.id, b.totalAmount, s),
                                                            ),
                                                          ),
                                                        if (isDriver && b.status == 'requested')
                                                          Expanded(
                                                            child: FigmaPrimaryButton(
                                                              label: s.isHi ? 'स्वीकार करें' : 'Accept',
                                                              backgroundColor: const Color(0xFFFF7A00),
                                                              foregroundColor: Colors.white,
                                                              onPressed: () async {
                                                                await widget.api.rideBookingAction(b.id, 'accept');
                                                                _load();
                                                              },
                                                            ),
                                                          ),
                                                        if (b.status != 'cancelled' && b.status != 'completed' && b.status != 'in_progress') ...[
                                                          const SizedBox(width: 6),
                                                          TextButton(
                                                            onPressed: () async {
                                                              await widget.api.rideBookingAction(b.id, 'cancel');
                                                              _load();
                                                            },
                                                            child: Text(
                                                              s.isHi ? 'रद्द' : 'Cancel',
                                                              style: const TextStyle(color: AppTheme.danger, fontWeight: FontWeight.w800),
                                                            ),
                                                          ),
                                                        ],
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }),
                                  ...parcels.map((p) {
                                    final pendingPay = !_isSettledOrCash(p.paymentStatus) && widget.api.user?.id == p.senderId;
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 12),
                                      child: LiquidGlassCard(
                                        radius: 22,
                                        opacity: 0.80,
                                        padding: const EdgeInsets.all(15),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 6,
                                              children: [
                                                FigmaPill(
                                                  label: p.status == 'open' ? (s.isHi ? 'मैच खोज रहे हैं' : 'Finding match') : s.statusLabel(p.status),
                                                  background: const Color(0xFFFFF0D9),
                                                  foreground: const Color(0xFF9A5800),
                                                ),
                                                _paymentBadge(p.paymentStatus, pendingPay, s),
                                              ],
                                            ),
                                            const SizedBox(height: 10),
                                            Row(
                                              children: [
                                                Container(
                                                  width: 44,
                                                  height: 44,
                                                  decoration: BoxDecoration(
                                                    gradient: const LinearGradient(colors: [Color(0xFFFF7A00), Color(0xFFFFB020)]),
                                                    borderRadius: BorderRadius.circular(14),
                                                  ),
                                                  child: const Icon(Icons.inventory_2_rounded, size: 21, color: Colors.white),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Text(
                                                        '${s.isHi ? "पार्सल" : "Parcel"} · ₹${p.totalAmount.toStringAsFixed(0)}',
                                                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppTheme.textDark),
                                                      ),
                                                      Text(
                                                        '${p.pickupName} → ${p.dropName}',
                                                        style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                            if (p.pickupOtp != null || p.deliveryOtp != null)
                                              Container(
                                                margin: const EdgeInsets.only(top: 9),
                                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFFF7A00).withValues(alpha: 0.12),
                                                  borderRadius: BorderRadius.circular(10),
                                                ),
                                                child: Text(
                                                  'Pickup OTP: ${p.pickupOtp ?? "—"}   ·   Delivery OTP: ${p.deliveryOtp ?? "—"}',
                                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF9E4400)),
                                                ),
                                              ),
                                            const SizedBox(height: 10),
                                            OutlinedButton.icon(
                                              style: OutlinedButton.styleFrom(
                                                backgroundColor: Colors.white.withValues(alpha: 0.72),
                                                minimumSize: const Size(double.infinity, 42),
                                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                                              ),
                                              onPressed: () => Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (_) => LiveMapScreen(
                                                    api: widget.api,
                                                    bookingType: 'parcel',
                                                    bookingId: p.id,
                                                    pickupName: p.pickupName,
                                                    pickup: LatLng(p.pickupLat ?? 26.8780, p.pickupLng ?? 81.0315),
                                                    dropName: p.dropName,
                                                    drop: LatLng(p.dropLat ?? 26.9277, p.dropLng ?? 81.1835),
                                                    isProvider: widget.api.user?.id == p.carrierId,
                                                  ),
                                                ),
                                              ),
                                              icon: const Icon(Icons.navigation_rounded, size: 16, color: Color(0xFFFF7A00)),
                                              label: Text(
                                                s.isHi ? 'पार्सल लाइव ट्रैक करें' : 'Track Parcel Live',
                                                style: const TextStyle(color: AppTheme.textDark, fontWeight: FontWeight.w700),
                                              ),
                                            ),
                                            if (p.carrierId != null && p.carrierId!.isNotEmpty)
                                              Padding(
                                                padding: const EdgeInsets.only(top: 8),
                                                child: Row(
                                                  children: [
                                                    Expanded(
                                                      child: OutlinedButton.icon(
                                                        style: OutlinedButton.styleFrom(
                                                          backgroundColor: Colors.white.withValues(alpha: 0.72),
                                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                                                        ),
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
                                                        label: Text(s.isHi ? 'चैट' : 'Chat', style: const TextStyle(color: Color(0xFF006BD6), fontWeight: FontWeight.w800)),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Expanded(
                                                      child: OutlinedButton.icon(
                                                        style: OutlinedButton.styleFrom(
                                                          backgroundColor: Colors.white.withValues(alpha: 0.72),
                                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                                                        ),
                                                        onPressed: () {
                                                          final isCarrier = widget.api.user?.id == p.carrierId;
                                                          CallHelper.showCallOptions(
                                                            context,
                                                            api: widget.api,
                                                            bookingType: 'parcel',
                                                            bookingId: p.id,
                                                            otherName: isCarrier ? (p.senderName ?? 'Sender') : (p.carrierName ?? 'Carrier'),
                                                            otherPhone: isCarrier ? p.senderPhone : p.carrierPhone,
                                                          );
                                                        },
                                                        icon: const Icon(Icons.call_rounded, size: 16, color: AppTheme.emerald),
                                                        label: Text(s.isHi ? 'कॉल' : 'Call', style: const TextStyle(color: AppTheme.emerald, fontWeight: FontWeight.w800)),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            if (pendingPay)
                                              Padding(
                                                padding: const EdgeInsets.only(top: 8),
                                                child: FigmaPrimaryButton(
                                                  label: s.isHi ? 'भुगतान (Cash / UPI / QR)' : 'Pay Parcel (Cash / UPI)',
                                                  backgroundColor: const Color(0xFFFF7A00),
                                                  foregroundColor: Colors.white,
                                                  onPressed: () => _showPaymentOptions('parcel', p.id, p.totalAmount, s),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }),
                                ],
                              ),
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
