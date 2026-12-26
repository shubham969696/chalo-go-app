import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../theme/app_theme.dart';
import '../../widgets/figma_widgets.dart';

/// Digital ChaloGo Partner ID Card (reference layout in ChaloGo blue/white/orange theme).
class DriverIdCardScreen extends StatelessWidget {
  final Map<String, dynamic> profile;

  const DriverIdCardScreen({super.key, required this.profile});

  @override
  Widget build(BuildContext context) {
    final name = profile['name']?.toString().isNotEmpty == true ? profile['name'].toString() : 'ChaloGo Partner';
    final partnerId = profile['partnerId']?.toString() ?? 'CG-DRV-0001';
    final phone = profile['phone']?.toString() ?? '—';
    final plate = profile['numberPlate']?.toString().isNotEmpty == true ? profile['numberPlate'].toString() : 'PENDING';
    final svc = (profile['serviceType']?.toString() ?? 'car').toUpperCase();
    final joinedRaw = profile['joinedAt']?.toString() ?? '';
    final joined = joinedRaw.length >= 10 ? joinedRaw.substring(0, 10) : '2026-12-26';
    final active = profile['verificationStatus'] == 'approved';
    final photo = profile['photoUrl']?.toString();

    ImageProvider? avatar;
    if (photo != null && photo.startsWith('data:image')) {
      try {
        avatar = MemoryImage(base64Decode(photo.split(',').last));
      } catch (_) {}
    } else if (photo != null && photo.startsWith('http')) {
      avatar = NetworkImage(photo);
    }

    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              children: [
                FigmaTopBar(eyebrow: 'ChaloGo ID Card', onBack: () => Navigator.pop(context)),
                const SizedBox(height: 22),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF042B66), Color(0xFF0052CC), Color(0xFF0099FF)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0047B3).withValues(alpha: 0.34),
                        blurRadius: 26,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                            child: Image.asset('assets/images/chalogo_logo.png', fit: BoxFit.contain),
                          ),
                          const SizedBox(width: 10),
                          const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('ChaloGo', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                              Text('ChaloGo PARTNER', style: TextStyle(color: Colors.white70, fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.w700)),
                            ],
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                            decoration: BoxDecoration(
                              color: active ? const Color(0xFF22C55E) : const Color(0xFFFFB020),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(
                              active ? 'ACTIVE' : 'REVIEW',
                              style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w900),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      CircleAvatar(
                        radius: 52,
                        backgroundColor: Colors.white,
                        child: CircleAvatar(
                          radius: 48,
                          backgroundColor: const Color(0xFFEAF3FF),
                          backgroundImage: avatar,
                          child: avatar == null ? const Icon(Icons.person_rounded, size: 48, color: Color(0xFF0052CC)) : null,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        name.toUpperCase(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 0.6),
                      ),
                      const SizedBox(height: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                        decoration: BoxDecoration(color: const Color(0xFFFF7A00), borderRadius: BorderRadius.circular(18)),
                        child: Text('$svc Partner', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900)),
                      ),
                      const SizedBox(height: 18),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                        ),
                        child: Column(
                          children: [
                            _IdRow(label: 'PARTNER ID', value: partnerId),
                            _IdRow(label: 'PHONE', value: phone),
                            _IdRow(label: 'VEHICLE NO.', value: plate),
                            _IdRow(label: 'JOINED', value: joined),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'This is a digital identity card representing your active partner status with ChaloGo. Please display this to security/customers if asked.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: AppTheme.textMuted, height: 1.4),
                ),
                const Spacer(),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: 'ChaloGo Partner ID: $partnerId\nName: $name\nVehicle: $plate\nPhone: $phone'));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('ID Card details copied!'), backgroundColor: AppTheme.emerald),
                          );
                        },
                        icon: const Icon(Icons.download_rounded),
                        label: const Text('Save / Copy'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0052CC), foregroundColor: Colors.white),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: 'ChaloGo Verified Partner\n$name ($partnerId) — $svc Partner | $plate'));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('ID ready to share!')),
                          );
                        },
                        icon: const Icon(Icons.share_rounded),
                        label: const Text('Share ID'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _IdRow extends StatelessWidget {
  final String label;
  final String value;
  const _IdRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w700)),
          Text(value, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }
}
