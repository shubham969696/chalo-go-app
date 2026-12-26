import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

String _vehicleAssetForType(String vehicleType) {
  switch (vehicleType.toLowerCase()) {
    case 'bike':
      return 'assets/images/vehicle_bike.png';
    case 'bike_plus':
      return 'assets/images/vehicle_bike_plus.png';
    case 'sedan':
      return 'assets/images/vehicle_sedan.png';
    case 'xl':
    case 'suv':
    case 'van':
      return 'assets/images/vehicle_xl.png';
    case 'premium':
      return 'assets/images/vehicle_premium.png';
    default:
      return 'assets/images/vehicle_mini.png';
  }
}

/// Fetches & displays the live Admin-controlled promotional popup ad (Customer / Driver / All).
Future<void> showAdminPromoPopupIfAvailable(
  BuildContext context,
  ApiService api, {
  required String role,
}) async {
  try {
    final popup = await api.fetchActivePopup(role);
    if (popup == null || !context.mounted) return;
    final img = popup['imageUrl']?.toString().trim() ?? '';
    if (img.isEmpty) return;
    final title = popup['title']?.toString().trim() ?? '';
    final subtitle = popup['subtitle']?.toString().trim() ?? '';
    final cta = popup['ctaLabel']?.toString().trim().isNotEmpty == true ? popup['ctaLabel'].toString() : 'ठीक है';

    Widget media;
    if (img.startsWith('data:image')) {
      media = Image.memory(base64Decode(img.split(',').last), fit: BoxFit.cover, width: double.infinity, height: 220);
    } else {
      media = Image.network(img, fit: BoxFit.cover, width: double.infinity, height: 220, errorBuilder: (_, __, ___) => const SizedBox.shrink());
    }

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'AdminPromoPopup',
      transitionDuration: const Duration(milliseconds: 340),
      pageBuilder: (ctx, _, __) => Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: MediaQuery.of(ctx).size.width * 0.88,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(26),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.28), blurRadius: 28, offset: const Offset(0, 12))],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  children: [
                    media,
                    Positioned(
                      right: 8,
                      top: 8,
                      child: IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded, color: Colors.white),
                        style: IconButton.styleFrom(backgroundColor: Colors.black45),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                  child: Column(
                    children: [
                      if (title.isNotEmpty)
                        Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Color(0xFF526782))),
                      ],
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: ElevatedButton(
                          onPressed: () => Navigator.pop(ctx),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0052CC),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                          ),
                          child: Text(cta, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      transitionBuilder: (_, anim, __, child) => ScaleTransition(
        scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
        child: FadeTransition(opacity: anim, child: child),
      ),
    );
  } catch (_) {}
}
Future<void> showRidePostedAnimatedDialog(
  BuildContext context, {
  required String vehicleType,
  required String originName,
  required String destName,
  required int seats,
  double? fare,
}) async {
  final isBike = vehicleType.toLowerCase().contains('bike');
  final vehicleLabel = isBike
      ? 'बाइक'
      : vehicleType.toLowerCase() == 'auto'
          ? 'ऑटो'
          : vehicleType.toLowerCase() == 'suv' || vehicleType.toLowerCase() == 'xl'
              ? 'SUV'
              : 'कार';

  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'RidePosted',
    transitionDuration: const Duration(milliseconds: 340),
    pageBuilder: (ctx, _, __) => _RidePostedDialogBody(
      vehicleType: vehicleType,
      vehicleLabel: vehicleLabel,
      originName: originName,
      destName: destName,
      seats: seats,
      fare: fare,
    ),
    transitionBuilder: (_, anim, __, child) => ScaleTransition(
      scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
      child: FadeTransition(opacity: anim, child: child),
    ),
  );
}

class _RidePostedDialogBody extends StatefulWidget {
  final String vehicleType;
  final String vehicleLabel;
  final String originName;
  final String destName;
  final int seats;
  final double? fare;

  const _RidePostedDialogBody({
    required this.vehicleType,
    required this.vehicleLabel,
    required this.originName,
    required this.destName,
    required this.seats,
    this.fare,
  });

  @override
  State<_RidePostedDialogBody> createState() => _RidePostedDialogBodyState();
}

class _RidePostedDialogBodyState extends State<_RidePostedDialogBody> with SingleTickerProviderStateMixin {
  late final AnimationController _driveCtrl;
  late final Animation<double> _slideX;

  @override
  void initState() {
    super.initState();
    _driveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: false);
    _slideX = Tween<double>(begin: -0.9, end: 0.9).animate(
      CurvedAnimation(parent: _driveCtrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _driveCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final asset = _vehicleAssetForType(widget.vehicleType);
    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: MediaQuery.of(context).size.width * 0.88,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFFFFFF), Color(0xFFEAF5FF), Color(0xFFFFF5E8)],
            ),
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0047B3).withValues(alpha: 0.22),
                blurRadius: 28,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Animated road track with matching vehicle driving smoothly across!
              Container(
                height: 112,
                width: double.infinity,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  color: Colors.white,
                  border: Border.all(color: const Color(0xFFD6E8FF), width: 1.4),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 22,
                      child: Container(color: const Color(0xFF0D2E5E)),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 9,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: List.generate(
                          8,
                          (_) => Container(width: 18, height: 3, color: Colors.amberAccent),
                        ),
                      ),
                    ),
                    AnimatedBuilder(
                      animation: _slideX,
                      builder: (_, child) => Align(
                        alignment: Alignment(_slideX.value, 0.35),
                        child: child,
                      ),
                      child: Image.asset(
                        asset,
                        width: 126,
                        height: 82,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Icon(
                          widget.vehicleType.contains('bike')
                              ? Icons.two_wheeler_rounded
                              : Icons.directions_car_filled_rounded,
                          size: 62,
                          color: const Color(0xFF0052CC),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 8,
                      right: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF16A34A),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.check_circle_rounded, color: Colors.white, size: 13),
                            SizedBox(width: 4),
                            Text('LIVE', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'आपकी ${widget.vehicleLabel} राइड पोस्ट कर दी गई है!',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF0B254B),
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'सभी ChaloGo यूज़र्स के फ़ोन पर सूचना भेज दी गई है।',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: Color(0xFF536987), fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE0ECFA)),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.trip_origin_rounded, size: 16, color: Color(0xFF0052CC)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(widget.originName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.location_on_rounded, size: 16, color: Color(0xFFFF6B00)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(widget.destName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                    const Divider(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('खाली सीट: ${widget.seats}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF0B254B))),
                        if (widget.fare != null)
                          Text('अनुमानित: ₹${widget.fare!.round()}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF16A34A))),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0052CC),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  ),
                  child: const Text('शानदार! ठीक है', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Redesigned gorgeous Booking Request Success popup (replaces plain AlertDialog).
Future<void> showBookingRequestedDialog(
  BuildContext context, {
  required String driverName,
  required String originName,
  required String destName,
  required double totalAmount,
  String? startOtp,
  required VoidCallback onViewBookings,
}) async {
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'BookingRequested',
    transitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (ctx, _, __) => Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: MediaQuery.of(ctx).size.width * 0.88,
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFFFFFF), Color(0xFFE9F8F0), Color(0xFFEAF3FF)],
            ),
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0C6B37).withValues(alpha: 0.22),
                blurRadius: 28,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(colors: [Color(0xFF16A34A), Color(0xFF22C55E)]),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF16A34A).withValues(alpha: 0.35),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Icon(Icons.check_rounded, color: Colors.white, size: 42),
              ),
              const SizedBox(height: 14),
              const Text(
                'बुकिंग अनुरोध भेजा गया!',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF0B254B)),
              ),
              const SizedBox(height: 4),
              Text(
                'ड्राइवर $driverName को आपका अनुरोध मिल गया है।',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF526782)),
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFD8EBFF)),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.trip_origin_rounded, size: 17, color: Color(0xFF0052CC)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(originName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.location_on_rounded, size: 17, color: Color(0xFFE53935)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(destName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                    const Divider(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('अनुमानित किराया', style: TextStyle(fontSize: 11, color: AppTheme.textMuted, fontWeight: FontWeight.w600)),
                            Text('₹${totalAmount.toStringAsFixed(0)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF0052CC))),
                          ],
                        ),
                        if (startOtp != null && startOtp.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF4DE),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFFFC107)),
                            ),
                            child: Column(
                              children: [
                                const Text('START OTP', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFF9A5800))),
                                Text(startOtp, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 2, color: Color(0xFF7A4100))),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      ),
                      child: const Text('बंद करें', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        onViewBookings();
                      },
                      icon: const Icon(Icons.list_alt_rounded, size: 19),
                      label: const Text('मेरी बुकिंग देखें', style: TextStyle(fontWeight: FontWeight.w900)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0052CC),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
    transitionBuilder: (_, anim, __, child) => ScaleTransition(
      scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
      child: FadeTransition(opacity: anim, child: child),
    ),
  );
}

/// Eye-catching in-app popup when a driver receives a new ride booking request.
Future<void> showIncomingRideRequestDialog(
  BuildContext context, {
  required String title,
  required String body,
  required VoidCallback onOpenBookings,
}) async {
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'RideRequestAlert',
    transitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (ctx, _, __) => Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: MediaQuery.of(ctx).size.width * 0.88,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF063273), Color(0xFF006BD6)],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0047B3).withValues(alpha: 0.36),
                blurRadius: 28,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.18),
                ),
                child: const Icon(Icons.notifications_active_rounded, color: Colors.amberAccent, size: 32),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 18.5, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 6),
              Text(
                body,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.90), fontSize: 13.5, height: 1.35),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        backgroundColor: Colors.white.withValues(alpha: 0.16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                      ),
                      child: const Text('बाद में', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        onOpenBookings();
                      },
                      icon: const Icon(Icons.check_circle_rounded, size: 19),
                      label: const Text('अनुरोध देखें', style: TextStyle(fontWeight: FontWeight.w900)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.amberAccent,
                        foregroundColor: const Color(0xFF063273),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
    transitionBuilder: (_, anim, __, child) => ScaleTransition(
      scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
      child: FadeTransition(opacity: anim, child: child),
    ),
  );
}
