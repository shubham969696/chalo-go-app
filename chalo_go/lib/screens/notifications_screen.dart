import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';
import '../widgets/ride_popups.dart';
import 'bookings_screen.dart';

/// Notifications inbox showing broadcast new rides, booking updates & chat alerts.
/// Tapping any ride alert opens full live Ride Details with one-tap booking!
class NotificationsScreen extends StatefulWidget {
  final ApiService api;
  const NotificationsScreen({super.key, required this.api});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<AppNotificationItem> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final items = await NotificationService.fetchAll(widget.api);
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  Future<void> _markAllRead() async {
    await NotificationService.markAllRead(widget.api);
    _load();
  }

  Future<void> _deleteOne(AppNotificationItem n) async {
    setState(() => _items.removeWhere((e) => e.id == n.id));
    final ok = await NotificationService.deleteOne(widget.api, n.id);
    if (!mounted) return;
    if (!ok) {
      _load();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('सूचना हटाई नहीं जा सकी।'), backgroundColor: AppTheme.danger),
      );
    } else {
      NotificationService.checkNow(widget.api);
    }
  }

  Future<void> _clearAll() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFFF3F8FF),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('सभी सूचनाएँ हटाएँ?'),
        content: const Text('क्या आप इनबॉक्स की सभी सूचनाएँ साफ करना चाहते हैं?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('नहीं')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('सभी हटाएँ'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    final ok = await NotificationService.clearAll(widget.api);
    if (!mounted) return;
    if (ok) {
      setState(() => _items.clear());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('सभी सूचनाएँ हटा दी गईं।')));
    }
  }

  Future<void> _testRing() async {
    await NotificationService.showSoundAlert(
      id: 9991,
      title: 'नई राइड: चारबाग → बाराबंकी 🚗',
      body: 'सीट उपलब्ध · ₹120 प्रति सीट · तुरंत बुक करें',
    );
  }

  Future<void> _onTapNotification(AppNotificationItem n) async {
    // Open passenger ride request broadcast — ANY user can accept & drop!
    final reqId = n.data?['rideRequestId']?.toString();
    if (n.type == 'open_ride_request' && reqId != null && reqId.isNotEmpty) {
      await _openRideRequestAcceptSheet(reqId, n.data ?? {});
      return;
    }
    final rideId = n.data?['rideId']?.toString();
    if (rideId != null && rideId.isNotEmpty) {
      await _openRideDetails(rideId, fallbackData: n.data);
      return;
    }
    if (['ride_request', 'ride_accepted', 'parcel_accepted', 'chat_message'].contains(n.type)) {
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => BookingsScreen(api: widget.api)),
      );
    }
  }

  Future<void> _openRideRequestAcceptSheet(String requestId, Map<String, dynamic> fallback) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator(color: Color(0xFF006BD6))),
    );
    Map<String, dynamic>? reqData;
    String? err;
    try {
      reqData = await widget.api.fetchRideRequestById(requestId);
    } catch (e) {
      err = e.toString().replaceFirst('Exception: ', '');
    }
    if (!mounted) return;
    Navigator.pop(context);

    final info = reqData ?? fallback;
    if (info.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err ?? 'यह राइड अनुरोध उपलब्ध नहीं है।'), backgroundColor: AppTheme.danger),
      );
      return;
    }
    final isOwn = info['riderId']?.toString() == widget.api.user?.id;
    final status = info['status']?.toString() ?? 'open';
    final riderName = info['riderName']?.toString() ?? 'ChaloGo यात्री';
    final pickupName = info['pickupName']?.toString() ?? '—';
    final dropName = info['dropName']?.toString() ?? '—';
    final vehicleType = (info['vehicleType']?.toString() ?? 'car').toUpperCase();
    final amount = (info['totalAmount'] as num?)?.toDouble() ?? 0;

    bool accepting = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFE6F4FF), Color(0xFFFFFFFF), Color(0xFFFFF5E8)],
            ),
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(4)),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFF0052CC), Color(0xFF0099FF)]),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.hail_rounded, color: Colors.white, size: 26),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$riderName को राइड चाहिए', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppTheme.textDark)),
                        Text('वाहन: $vehicleType · किराया: ₹${amount.round()}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF0052CC))),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              LiquidGlassCard(
                radius: 18,
                opacity: 0.9,
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.trip_origin_rounded, size: 17, color: Color(0xFF0052CC)),
                        const SizedBox(width: 8),
                        Expanded(child: Text(pickupName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
                      ],
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 8),
                      child: SizedBox(height: 14, child: VerticalDivider(color: Color(0xFF0052CC), thickness: 1.5)),
                    ),
                    Row(
                      children: [
                        const Icon(Icons.location_on_rounded, size: 17, color: Color(0xFFE53935)),
                        const SizedBox(width: 8),
                        Expanded(child: Text(dropName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (status != 'open')
                const Text(
                  'यह राइड पहले ही स्वीकार या रद्द की जा चुकी है।',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppTheme.textMuted),
                )
              else if (isOwn)
                const Text(
                  'यह आपकी अपनी राइड बुकिंग है — सभी साथियों को सूचना भेज दी गई है!',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF0052CC)),
                )
              else
                FigmaPrimaryButton(
                  label: 'स्वीकार करें — मैं छोड़ सकता हूँ! (₹${amount.round()})',
                  backgroundColor: const Color(0xFF16A34A),
                  foregroundColor: Colors.white,
                  loading: accepting,
                  onPressed: () async {
                    setSheetState(() => accepting = true);
                    try {
                      await widget.api.acceptRideRequest(requestId);
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      await NotificationService.playBookingHornAlert(
                        title: 'राइड स्वीकार हो गई! 🎉',
                        body: '$riderName ($pickupName → $dropName) को अब आप छोड़ेंगे।',
                      );
                      if (!mounted) return;
                      Navigator.push(context, MaterialPageRoute(builder: (_) => BookingsScreen(api: widget.api)));
                    } catch (e) {
                      setSheetState(() => accepting = false);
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
    );
  }

  Future<void> _openRideDetails(String rideId, {Map<String, dynamic>? fallbackData}) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator(color: Color(0xFF006BD6))),
    );
    RideModel? ride;
    String? err;
    try {
      ride = await widget.api.fetchRideById(rideId);
    } catch (e) {
      err = e.toString().replaceFirst('Exception: ', '');
    }
    if (!mounted) return;
    Navigator.pop(context); // close loader

    if (ride == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err ?? 'यह राइड अब उपलब्ध नहीं है या पूरी हो चुकी है।'),
          backgroundColor: AppTheme.danger,
        ),
      );
      return;
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _RideNotificationDetailSheet(api: widget.api, ride: ride!),
    );
  }

  Future<void> _openImagePreview(String imageUrl, String title) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black87,
        insetPadding: const EdgeInsets.all(14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildNotificationImage(imageUrl, fit: BoxFit.contain),
                    if (title.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
                        child: Text(
                          title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Positioned(
              right: 8,
              top: 8,
              child: IconButton(
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
                style: IconButton.styleFrom(backgroundColor: Colors.black54),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationImage(String imageUrl, {double? height, BoxFit fit = BoxFit.cover}) {
    if (imageUrl.startsWith('data:image')) {
      try {
        final b64 = imageUrl.split(',').last;
        return Image.memory(
          base64Decode(b64),
          width: double.infinity,
          height: height,
          fit: fit,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        );
      } catch (_) {
        return const SizedBox.shrink();
      }
    }
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return Image.network(
        imageUrl,
        width: double.infinity,
        height: height,
        fit: fit,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    }
    return const SizedBox.shrink();
  }

  IconData _iconFor(String type) {
    switch (type) {
      case 'new_ride':
        return Icons.directions_car_filled_rounded;
      case 'ride_accepted':
      case 'parcel_accepted':
        return Icons.check_circle_rounded;
      case 'chat_message':
        return Icons.chat_bubble_rounded;
      case 'ride_request':
        return Icons.notifications_active_rounded;
      case 'announcement':
        return Icons.campaign_rounded;
      case 'kyc_update':
        return Icons.verified_user_rounded;
      case 'dispute_update':
        return Icons.support_agent_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  Color _colorFor(String type) {
    switch (type) {
      case 'new_ride':
        return const Color(0xFF006BD6);
      case 'ride_accepted':
      case 'parcel_accepted':
        return AppTheme.emerald;
      case 'chat_message':
        return const Color(0xFFFF9800);
      default:
        return const Color(0xFF006BD6);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FigmaTopBar(
                  eyebrow: 'नोटिफिकेशन / Alerts',
                  onBack: () => Navigator.pop(context),
                  trailing: TextButton.icon(
                    onPressed: _testRing,
                    icon: const Icon(Icons.volume_up_rounded, size: 17, color: Color(0xFF006BD6)),
                    label: const Text('टेस्ट अलर्ट', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF006BD6))),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'ताज़ा सूचनाएँ',
                        style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppTheme.textDark),
                      ),
                    ),
                    if (_items.any((e) => !e.isRead))
                      TextButton(
                        onPressed: _markAllRead,
                        child: const Text('सभी पढ़ा मानें', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF006BD6))),
                      ),
                    if (_items.isNotEmpty)
                      IconButton(
                        tooltip: 'सभी हटाएँ',
                        onPressed: _clearAll,
                        icon: const Icon(Icons.delete_sweep_rounded, color: AppTheme.danger, size: 22),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator(color: Color(0xFF006BD6)))
                      : _items.isEmpty
                          ? const Center(
                              child: LiquidGlassCard(
                                child: Text(
                                  'अभी कोई नई सूचना नहीं है।\nनई राइड, बुकिंग अपडेट और चैट अलर्ट यहाँ दिखेंगे।',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 13.5, color: AppTheme.textMuted, height: 1.5),
                                ),
                              ),
                            )
                          : RefreshIndicator(
                              onRefresh: _load,
                              child: ListView.separated(
                                itemCount: _items.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 10),
                                itemBuilder: (_, i) {
                                  final n = _items[i];
                                  final color = _colorFor(n.type);
                                  final hasRide = (n.data?['rideId']?.toString() ?? '').isNotEmpty ||
                                      n.type == 'open_ride_request';
                                  final imageUrl = n.data?['imageUrl']?.toString().trim() ?? '';
                                  return Dismissible(
                                    key: ValueKey('notif-${n.id}'),
                                    direction: DismissDirection.endToStart,
                                    background: Container(
                                      alignment: Alignment.centerRight,
                                      padding: const EdgeInsets.only(right: 20),
                                      decoration: BoxDecoration(
                                        color: AppTheme.danger,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.delete_outline_rounded, color: Colors.white),
                                          SizedBox(width: 6),
                                          Text('हटाएँ', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                                        ],
                                      ),
                                    ),
                                    onDismissed: (_) => _deleteOne(n),
                                    child: LiquidGlassCard(
                                      padding: const EdgeInsets.all(14),
                                      opacity: n.isRead ? 0.60 : 0.88,
                                      borderColor: n.isRead ? Colors.white.withValues(alpha: 0.7) : color.withValues(alpha: 0.45),
                                      onTap: () => _onTapNotification(n),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Container(
                                                width: 42,
                                                height: 42,
                                                decoration: BoxDecoration(
                                                  color: color.withValues(alpha: 0.14),
                                                  borderRadius: BorderRadius.circular(13),
                                                ),
                                                child: Icon(_iconFor(n.type), color: color, size: 21),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        Expanded(
                                                          child: Text(
                                                            n.title,
                                                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                                                          ),
                                                        ),
                                                        if (n.isBroadcast)
                                                          Container(
                                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                            decoration: BoxDecoration(
                                                              color: const Color(0xFFFF9800).withValues(alpha: 0.18),
                                                              borderRadius: BorderRadius.circular(8),
                                                            ),
                                                            child: Text(
                                                              n.type == 'announcement' ? 'सूचना' : 'नई राइड',
                                                              style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF9A5800)),
                                                            ),
                                                          ),
                                                        IconButton(
                                                          visualDensity: VisualDensity.compact,
                                                          padding: EdgeInsets.zero,
                                                          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                                          onPressed: () => _deleteOne(n),
                                                          icon: const Icon(Icons.close_rounded, size: 17, color: AppTheme.textMuted),
                                                        ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 3),
                                                    Text(n.body, style: const TextStyle(fontSize: 12.5, color: AppTheme.textMuted, height: 1.35)),
                                                    if (hasRide) ...[
                                                      const SizedBox(height: 6),
                                                      const Row(
                                                        children: [
                                                          Text(
                                                            'डिटेल देखने के लिए टैप करें',
                                                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF006BD6)),
                                                          ),
                                                          SizedBox(width: 4),
                                                          Icon(Icons.arrow_forward_rounded, size: 14, color: Color(0xFF006BD6)),
                                                        ],
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (imageUrl.isNotEmpty) ...[
                                            const SizedBox(height: 10),
                                            GestureDetector(
                                              onTap: () => _openImagePreview(imageUrl, n.title),
                                              child: ClipRRect(
                                                borderRadius: BorderRadius.circular(14),
                                                child: _buildNotificationImage(imageUrl, height: 165),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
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
      ),
    );
  }
}

/// Liquid Glass Ride Detail modal opened directly when user taps a Ride notification.
class _RideNotificationDetailSheet extends StatefulWidget {
  final ApiService api;
  final RideModel ride;

  const _RideNotificationDetailSheet({required this.api, required this.ride});

  @override
  State<_RideNotificationDetailSheet> createState() => _RideNotificationDetailSheetState();
}

class _RideNotificationDetailSheetState extends State<_RideNotificationDetailSheet> {
  int _seats = 1;
  bool _booking = false;

  Future<void> _bookNow() async {
    final r = widget.ride;
    setState(() => _booking = true);
    try {
      final b = await widget.api.bookRideById(
        rideId: r.id,
        pickupName: r.originName,
        pickupLat: r.originLat,
        pickupLng: r.originLng,
        dropName: r.destName,
        dropLat: r.destLat,
        dropLng: r.destLng,
        seats: _seats,
      );
      if (!mounted) return;
      Navigator.pop(context);
      await NotificationService.playBookingHornAlert(
        title: 'राइड अनुरोध भेजा गया! 📯',
        body: '${r.originName} → ${r.destName} · ₹${b.totalAmount.toStringAsFixed(0)}',
      );
      if (!mounted) return;
      await showBookingRequestedDialog(
        context,
        driverName: b.driverName,
        originName: r.originName,
        destName: r.destName,
        totalAmount: b.totalAmount,
        startOtp: b.startOtp,
        onViewBookings: () {
          Navigator.push(context, MaterialPageRoute(builder: (_) => BookingsScreen(api: widget.api)));
        },
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: AppTheme.danger),
      );
    } finally {
      if (mounted) setState(() => _booking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.ride;
    final isOwn = widget.api.user?.id == r.driverId && r.driverId.isNotEmpty;
    final totalEst = r.suggestedFare * _seats;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE6F4FF), Color(0xFFF6FAFF), Color(0xFFFFF5E8)],
        ),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 26),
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
                  gradient: const LinearGradient(colors: [Color(0xFF005BEA), Color(0xFF00B4FF)]),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(Icons.directions_car_filled_rounded, color: Colors.white, size: 25),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(r.driverName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppTheme.textDark)),
                        ),
                        if (r.driverVerified) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.verified_rounded, size: 17, color: AppTheme.emerald),
                        ],
                      ],
                    ),
                    Text('${r.vehicleModel} (${r.vehicleType.toUpperCase()}) · ${r.driverRating} ★', style: const TextStyle(fontSize: 12.5, color: AppTheme.textMuted)),
                  ],
                ),
              ),
              Text(
                '₹${r.suggestedFare.toStringAsFixed(0)}',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF006BD6)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LiquidGlassCard(
            radius: 18,
            opacity: 0.88,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.trip_origin_rounded, size: 18, color: Color(0xFF006BD6)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(r.originName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: SizedBox(height: 16, child: VerticalDivider(color: Color(0xFF006BD6), thickness: 1.5)),
                ),
                Row(
                  children: [
                    const Icon(Icons.location_on_rounded, size: 18, color: Color(0xFFFF7A00)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(r.destName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    FigmaPill(
                      label: '${r.distanceKm.toStringAsFixed(1)} km दूरी',
                      background: const Color(0xFFE3F2FD),
                      foreground: const Color(0xFF042B5E),
                    ),
                    FigmaPill(
                      label: '${r.availableSeats} सीट उपलब्ध',
                      background: const Color(0xFFD8F5E3),
                      foreground: const Color(0xFF0C6B37),
                    ),
                    if (r.acceptsParcel)
                      const FigmaPill(
                        label: 'पार्सल भी संभव',
                        background: Color(0xFFFFF0D9),
                        foreground: Color(0xFF9A5800),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (!isOwn && r.status == 'open' && r.availableSeats > 0) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('कितनी सीट चाहिए?', style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                  onPressed: _seats > 1 ? () => setState(() => _seats--) : null,
                ),
                Text('$_seats', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                IconButton(
                  icon: const Icon(Icons.add_circle_outline_rounded),
                  onPressed: _seats < r.availableSeats ? () => setState(() => _seats++) : null,
                ),
              ],
            ),
            const SizedBox(height: 8),
            FigmaPrimaryButton(
              label: 'राइड बुक करें (≈ ₹${totalEst.toStringAsFixed(0)})',
              backgroundColor: const Color(0xFF006BD6),
              foregroundColor: Colors.white,
              loading: _booking,
              onPressed: _bookNow,
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(
                isOwn
                    ? 'यह आपकी अपनी पोस्ट की गई राइड है।'
                    : 'यह राइड अब बुकिंग के लिए उपलब्ध नहीं है।',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.textMuted),
              ),
            ),
        ],
      ),
    );
  }
}
