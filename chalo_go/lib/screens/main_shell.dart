import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../services/call_service.dart';
import '../services/notification_service.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ride_popups.dart';
import 'bookings_screen.dart';
import 'home_screen.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';
import 'wallet_screen.dart';

/// Liquid Glass Bottom Navigation Shell across all 4 tabs.
class MainShell extends StatefulWidget {
  final ApiService api;
  final VoidCallback? onSwitchToDriver;
  const MainShell({super.key, required this.api, this.onSwitchToDriver});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    NotificationService.onIncomingRideRequest = (item) {
      if (!mounted) return;
      showIncomingRideRequestDialog(
        context,
        title: item.title,
        body: item.body,
        onOpenBookings: () {
          if (!mounted) return;
          if (item.type == 'open_ride_request') {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => NotificationsScreen(api: widget.api)),
            );
          } else {
            setState(() => _index = 1);
          }
        },
      );
    };
    NotificationService.init(widget.api);
    CallService.startIncomingListener(() => context, widget.api);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) UpdateService.checkAndPrompt(context, widget.api);
    });
  }

  @override
  void dispose() {
    NotificationService.onIncomingRideRequest = null;
    NotificationService.stop();
    CallService.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.api.language);
    final screens = [
      HomeScreen(
        api: widget.api,
        onOpenBookings: () => setState(() => _index = 1),
        onOpenPayments: () => setState(() => _index = 2),
      ),
      BookingsScreen(api: widget.api),
      WalletScreen(api: widget.api),
      ProfileScreen(api: widget.api),
    ];

    final items = [
      (icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: s.isHi ? 'होम' : 'Home'),
      (icon: Icons.format_list_bulleted_rounded, activeIcon: Icons.format_list_bulleted_rounded, label: s.isHi ? 'बुकिंग' : 'Bookings'),
      (icon: Icons.account_balance_wallet_outlined, activeIcon: Icons.account_balance_wallet_rounded, label: s.isHi ? 'भुगतान' : 'Payments'),
      (icon: Icons.settings_outlined, activeIcon: Icons.settings_rounded, label: s.isHi ? 'सेटिंग्स' : 'Settings'),
    ];

    return Scaffold(
      extendBody: true,
      body: screens[_index],
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 7),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  color: Colors.white.withValues(alpha: 0.78),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.88), width: 1.3),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0A3A70).withValues(alpha: 0.12),
                      blurRadius: 22,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: List.generate(items.length, (i) {
                    final active = _index == i;
                    final item = items[i];
                    return Expanded(
                      child: InkWell(
                        onTap: () => setState(() => _index = i),
                        borderRadius: BorderRadius.circular(18),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                              decoration: BoxDecoration(
                                gradient: active
                                    ? const LinearGradient(colors: [Color(0xFF005BEA), Color(0xFF00B4FF)])
                                    : null,
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Icon(
                                active ? item.activeIcon : item.icon,
                                size: 20,
                                color: active ? Colors.white : AppTheme.textMuted,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              item.label,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                                color: active ? const Color(0xFF005BEA) : AppTheme.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
