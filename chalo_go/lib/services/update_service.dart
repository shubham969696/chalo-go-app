import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';
import 'api_service.dart';

class AppUpdateInfo {
  final String currentVersion;
  final int currentBuild;
  final String latestVersion;
  final int latestBuild;
  final bool forceUpdate;
  final String apkUrl;
  final String releaseNotes;

  const AppUpdateInfo({
    required this.currentVersion,
    required this.currentBuild,
    required this.latestVersion,
    required this.latestBuild,
    required this.forceUpdate,
    required this.apkUrl,
    required this.releaseNotes,
  });

  bool get hasUpdate => latestBuild > currentBuild && apkUrl.trim().isNotEmpty;
}

/// Checks the live ChaloGo server for newer APK builds and prompts a 1-tap
/// in-place Android update (preserves login, bookings, and user data).
class UpdateService {
  static bool _promptedThisSession = false;

  static Future<AppUpdateInfo?> checkForUpdate(ApiService api) async {
    if (api.demoMode) return null;
    try {
      final info = await PackageInfo.fromPlatform();
      final currentBuild = int.tryParse(info.buildNumber) ?? 1;

      final uri = Uri.parse('${api.baseUrl}/api/app/version');
      final res = await http.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return null;

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      if (data['ok'] != true) return null;

      return AppUpdateInfo(
        currentVersion: info.version,
        currentBuild: currentBuild,
        latestVersion: data['latestVersion']?.toString() ?? info.version,
        latestBuild: (data['latestBuild'] as num?)?.toInt() ?? currentBuild,
        forceUpdate: data['forceUpdate'] == true,
        apkUrl: data['apkUrl']?.toString() ?? '',
        releaseNotes: data['releaseNotes']?.toString() ?? 'बग फ़िक्स और प्रदर्शन सुधार।',
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> checkAndPrompt(
    BuildContext context,
    ApiService api, {
    bool manual = false,
  }) async {
    if (!manual && _promptedThisSession) return;
    final update = await checkForUpdate(api);
    if (!context.mounted) return;

    if (update == null) {
      if (manual) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('अपडेट जाँच अभी उपलब्ध नहीं है।')),
        );
      }
      return;
    }

    if (!update.hasUpdate) {
      if (manual) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ आप पहले से नवीनतम वर्ज़न (v${update.currentVersion}) पर हैं!'),
            backgroundColor: AppTheme.primaryGreen,
          ),
        );
      }
      return;
    }

    _promptedThisSession = true;
    await showDialog<void>(
      context: context,
      barrierDismissible: !update.forceUpdate,
      builder: (ctx) => PopScope(
        canPop: !update.forceUpdate,
        child: AlertDialog(
          backgroundColor: AppTheme.surfaceBg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.lime,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.system_update_rounded, color: AppTheme.textDark, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'नया अपडेट उपलब्ध! v${update.latestVersion}',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FigmaPill(
                label: 'वर्तमान: v${update.currentVersion} (${update.currentBuild}) → नया: v${update.latestVersion} (${update.latestBuild})',
                background: AppTheme.softGreen,
                foreground: AppTheme.textDark,
              ),
              const SizedBox(height: 12),
              Text(
                update.releaseNotes,
                style: const TextStyle(fontSize: 13.5, color: AppTheme.textMuted, height: 1.4),
              ),
              const SizedBox(height: 12),
              const FigmaInfoBanner(
                icon: Icons.verified_user_outlined,
                text: 'अपडेट आपके मौजूदा ऐप के ऊपर ही इंस्टॉल होगा — लॉगिन और डेटा सुरक्षित रहेंगे।',
              ),
            ],
          ),
          actions: [
            if (!update.forceUpdate)
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('बाद में', style: TextStyle(color: AppTheme.textMuted)),
              ),
            FigmaPrimaryButton(
              label: 'अभी अपडेट करें',
              onPressed: () async {
                final uri = Uri.tryParse(update.apkUrl.trim());
                if (uri != null) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
                if (ctx.mounted && !update.forceUpdate) {
                  Navigator.pop(ctx);
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
