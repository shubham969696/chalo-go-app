import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';
import 'deliver_parcel_screen.dart';
import 'find_ride_screen.dart';
import 'live_map_screen.dart';
import 'offer_ride_screen.dart';
import 'send_parcel_screen.dart';

/// Exact Figma Home screen (`2:130`).
class HomeScreen extends StatelessWidget {
  final ApiService api;
  final VoidCallback onOpenBookings;

  const HomeScreen({super.key, required this.api, required this.onOpenBookings});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(api.language);

    return Scaffold(
      backgroundColor: AppTheme.surfaceBg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 20),
          children: [
            // Top wordmark + UP pilot pill
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const ChaloGoWordmark(fontSize: 22),
                FigmaPill(
                  label: api.demoMode
                      ? 'DEMO · उत्तर प्रदेश'
                      : (s.isHi ? 'पायलट · उत्तर प्रदेश' : 'Pilot · UP'),
                  background: api.demoMode ? AppTheme.warningBg : AppTheme.softGreen,
                  foreground: api.demoMode ? AppTheme.warningText : AppTheme.textDark,
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Signature Dark Forest Green Route Hero Card (`2:231`)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 17, 16, 14),
              decoration: BoxDecoration(
                color: AppTheme.primaryGreen,
                borderRadius: BorderRadius.circular(21),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.isHi ? 'राइड  /  पार्सल' : 'RIDE  /  PARCEL',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.lime,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    s.isHi ? 'चलो साथ, आगे बढ़ें!' : 'Move together, go further!',
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    s.isHi ? 'एक ही रास्ता। कई काम।' : 'One route. Multiple possibilities.',
                    style: const TextStyle(fontSize: 13, color: AppTheme.heroSubtext),
                  ),
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => LiveMapScreen.explore(api)),
                    ),
                    borderRadius: BorderRadius.circular(16),
                    child: Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        const FigmaSchematicRouteMap(height: 76),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4, right: 2),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: AppTheme.lime,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.map_rounded, size: 13, color: AppTheme.textDark),
                                const SizedBox(width: 4),
                                Text(
                                  s.isHi ? 'लाइव मैप खोलें' : 'Open Live Map',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Four Services section (`2:243`)
            Text(
              s.isHi ? 'आज क्या करना है?' : 'What would you like to do?',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppTheme.textDark),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _FigmaServiceTile(
                    background: AppTheme.lime,
                    icon: Icons.directions_car_filled_rounded,
                    title: s.isHi ? 'राइड खोजें' : 'Find Ride',
                    subtitle: s.isHi ? 'अपने रूट पर सीट पाएँ' : 'Match a seat on route',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FindRideScreen(api: api))),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: _FigmaServiceTile(
                    background: AppTheme.softGreen,
                    icon: Icons.add_rounded,
                    title: s.isHi ? 'राइड दें' : 'Offer Ride',
                    subtitle: s.isHi ? 'खाली सीट साझा करें' : 'Share empty seats',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OfferRideScreen(api: api))),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            Row(
              children: [
                Expanded(
                  child: _FigmaServiceTile(
                    background: AppTheme.softGreen,
                    icon: Icons.inventory_2_outlined,
                    title: s.isHi ? 'पार्सल भेजें' : 'Send Parcel',
                    subtitle: s.isHi ? 'सीधी पिकअप और डिलीवरी' : 'Direct pickup & drop',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SendParcelScreen(api: api))),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: _FigmaServiceTile(
                    background: AppTheme.sageOlive,
                    icon: Icons.alt_route_rounded,
                    title: s.isHi ? 'पार्सल पहुँचाएँ' : 'Deliver Parcel',
                    subtitle: s.isHi ? 'अपने रूट पर अनुरोध पाएँ' : 'Requests on your route',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DeliverParcelScreen(api: api))),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Recent activity card (`2:271`)
            InkWell(
              onTap: onOpenBookings,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.cardBorder),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: AppTheme.softGreen,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.schedule_rounded, size: 19, color: AppTheme.textDark),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.isHi ? 'हाल की बुकिंग' : 'Recent Bookings',
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.textDark),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            s.isHi ? 'लखनऊ ↔ बाराबंकी · सभी स्थिति देखें' : 'Lucknow ↔ Barabanki · View status',
                            style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward_rounded, size: 18, color: AppTheme.textMuted),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FigmaServiceTile extends StatelessWidget {
  final Color background;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _FigmaServiceTile({
    required this.background,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: 118,
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 19, color: AppTheme.textDark),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
