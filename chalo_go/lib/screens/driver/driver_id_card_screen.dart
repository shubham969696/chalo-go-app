import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../theme/app_theme.dart';
import '../../widgets/figma_widgets.dart';

/// Digital ChaloGo Partner ID Card with Logo, Photo, Partner ID, Vehicle Number,
/// Joining Date, ACTIVE badge, Partner Type pill, and Share/Copy action!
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
                FigmaTopBar(eyebrow: 'ChaloGo Partner ID Card', onBack: () => Navigator.pop(context)),
                const SizedBox(height: 22),
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF042B66), Color(0xFF0052CC), Color(0xFF0099FF)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0047B3).withValues(alpha: 0.36),
                        blurRadius: 28,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                              child: Image.asset('assets/images/chalogo_logo.png', fit: BoxFit.contain),
                            ),
                            const SizedBox(width: 10),
                            const Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('ChaloGo', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                                Text('PARTNER ID CARD', style: TextStyle(color: Colors.white70, fontSize: 10, letterSpacing: 1.4, fontWeight: FontWeight.w700)),
                              ],
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: active ? const Color(0xFF22C55E) : const Color(0xFFFFB020),
                                borderRadius: BorderRadius.circular(14),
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
                          name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF7A00),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '$svc PARTNER',
                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 0.8),
                          ),
                        ),
                        const SizedBox(height: 20),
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
                              _IdRow(label: 'Partner ID', value: partnerId),
                              _IdRow(label: 'Phone', value: phone),
                              _IdRow(label: 'Vehicle No.', value: plate),
                              _IdRow(label: 'Joining Date', value: joined),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: 'ChaloGo Partner ID: $partnerId\nName: $name\nVehicle: $plate\nPhone: $phone'));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('ID Card विवरण कॉपी हो गया!'), backgroundColor: AppTheme.emerald),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded),
                        label: const Text('Copy / Save'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0052CC), foregroundColor: Colors.white),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: 'ChaloGo Verified Partner\n$name ($partnerId) — $svc Partner | $plate'));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('शेयर करने के लिए ID तैयार व कॉपी की गई!')),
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
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w600)),
          Text(value, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }
}
