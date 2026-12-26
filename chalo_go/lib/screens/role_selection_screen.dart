import 'package:material_ui/material_ui.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

/// Unified Single-App Role Gateway:
///   1. Book Ride (Customer App Experience)
///   2. Start Driving (Driver Partner App Experience)
class RoleSelectionScreen extends StatelessWidget {
  final ApiService api;
  final void Function(String role) onSelectRole; // 'customer' | 'driver'
  final VoidCallback? onBack;

  const RoleSelectionScreen({
    super.key,
    required this.api,
    required this.onSelectRole,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final isHi = api.language == 'hi';
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFCFEAFF), Color(0xFFF6FAFF), Color(0xFFFFF3E2)],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (onBack != null)
                  IconButton(
                    onPressed: onBack,
                    icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF0B254B)),
                    style: IconButton.styleFrom(backgroundColor: Colors.white),
                  ),
                const SizedBox(height: 18),
                Center(
                  child: Column(
                    children: [
                      RichText(
                        text: const TextSpan(
                          style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: -0.4),
                          children: [
                            TextSpan(text: 'Chalo', style: TextStyle(color: Color(0xFF0047B3))),
                            TextSpan(text: 'Go', style: TextStyle(color: Color(0xFFFF6B00))),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        isHi ? 'आप क्या करना चाहते हैं?' : 'How would you like to continue?',
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF0B254B)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isHi ? 'एक ही ऐप में यात्री और ड्राइवर पार्टनर दोनों!' : 'Customer & Driver Partner inside one app',
                        style: const TextStyle(fontSize: 12.5, color: AppTheme.textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                _RoleCard(
                  title: isHi ? 'Book Ride (यात्री)' : 'Book Ride',
                  subtitle: isHi ? 'कार, बाइक, ऑटो, ई-रिक्शा या पार्सल बुक करें' : 'Book car, bike, auto, e-rickshaw or parcel',
                  badge: isHi ? 'ग्राहक मोड' : 'CUSTOMER',
                  colors: const [Color(0xFF0047D1), Color(0xFF007BFF)],
                  assetPath: 'assets/images/vehicle_sedan.png',
                  fallbackIcon: Icons.directions_car_filled_rounded,
                  onTap: () => onSelectRole('customer'),
                ),
                const SizedBox(height: 16),
                _RoleCard(
                  title: isHi ? 'Start Driving (ड्राइवर)' : 'Start Driving',
                  subtitle: isHi ? 'अपनी बाइक/कार/ऑटो से राइड दें और रोज़ कमाएँ' : 'Drive with your bike/car/auto & earn daily',
                  badge: isHi ? 'पार्टनर मोड' : 'DRIVER PARTNER',
                  colors: const [Color(0xFFFF6B00), Color(0xFFFF9E1B)],
                  assetPath: 'assets/images/vehicle_bike.png',
                  fallbackIcon: Icons.two_wheeler_rounded,
                  onTap: () => onSelectRole('driver'),
                ),
                const Spacer(),
                Center(
                  child: Text(
                    isHi ? 'सुरक्षित · सरल · Admin द्वारा नियंत्रित' : 'Safe · Simple · Live Connected',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF536987)),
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

class _RoleCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String badge;
  final List<Color> colors;
  final String assetPath;
  final IconData fallbackIcon;
  final VoidCallback onTap;

  const _RoleCard({
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.colors,
    required this.assetPath,
    required this.fallbackIcon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
          boxShadow: [
            BoxShadow(
              color: colors.first.withValues(alpha: 0.30),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      badge,
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(title, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  Text(subtitle, style: TextStyle(color: Colors.white.withValues(alpha: 0.90), fontSize: 12.2, height: 1.3)),
                  const SizedBox(height: 10),
                  const Row(
                    children: [
                      Text('आगे बढ़ें', style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w900)),
                      SizedBox(width: 5),
                      Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 18),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: 96,
              height: 84,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Image.asset(
                assetPath,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => Icon(fallbackIcon, size: 48, color: colors.first),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
