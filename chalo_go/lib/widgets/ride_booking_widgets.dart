import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

/// Immutable ride category option mapped directly to backend fare calculation types.
class VehicleCategoryOption {
  final String id;
  final String apiVehicleType; // Matches backend config.fare.ride.perKmByVehicle
  final String name;
  final String subtitle;
  final int seats;
  final double avgSpeedKmh;
  final String assetPath;
  final String? badge;
  final IconData fallbackIcon;

  const VehicleCategoryOption({
    required this.id,
    required this.apiVehicleType,
    required this.name,
    required this.subtitle,
    required this.seats,
    required this.avgSpeedKmh,
    required this.assetPath,
    this.badge,
    required this.fallbackIcon,
  });
}

const List<VehicleCategoryOption> kCarRideCategories = [
  VehicleCategoryOption(
    id: 'mini',
    apiVehicleType: 'mini',
    name: 'ChaloGo Mini',
    subtitle: 'Economy · 4 Seater',
    seats: 4,
    avgSpeedKmh: 38,
    assetPath: 'assets/images/vehicle_mini.png',
    badge: 'Most Popular',
    fallbackIcon: Icons.directions_car_filled_rounded,
  ),
  VehicleCategoryOption(
    id: 'sedan',
    apiVehicleType: 'sedan',
    name: 'ChaloGo Sedan',
    subtitle: 'Comfort · 4 Seater',
    seats: 4,
    avgSpeedKmh: 40,
    assetPath: 'assets/images/vehicle_sedan.png',
    fallbackIcon: Icons.directions_car_rounded,
  ),
  VehicleCategoryOption(
    id: 'xl',
    apiVehicleType: 'xl',
    name: 'ChaloGo XL',
    subtitle: 'SUV · 6 Seater',
    seats: 6,
    avgSpeedKmh: 36,
    assetPath: 'assets/images/vehicle_xl.png',
    fallbackIcon: Icons.airport_shuttle_rounded,
  ),
  VehicleCategoryOption(
    id: 'premium',
    apiVehicleType: 'premium',
    name: 'ChaloGo Premium',
    subtitle: 'Luxury Ride · 4 Seater',
    seats: 4,
    avgSpeedKmh: 42,
    assetPath: 'assets/images/vehicle_premium.png',
    fallbackIcon: Icons.local_taxi_rounded,
  ),
];

const List<VehicleCategoryOption> kBikeRideCategories = [
  VehicleCategoryOption(
    id: 'bike',
    apiVehicleType: 'bike',
    name: 'ChaloGo Bike',
    subtitle: 'Fast & Affordable · 1 Seater',
    seats: 1,
    avgSpeedKmh: 42,
    assetPath: 'assets/images/vehicle_bike.png',
    badge: 'Fastest',
    fallbackIcon: Icons.two_wheeler_rounded,
  ),
  VehicleCategoryOption(
    id: 'bike_plus',
    apiVehicleType: 'bike_plus',
    name: 'ChaloGo Bike Plus',
    subtitle: 'Extra Comfort Scooter · 1 Seater',
    seats: 1,
    avgSpeedKmh: 40,
    assetPath: 'assets/images/vehicle_bike_plus.png',
    fallbackIcon: Icons.electric_scooter_rounded,
  ),
];

/// Renders a crisp 3D asset cropped from the user's icon pack, with safe fallback.
class ChaloGo3DIcon extends StatelessWidget {
  final String assetPath;
  final IconData fallback;
  final double size;
  final Color fallbackColor;

  const ChaloGo3DIcon({
    super.key,
    required this.assetPath,
    required this.fallback,
    this.size = 26,
    this.fallbackColor = const Color(0xFF006BD6),
  });

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      assetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => Icon(fallback, size: size * 0.85, color: fallbackColor),
    );
  }
}

/// Three-tab Service Switcher: Car Ride | Bike Ride | Parcel
class BookingServiceTabs extends StatelessWidget {
  final int activeIndex; // 0 = Car, 1 = Bike, 2 = Parcel
  final ValueChanged<int> onChanged;

  const BookingServiceTabs({
    super.key,
    required this.activeIndex,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tabs = [
      (label: 'Car Ride', icon: Icons.directions_car_filled_rounded, asset: 'assets/images/icons/icon_car.png'),
      (label: 'Bike Ride', icon: Icons.two_wheeler_rounded, asset: 'assets/images/icons/icon_bike.png'),
      (label: 'Parcel', icon: Icons.inventory_2_rounded, asset: 'assets/images/icons/icon_parcel.png'),
    ];
    return Row(
      children: List.generate(tabs.length, (i) {
        final active = activeIndex == i;
        final t = tabs[i];
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: i < 2 ? 8 : 0),
            child: GestureDetector(
              onTap: () => onChanged(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                decoration: BoxDecoration(
                  gradient: active
                      ? const LinearGradient(
                          colors: [Color(0xFF005BEA), Color(0xFF007BFF)],
                        )
                      : null,
                  color: active ? null : Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: active ? Colors.transparent : const Color(0xFFE3ECFA),
                    width: 1.2,
                  ),
                  boxShadow: active
                      ? [
                          BoxShadow(
                            color: const Color(0xFF005BEA).withValues(alpha: 0.28),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.03),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (active)
                      Icon(t.icon, size: 19, color: Colors.white)
                    else
                      ChaloGo3DIcon(
                        assetPath: t.asset,
                        fallback: t.icon,
                        size: 20,
                        fallbackColor: const Color(0xFF042B5E),
                      ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        t.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: active ? Colors.white : const Color(0xFF0E2A47),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

/// Ola/Uber-style selectable Vehicle Card displaying real dynamic backend fare & ETA.
class VehicleOptionCard extends StatelessWidget {
  final VehicleCategoryOption option;
  final bool selected;
  final double? fareAmount;
  final bool loadingFare;
  final int? etaMin;
  final VoidCallback onTap;

  const VehicleOptionCard({
    super.key,
    required this.option,
    required this.selected,
    required this.fareAmount,
    required this.loadingFare,
    required this.etaMin,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(bottom: 10),
        padding: EdgeInsets.fromLTRB(10, option.badge != null ? 16 : 10, 12, 10),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFF3F8FF) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? const Color(0xFF006BD6) : const Color(0xFFE6EDF7),
            width: selected ? 1.8 : 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: selected
                  ? const Color(0xFF006BD6).withValues(alpha: 0.14)
                  : Colors.black.withValues(alpha: 0.04),
              blurRadius: selected ? 14 : 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (option.badge != null)
              Positioned(
                top: -24,
                left: -2,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF005BEA), Color(0xFF007BFF)]),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.workspace_premium_rounded, color: Colors.white, size: 12),
                      const SizedBox(width: 3),
                      Text(
                        option.badge!,
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
              ),
            Row(
              children: [
                // Studio vehicle image
                SizedBox(
                  width: 84,
                  height: 54,
                  child: Image.asset(
                    option.assetPath,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => Icon(
                      option.fallbackIcon,
                      size: 40,
                      color: const Color(0xFF006BD6),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // Name, Subtitle & Seat Capacity
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        option.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF0C1E33),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        option.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          const Icon(Icons.person_rounded, size: 13.5, color: Color(0xFF006BD6)),
                          const SizedBox(width: 3),
                          Text(
                            '${option.seats}',
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF042B5E)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                // Dynamic Live Fare & ETA
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (loadingFare)
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF006BD6)),
                      )
                    else
                      Text(
                        fareAmount != null ? '₹${fareAmount!.round()}' : '—',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF0C1E33),
                        ),
                      ),
                    const SizedBox(height: 2),
                    Text(
                      etaMin != null ? '~ $etaMin min' : 'चुनें रूट',
                      style: const TextStyle(fontSize: 11, color: AppTheme.textMuted, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(width: 10),
                // Selection Radio Indicator
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? const Color(0xFF006BD6) : const Color(0xFFC1CEE0),
                      width: 2,
                    ),
                  ),
                  child: selected
                      ? Center(
                          child: Container(
                            width: 11,
                            height: 11,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(0xFF006BD6),
                            ),
                          ),
                        )
                      : null,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Crisp floating label marker for Pickup (green) or Destination (red) on the map.
class RoutePinMarker extends StatelessWidget {
  final String label;
  final bool isPickup;

  const RoutePinMarker({
    super.key,
    required this.label,
    required this.isPickup,
  });

  @override
  Widget build(BuildContext context) {
    final pinColor = isPickup ? const Color(0xFF1DB954) : const Color(0xFFE53935);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.location_on_rounded, color: pinColor, size: 34, shadows: const [
          Shadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2)),
        ]),
        Container(
          constraints: const BoxConstraints(maxWidth: 110),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))],
          ),
          child: Text(
            label.split(',').first.trim(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF0C1E33)),
          ),
        ),
      ],
    );
  }
}
