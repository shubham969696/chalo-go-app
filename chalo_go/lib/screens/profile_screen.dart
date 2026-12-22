import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

/// Exact Figma Profile screen (`2:206`: `01 / अकाउंट` -> `मेरी प्रोफ़ाइल`).
class ProfileScreen extends StatelessWidget {
  final ApiService api;
  const ProfileScreen({super.key, required this.api});

  void _addVehicleDialog(BuildContext context, AppStrings s) {
    final modelCtrl = TextEditingController();
    final regCtrl = TextEditingController();
    String type = 'car';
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
                DropdownMenuItem(value: 'bike', child: Text('Bike')),
                DropdownMenuItem(value: 'auto', child: Text('Auto')),
                DropdownMenuItem(value: 'car', child: Text('Car')),
                DropdownMenuItem(value: 'suv', child: Text('SUV')),
              ],
              onChanged: (v) => type = v ?? 'car',
              decoration: const InputDecoration(labelText: 'Vehicle Type'),
            ),
            const SizedBox(height: 8),
            TextField(controller: modelCtrl, decoration: const InputDecoration(labelText: 'Model (e.g. Swift Dzire)')),
            const SizedBox(height: 8),
            TextField(controller: regCtrl, decoration: const InputDecoration(labelText: 'Registration (UP32AB1234)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              try {
                await api.registerVehicle(type, modelCtrl.text.trim(), regCtrl.text.trim(), type == 'bike' ? 1 : 4);
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('वाहन सत्यापन के लिए भेजा गया!')));
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
              }
            },
            child: const Text('Save'),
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
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              api.setServerUrl(ctrl.text);
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(api.language);
    final u = api.user;
    return Scaffold(
      backgroundColor: AppTheme.surfaceBg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
          children: [
            FigmaTopBar(eyebrow: s.isHi ? '01  /  अकाउंट' : '01  /  Account'),
            const SizedBox(height: 16),
            Text(
              s.isHi ? 'मेरी प्रोफ़ाइल' : 'My Profile',
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: AppTheme.textDark),
            ),
            const SizedBox(height: 4),
            Text(
              s.isHi ? 'एक अकाउंट, कई भूमिकाएँ।' : 'One account, multiple roles.',
              style: const TextStyle(fontSize: 14, color: AppTheme.textMuted),
            ),
            const SizedBox(height: 18),

            // Top user summary card
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.cardBorder),
              ),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: AppTheme.softGreen,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.person_outline_rounded, color: AppTheme.textDark, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          u?.name ?? 'ChaloGo User',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${u?.phone ?? ""} · ${s.isHi ? "मोबाइल सत्यापित" : "Verified"}',
                          style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.arrow_forward_rounded, size: 18, color: AppTheme.textMuted),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Grouped menu card matching Figma `2:206`
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.cardBorder),
              ),
              child: Column(
                children: [
                  _MenuRow(
                    icon: Icons.directions_car_outlined,
                    title: s.isHi ? 'दस्तावेज़ और वाहन' : 'Documents & Vehicles',
                    subtitle: s.isHi ? 'पहचान, लाइसेंस, बीमा और वाहन' : 'ID, license, insurance & vehicle',
                    onTap: () => _addVehicleDialog(context, s),
                  ),
                  const Divider(height: 1, indent: 64, color: AppTheme.cardBorder),
                  _MenuRow(
                    icon: Icons.badge_outlined,
                    title: s.isHi ? 'KYC सत्यापन भेजें' : 'Submit KYC',
                    subtitle: s.isHi ? 'ड्राइविंग लाइसेंस समीक्षा के लिए' : 'Submit driving license for review',
                    onTap: () => api.submitKycDoc('driving_license', 'UP3220261234567').then(
                          (_) => ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('दस्तावेज़ समीक्षा के लिए भेजा गया (Pending)!')),
                          ),
                        ),
                  ),
                  const Divider(height: 1, indent: 64, color: AppTheme.cardBorder),
                  _MenuRow(
                    icon: Icons.help_outline_rounded,
                    title: s.isHi ? 'मदद और सुरक्षा' : 'Help & Safety',
                    subtitle: s.isHi ? 'शिकायत और यात्रा सहायता' : 'Disputes & trip support',
                    onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('ChaloGo सपोर्ट: आपात स्थिति में 112 पर कॉल करें।')),
                    ),
                  ),
                  const Divider(height: 1, indent: 64, color: AppTheme.cardBorder),
                  _MenuRow(
                    icon: Icons.language_rounded,
                    title: s.isHi ? 'भाषा बदलें' : 'Language',
                    subtitle: s.isHi ? 'हिंदी → English' : 'English → हिंदी',
                    onTap: () => api.setLanguage(s.isHi ? 'en' : 'hi'),
                  ),
                  const Divider(height: 1, indent: 64, color: AppTheme.cardBorder),
                  _MenuRow(
                    icon: Icons.system_update_rounded,
                    title: s.isHi ? 'ऐप अपडेट जाँचें' : 'Check for Updates',
                    subtitle: s.isHi ? 'नया वर्ज़न होने पर सीधे अपडेट करें' : 'Update in-place without losing data',
                    onTap: () => UpdateService.checkAndPrompt(context, api, manual: true),
                  ),
                  const Divider(height: 1, indent: 64, color: AppTheme.cardBorder),
                  _MenuRow(
                    icon: Icons.dns_outlined,
                    title: s.isHi ? 'सर्वर सेटिंग' : 'Server Settings',
                    subtitle: api.baseUrl,
                    onTap: () => _serverDialog(context, s),
                  ),
                  const Divider(height: 1, indent: 64, color: AppTheme.cardBorder),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                    secondary: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(color: AppTheme.softGreen, borderRadius: BorderRadius.circular(11)),
                      child: const Icon(Icons.offline_bolt_outlined, size: 19, color: AppTheme.textDark),
                    ),
                    title: Text(s.isHi ? 'डेमो मोड' : 'Demo Mode', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.textDark)),
                    subtitle: Text(api.demoMode ? 'Offline prototype' : 'Live server active', style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                    value: api.demoMode,
                    activeThumbColor: AppTheme.primaryGreen,
                    onChanged: api.setDemoMode,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.danger,
                side: const BorderSide(color: Color(0xFFF3C6C3)),
              ),
              onPressed: () => api.logout(),
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: Text(s.isHi ? 'लॉग आउट करें' : 'Log Out'),
            ),
            const SizedBox(height: 14),
            Text(
              s.isHi
                  ? 'ChaloGo v1.0 · पायलट संस्करण (उत्तर प्रदेश)'
                  : 'ChaloGo v1.0 · Pilot Build (Uttar Pradesh)',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _MenuRow({required this.icon, required this.title, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: AppTheme.softGreen, borderRadius: BorderRadius.circular(11)),
        child: Icon(icon, size: 19, color: AppTheme.textDark),
      ),
      title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.textDark)),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
      trailing: const Icon(Icons.arrow_forward_rounded, size: 16, color: AppTheme.textMuted),
      onTap: onTap,
    );
  }
}
