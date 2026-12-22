import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import 'find_ride_screen.dart';
import 'offer_ride_screen.dart';
import 'send_parcel_screen.dart';
import 'deliver_parcel_screen.dart';

class HomeScreen extends StatelessWidget {
  final ApiService api;
  final VoidCallback onOpenBookings;

  const HomeScreen({super.key, required this.api, required this.onOpenBookings});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(api.language);
    final name = api.user?.name ?? (s.isHi ? 'मित्र' : 'Friend');

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Chalo Go', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            Text(s.tagline, style: const TextStyle(fontSize: 11, color: Color(0xFFD7EFE4))),
          ],
        ),
        actions: [
          if (api.demoMode)
            Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.saffron,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text('DEMO', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Greeting banner
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppTheme.primaryGreen, AppTheme.emerald],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.isHi ? 'नमस्ते, $name!' : 'Hello, $name!',
                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  s.isHi
                      ? 'आज आप सफ़र करना चाहते हैं या पार्सल भेजना/पहुँचाना चाहते हैं?'
                      : 'Need a ride or sending/delivering a parcel today?',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    Chip(
                      label: Text(
                        s.isHi ? 'लखनऊ ↔ बाराबंकी' : 'Lucknow ↔ Barabanki',
                        style: const TextStyle(fontSize: 11, color: AppTheme.primaryGreen, fontWeight: FontWeight.w600),
                      ),
                      backgroundColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                    ),
                    Chip(
                      label: Text(
                        s.isHi ? 'लखनऊ ↔ कानपुर' : 'Lucknow ↔ Kanpur',
                        style: const TextStyle(fontSize: 11, color: AppTheme.primaryGreen, fontWeight: FontWeight.w600),
                      ),
                      backgroundColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            s.isHi ? 'मुख्य सेवाएँ' : 'Core Services',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.textDark),
          ),
          const SizedBox(height: 10),
          // 4 Main Options Grid (PDF Section 3)
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.04,
            children: [
              _ActionCard(
                icon: Icons.search_rounded,
                color: AppTheme.primaryGreen,
                bg: AppTheme.softGreen,
                title: s.findRide,
                subtitle: s.findRideSub,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FindRideScreen(api: api))),
              ),
              _ActionCard(
                icon: Icons.add_road_rounded,
                color: AppTheme.emerald,
                bg: const Color(0xFFE7F5F0),
                title: s.offerRide,
                subtitle: s.offerRideSub,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OfferRideScreen(api: api))),
              ),
              _ActionCard(
                icon: Icons.inventory_2_rounded,
                color: AppTheme.saffron,
                bg: AppTheme.softSaffron,
                title: s.sendParcel,
                subtitle: s.sendParcelSub,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SendParcelScreen(api: api))),
              ),
              _ActionCard(
                icon: Icons.local_shipping_rounded,
                color: const Color(0xFF1E5F74),
                bg: const Color(0xFFE6F2F6),
                title: s.deliverParcel,
                subtitle: s.deliverParcelSub,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DeliverParcelScreen(api: api))),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Card(
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: AppTheme.softGreen,
                child: Icon(Icons.verified_user_outlined, color: AppTheme.primaryGreen),
              ),
              title: Text(
                s.isHi ? 'पारदर्शी किराया और सुरक्षित OTP' : 'Transparent Fare & OTP Safety',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              subtitle: Text(
                s.isHi
                    ? 'बुकिंग से पहले कुल किराया, कमीशन और कमाई साफ़ दिखती है। पिकअप/डिलीवरी OTP अनिवार्य है।'
                    : 'Fare, commission and earning shown upfront. OTP verifies ride & parcel handovers.',
                style: const TextStyle(fontSize: 12),
              ),
              trailing: const Icon(Icons.arrow_forward_ios, size: 14),
              onTap: onOpenBookings,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const Icon(Icons.shield_outlined, color: AppTheme.saffron),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      s.isHi
                          ? 'संस्करण 1.0 (पायलट): 1 पार्सल = 1 कैरियर = सीधा पिकअप से ड्रॉप।'
                          : 'v1.0 Pilot Rule: 1 Parcel = 1 Carrier = Direct Pickup to Drop.',
                      style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                    ),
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

class _ActionCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color bg;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ActionCard({
    required this.icon,
    required this.color,
    required this.bg,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.cardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: color, size: 26),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                const SizedBox(height: 3),
                Text(subtitle, style: const TextStyle(fontSize: 11, color: AppTheme.textMuted), maxLines: 2),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
