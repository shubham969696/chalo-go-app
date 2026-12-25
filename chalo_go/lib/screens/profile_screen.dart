import 'package:material_ui/material_ui.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';
import 'add_vehicle_screen.dart';
import 'help_safety_screen.dart';
import 'kyc_documents_screen.dart';
import 'profile_manage_screen.dart';

/// Clean Liquid Glass Settings Hub:
/// - Profile editing ONLY via the top card's `एडिट` button (duplicate row removed!)
/// - Server Settings removed completely from app UI!
/// - Upgraded Vehicle Manager + Bharat Taxi–style Help & Safety Center!
class ProfileScreen extends StatelessWidget {
  final ApiService api;
  const ProfileScreen({super.key, required this.api});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(api.language);
    final u = api.user;
    final phoneDisplay = (u?.phone ?? '').startsWith('pending:') ? 'मोबाइल जोड़ें' : (u?.phone ?? '');

    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 100),
            children: [
              FigmaTopBar(eyebrow: s.isHi ? '01  /  सेटिंग्स' : '01  /  Settings'),
              const SizedBox(height: 12),
              Text(
                s.isHi ? 'सेटिंग्स और अकाउंट' : 'Settings & Account',
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: AppTheme.textDark),
              ),
              const SizedBox(height: 14),

              // Top Profile Card — ONLY place to open Profile Manage (`एडिट`)
              LiquidGlassCard(
                radius: 24,
                opacity: 0.80,
                padding: const EdgeInsets.all(15),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileManageScreen(api: api))),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(2.5),
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(colors: [Color(0xFF006BD6), Color(0xFFFF9800)]),
                      ),
                      child: buildUserAvatar(u?.photoUrl, radius: 28),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            u?.name ?? 'ChaloGo User',
                            style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            u?.email ?? phoneDisplay,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                          ),
                          if (phoneDisplay.isNotEmpty)
                            Text(phoneDisplay, style: const TextStyle(fontSize: 11.5, color: Color(0xFF006BD6), fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFF005BEA), Color(0xFF00B4FF)]),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text('एडिट', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Clean Liquid Glass Settings Menu (NO duplicate profile manage, NO server settings!)
              LiquidGlassCard(
                radius: 22,
                opacity: 0.78,
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _GlassMenuRow(
                      icon: Icons.verified_user_rounded,
                      iconColor: const Color(0xFFFF7A00),
                      title: 'KYC और गाड़ी के कागज़ अपलोड करें',
                      subtitle: 'आधार, DL, RC, बीमा और बाइक/गाड़ी की फ़ोटो',
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => KycDocumentsScreen(api: api))),
                    ),
                    const Divider(height: 1, indent: 64, color: AppTheme.cardBorder),
                    _GlassMenuRow(
                      icon: Icons.two_wheeler_rounded,
                      iconColor: AppTheme.emerald,
                      title: 'मेरा वाहन जोड़ें',
                      subtitle: 'बाइक, ऑटो, कार या SUV रजिस्टर करें',
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddVehicleScreen(api: api))),
                    ),
                    const Divider(height: 1, indent: 64, color: AppTheme.cardBorder),
                    _GlassMenuRow(
                      icon: Icons.shield_rounded,
                      iconColor: const Color(0xFFC62828),
                      title: 'मदद और सुरक्षा',
                      subtitle: 'SOS 112, महिला हेल्पलाइन 1091, शिकायत केंद्र',
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HelpSafetyScreen(api: api))),
                    ),
                    const Divider(height: 1, indent: 64, color: AppTheme.cardBorder),
                    _GlassMenuRow(
                      icon: Icons.language_rounded,
                      iconColor: const Color(0xFF006BD6),
                      title: s.isHi ? 'भाषा बदलें' : 'Language',
                      subtitle: s.isHi ? 'हिंदी → English' : 'English → हिंदी',
                      onTap: () => api.setLanguage(s.isHi ? 'en' : 'hi'),
                    ),
                    const Divider(height: 1, indent: 64, color: AppTheme.cardBorder),
                    _GlassMenuRow(
                      icon: Icons.system_update_rounded,
                      iconColor: AppTheme.primaryGreen,
                      title: s.isHi ? 'ऐप अपडेट जाँचें' : 'Check for Updates',
                      subtitle: 'नया वर्ज़न होने पर सीधे अपडेट करें',
                      onTap: () => UpdateService.checkAndPrompt(context, api, manual: true),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.78),
                  foregroundColor: AppTheme.danger,
                  side: const BorderSide(color: Color(0xFFF3C6C3)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  minimumSize: const Size(double.infinity, 48),
                ),
                onPressed: () => api.logout(),
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: Text(s.isHi ? 'लॉग आउट करें' : 'Log Out', style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 12),
              const Text(
                'ChaloGo v1.0 · उत्तर प्रदेश',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GlassMenuRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _GlassMenuRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: iconColor.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, size: 20, color: iconColor),
      ),
      title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
      trailing: const Icon(Icons.chevron_right_rounded, size: 19, color: AppTheme.textMuted),
      onTap: onTap,
    );
  }
}
