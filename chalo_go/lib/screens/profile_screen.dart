import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';
import 'kyc_documents_screen.dart';
import 'profile_manage_screen.dart';

/// Liquid Glass Settings & Account Hub (Profile Manage, Photo, Ola/Uber KYC, Vehicles, Updates).
class ProfileScreen extends StatelessWidget {
  final ApiService api;
  const ProfileScreen({super.key, required this.api});

  void _addVehicleDialog(BuildContext context, AppStrings s) {
    final modelCtrl = TextEditingController();
    final regCtrl = TextEditingController();
    String type = 'bike';
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.surfaceBg,
        title: Text(s.isHi ? 'वाहन जोड़ें' : 'Add Vehicle'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: type,
              items: const [
                DropdownMenuItem(value: 'bike', child: Text('Bike (बाइक)')),
                DropdownMenuItem(value: 'auto', child: Text('Auto (ऑटो)')),
                DropdownMenuItem(value: 'car', child: Text('Car (कार)')),
                DropdownMenuItem(value: 'suv', child: Text('SUV')),
              ],
              onChanged: (v) => type = v ?? 'bike',
              decoration: const InputDecoration(labelText: 'वाहन प्रकार'),
            ),
            const SizedBox(height: 8),
            TextField(controller: modelCtrl, decoration: const InputDecoration(labelText: 'मॉडल (जैसे: Honda Shine / Swift)')),
            const SizedBox(height: 8),
            TextField(controller: regCtrl, decoration: const InputDecoration(labelText: 'रजिस्ट्रेशन (UP32AB1234)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('रद्द')),
          ElevatedButton(
            onPressed: () async {
              try {
                await api.registerVehicle(type, modelCtrl.text.trim(), regCtrl.text.trim(), type == 'bike' ? 1 : 4);
                if (!context.mounted) return;
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('वाहन सत्यापन के लिए जोड़ दिया गया! ✅'), backgroundColor: Color(0xFF006BD6)),
                );
              } catch (e) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
              }
            },
            child: const Text('सहेजें'),
          ),
        ],
      ),
    );
  }

  void _serverDialog(BuildContext context, AppStrings s) {
    final ctrl = TextEditingController(text: api.baseUrl);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.surfaceBg,
        title: Text(s.isHi ? 'बैकएंड सर्वर URL' : 'Backend Server URL'),
        content: TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'https://chalo-go-api.onrender.com')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('रद्द')),
          ElevatedButton(
            onPressed: () {
              api.setServerUrl(ctrl.text);
              Navigator.pop(context);
            },
            child: const Text('सहेजें'),
          ),
        ],
      ),
    );
  }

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
              FigmaTopBar(eyebrow: s.isHi ? '01  /  सेटिंग्स और अकाउंट' : '01  /  Settings & Account'),
              const SizedBox(height: 12),
              Text(
                s.isHi ? 'सेटिंग्स और प्रोफ़ाइल' : 'Settings & Profile',
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: AppTheme.textDark),
              ),
              const SizedBox(height: 14),

              // Profile Summary Hero Card with real photo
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
                            '${u?.email ?? phoneDisplay}',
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
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF006BD6).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text('एडिट', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF006BD6))),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Grouped Settings Menu in Liquid Glass
              LiquidGlassCard(
                radius: 22,
                opacity: 0.78,
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _GlassMenuRow(
                      icon: Icons.manage_accounts_rounded,
                      iconColor: const Color(0xFF006BD6),
                      title: 'प्रोफ़ाइल मैनेज करें (फ़ोटो व जानकारी)',
                      subtitle: 'प्रोफ़ाइल फ़ोटो, नाम, नंबर और लिंग बदलें',
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileManageScreen(api: api))),
                    ),
                    const Divider(height: 1, indent: 64, color: AppTheme.cardBorder),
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
                      onTap: () => _addVehicleDialog(context, s),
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
                    const Divider(height: 1, indent: 64, color: AppTheme.cardBorder),
                    _GlassMenuRow(
                      icon: Icons.help_outline_rounded,
                      iconColor: AppTheme.danger,
                      title: s.isHi ? 'मदद और सुरक्षा (SOS 112)' : 'Help & Safety',
                      subtitle: 'शिकायत और आपात यात्रा सहायता',
                      onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('ChaloGo सपोर्ट: आपात स्थिति में 112 पर कॉल करें।')),
                      ),
                    ),
                    const Divider(height: 1, indent: 64, color: AppTheme.cardBorder),
                    _GlassMenuRow(
                      icon: Icons.dns_outlined,
                      iconColor: AppTheme.textMuted,
                      title: s.isHi ? 'सर्वर सेटिंग' : 'Server Settings',
                      subtitle: api.baseUrl,
                      onTap: () => _serverDialog(context, s),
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
                'ChaloGo v1.0 · लाइव संस्करण (उत्तर प्रदेश)',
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
