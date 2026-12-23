import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

/// Dual Call Options matching user request:
///  1. Free In-App Voice Call (Jitsi Meet WebRTC audio room — keeps mobile number private!)
///  2. Direct SIM Phone Call (`tel:<phone>`)
class CallHelper {
  static Future<void> showCallOptions(
    BuildContext context, {
    required String bookingId,
    required String otherName,
    String? otherPhone,
  }) async {
    final safeRoom = 'chalogo-${bookingId.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')}';
    final cleanPhone = otherPhone != null && !otherPhone.startsWith('pending:')
        ? otherPhone.trim()
        : null;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(14),
        child: LiquidGlassCard(
          radius: 26,
          opacity: 0.90,
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: const Color(0xFF006BD6).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(Icons.call_rounded, color: Color(0xFF006BD6)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$otherName से बात करें',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                        ),
                        const Text(
                          'कॉल का तरीका चुनें',
                          style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Option 1: In-app free voice call room (WebRTC)
              _CallOptionTile(
                icon: Icons.headset_mic_rounded,
                iconBg: const Color(0xFF006BD6),
                title: 'इन-ऐप वॉइस कॉल (फ्री इंटरनेट कॉल)',
                subtitle: 'मोबाइल नंबर गोपनीय रहेगा — सुरक्षित ऑडियो कॉल रूम',
                onTap: () async {
                  Navigator.pop(ctx);
                  final uri = Uri.parse(
                    'https://meet.jit.si/$safeRoom#config.startWithVideoMuted=true&config.prejoinPageEnabled=false',
                  );
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                },
              ),
              const SizedBox(height: 10),
              // Option 2: Direct phone number call
              _CallOptionTile(
                icon: Icons.phone_forwarded_rounded,
                iconBg: AppTheme.primaryGreen,
                title: 'फ़ोन नंबर से सीधी कॉल',
                subtitle: cleanPhone != null ? '$cleanPhone पर अपने सिम से कॉल करें' : 'दूसरी पार्टी का मोबाइल नंबर उपलब्ध नहीं है',
                enabled: cleanPhone != null && cleanPhone.isNotEmpty,
                onTap: () async {
                  Navigator.pop(ctx);
                  if (cleanPhone == null || cleanPhone.isEmpty) return;
                  final uri = Uri(scheme: 'tel', path: cleanPhone);
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CallOptionTile extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final String title;
  final String subtitle;
  final bool enabled;
  final VoidCallback onTap;

  const _CallOptionTile({
    required this.icon,
    required this.iconBg,
    required this.title,
    required this.subtitle,
    this.enabled = true,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: Material(
        color: Colors.white.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.cardBorder),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, color: Colors.white, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                      const SizedBox(height: 2),
                      Text(subtitle, style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
