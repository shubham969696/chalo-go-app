import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../services/notification_service.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
import 'bookings_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';
import 'wallet_screen.dart';

/// Exact Figma Bottom Navigation Bar (`2:281`):
/// White bar, lime pill (#DDF593) behind active icon, bold dark label (#152C24).
class MainShell extends StatefulWidget {
  final ApiService api;
  const MainShell({super.key, required this.api});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    NotificationService.init(widget.api);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) UpdateService.checkAndPrompt(context, widget.api);
    });
  }

  @override
  void dispose() {
    NotificationService.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.api.language);
    final screens = [
      HomeScreen(api: widget.api, onOpenBookings: () => setState(() => _index = 1)),
      BookingsScreen(api: widget.api),
      WalletScreen(api: widget.api),
      ProfileScreen(api: widget.api),
    ];

    final items = [
      (icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: s.isHi ? 'होम' : 'Home'),
      (icon: Icons.format_list_bulleted_rounded, activeIcon: Icons.format_list_bulleted_rounded, label: s.isHi ? 'बुकिंग' : 'Bookings'),
      (icon: Icons.account_balance_wallet_outlined, activeIcon: Icons.account_balance_wallet_rounded, label: s.isHi ? 'भुगतान' : 'Payments'),
      (icon: Icons.person_outline_rounded, activeIcon: Icons.person_rounded, label: s.isHi ? 'प्रोफ़ाइल' : 'Profile'),
    ];

    return Scaffold(
      body: screens[_index],
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppTheme.cardBorder, width: 0.8)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            child: Row(
              children: List.generate(items.length, (i) {
                final active = _index == i;
                final item = items[i];
                return Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _index = i),
                    borderRadius: BorderRadius.circular(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                          decoration: BoxDecoration(
                            color: active ? AppTheme.lime : Colors.transparent,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Icon(
                            active ? item.activeIcon : item.icon,
                            size: 20,
                            color: active ? AppTheme.textDark : AppTheme.textMuted,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                            color: active ? AppTheme.textDark : AppTheme.textMuted,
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
    );
  }
}
