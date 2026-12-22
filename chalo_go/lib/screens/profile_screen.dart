import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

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
        title: Text(s.isHi ? 'बैकएंड सर्वर URL' : 'Backend Server URL'),
        content: TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'http://10.0.2.2:4000')),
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
      appBar: AppBar(title: Text(s.navProfile)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.all(16),
              leading: const CircleAvatar(
                radius: 28,
                backgroundColor: AppTheme.primaryGreen,
                child: Icon(Icons.person, color: Colors.white, size: 30),
              ),
              title: Text(u?.name ?? 'Chalo Go User', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              subtitle: Text('${u?.phone ?? ""}\n★ ${u?.ratingAvg ?? 5.0}'),
              isThreeLine: true,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.directions_car_outlined, color: AppTheme.primaryGreen),
                  title: Text(s.isHi ? 'मेरा वाहन पंजीकरण' : 'Register Vehicle'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _addVehicleDialog(context, s),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.badge_outlined, color: AppTheme.primaryGreen),
                  title: Text(s.isHi ? 'KYC / ड्राइविंग लाइसेंस सत्यापन' : 'KYC / Driving License'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => api.submitKycDoc('driving_license', 'UP3220261234567').then(
                        (_) => ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('दस्तावेज़ समीक्षा के लिए भेजा गया (Pending)!')),
                        ),
                      ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.language, color: AppTheme.primaryGreen),
                  title: Text(s.isHi ? 'भाषा (Language)' : 'Language'),
                  subtitle: Text(s.isHi ? 'हिंदी' : 'English'),
                  trailing: TextButton(
                    onPressed: () => api.setLanguage(s.isHi ? 'en' : 'hi'),
                    child: Text(s.isHi ? 'Switch to EN' : 'हिंदी चुनें'),
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.offline_bolt_outlined, color: AppTheme.saffron),
                  title: Text(s.isHi ? 'डेमो मोड' : 'Demo Mode'),
                  subtitle: Text(api.demoMode ? 'Offline prototype' : api.baseUrl, style: const TextStyle(fontSize: 11)),
                  value: api.demoMode,
                  onChanged: api.setDemoMode,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.dns_outlined, color: AppTheme.primaryGreen),
                  title: Text(s.isHi ? 'API सर्वर सेटिंग' : 'API Server Settings'),
                  subtitle: Text(api.baseUrl, style: const TextStyle(fontSize: 11)),
                  onTap: () => _serverDialog(context, s),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppTheme.danger, side: const BorderSide(color: AppTheme.danger)),
            onPressed: () => api.logout(),
            icon: const Icon(Icons.logout),
            label: Text(s.isHi ? 'लॉग आउट करें' : 'Log Out'),
          ),
          const SizedBox(height: 16),
          Text(
            s.isHi
                ? 'Chalo Go संस्करण 1.0 (22 दिसंबर 2026) — पायलट विकास संस्करण। वास्तविक संचालन से पहले कानूनी/परिवहन/भुगतान अनुपालन अनिवार्य है।'
                : 'Chalo Go v1.0 (22 Dec 2026) — Pilot build. Legal/transport/payment approvals required before commercial launch.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
          ),
        ],
      ),
    );
  }
}
