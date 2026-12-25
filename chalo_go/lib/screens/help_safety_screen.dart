import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

/// Bharat Taxi / Ola / Uber–style Safety, Emergency SOS (Siren + Vibration + 10s Auto-Call 112) & Help Center.
class HelpSafetyScreen extends StatefulWidget {
  final ApiService api;
  const HelpSafetyScreen({super.key, required this.api});

  @override
  State<HelpSafetyScreen> createState() => _HelpSafetyScreenState();
}

class _HelpSafetyScreenState extends State<HelpSafetyScreen> {
  static const MethodChannel _sosChannel = MethodChannel('com.chalogo.app/sos');
  bool _sosActive = false;

  Future<void> _dial(String number) async {
    await launchUrl(Uri(scheme: 'tel', path: number), mode: LaunchMode.externalApplication);
  }

  Future<void> _startSosSiren() async {
    try {
      await _sosChannel.invokeMethod('startSiren');
    } catch (_) {
      HapticFeedback.heavyImpact();
    }
  }

  Future<void> _stopSosSiren() async {
    try {
      await _sosChannel.invokeMethod('stopSiren');
    } catch (_) {}
  }

  Future<void> _placeEmergency112Call() async {
    await _stopSosSiren();
    try {
      await _sosChannel.invokeMethod('callNumber', {'number': '112'});
    } catch (_) {
      await _dial('112');
    }
  }

  /// Triggers instant phone vibration + loud emergency siren + 10-second countdown to auto-call 112!
  Future<void> _triggerSosCountdown() async {
    if (_sosActive) return;
    _sosActive = true;

    // Request CALL_PHONE permission so Android can auto-dial 112 directly after 10 seconds
    try {
      await Permission.phone.request();
    } catch (_) {}

    await _startSosSiren();
    if (!mounted) {
      await _stopSosSiren();
      _sosActive = false;
      return;
    }

    int secondsLeft = 10;
    Timer? countdownTimer;
    bool callTriggered = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          countdownTimer ??= Timer.periodic(const Duration(seconds: 1), (t) async {
            if (!ctx.mounted) {
              t.cancel();
              return;
            }
            if (secondsLeft <= 1) {
              t.cancel();
              if (!callTriggered) {
                callTriggered = true;
                Navigator.of(ctx).pop();
                await _placeEmergency112Call();
              }
            } else {
              setDialogState(() => secondsLeft--);
            }
          });

          return PopScope(
            canPop: false,
            child: AlertDialog(
              backgroundColor: const Color(0xFFB71C1C),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
              title: const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: Colors.amberAccent, size: 30),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '🚨 SOS आपातकालीन अलर्ट!',
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.16),
                      border: Border.all(color: Colors.white, width: 3.5),
                    ),
                    child: Center(
                      child: Text(
                        '$secondsLeft',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 44,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'सायरन और वाइब्रेशन चालू है!\n10 सेकंड बाद 112 पर अपने-आप कॉल लग जाएगी।',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 13.5, height: 1.4, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              actionsAlignment: MainAxisAlignment.spaceBetween,
              actions: [
                TextButton(
                  onPressed: () async {
                    countdownTimer?.cancel();
                    await _stopSosSiren();
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.black26,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('रद्द करें (Cancel)', style: TextStyle(fontWeight: FontWeight.w900)),
                ),
                ElevatedButton.icon(
                  onPressed: () async {
                    countdownTimer?.cancel();
                    if (!callTriggered) {
                      callTriggered = true;
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      await _placeEmergency112Call();
                    }
                  },
                  icon: const Icon(Icons.call_rounded, size: 18),
                  label: const Text('अभी कॉल 112', style: TextStyle(fontWeight: FontWeight.w900)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFFB71C1C),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    countdownTimer?.cancel();
    await _stopSosSiren();
    _sosActive = false;
  }

  void _complaintDialog(BuildContext context) {
    final descCtrl = TextEditingController();
    String category = 'safety';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceBg,
        title: const Text('शिकायत / सहायता दर्ज करें'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: category,
              decoration: const InputDecoration(labelText: 'विषय'),
              items: const [
                DropdownMenuItem(value: 'safety', child: Text('सुरक्षा संबंधी')),
                DropdownMenuItem(value: 'payment', child: Text('भुगतान / किराया')),
                DropdownMenuItem(value: 'behavior', child: Text('व्यवहार / सेवा')),
                DropdownMenuItem(value: 'damage', child: Text('पार्सल नुकसान')),
              ],
              onChanged: (v) => category = v ?? 'safety',
            ),
            const SizedBox(height: 10),
            TextField(
              controller: descCtrl,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'अपनी समस्या लिखें *'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('रद्द')),
          ElevatedButton(
            onPressed: () async {
              if (descCtrl.text.trim().isEmpty) return;
              try {
                await widget.api.submitDispute(category: category, description: descCtrl.text.trim());
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('आपकी शिकायत दर्ज हो गई! हमारी टीम जल्द संपर्क करेगी।'), backgroundColor: Color(0xFF006BD6)),
                );
              } catch (e) {
                if (!ctx.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
              }
            },
            child: const Text('भेजें'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _stopSosSiren();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
            children: [
              FigmaTopBar(eyebrow: 'सेटिंग्स / मदद और सुरक्षा', onBack: () => Navigator.pop(context)),
              const SizedBox(height: 12),
              const Text('मदद और सुरक्षा केंद्र', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppTheme.textDark)),
              const SizedBox(height: 3),
              const Text('आपकी सुरक्षित यात्रा के लिए 24×7 आपात सुरक्षा सेवाएँ।', style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
              const SizedBox(height: 14),

              // Big SOS 112 Siren + Vibration + 10s Auto-Call Card
              InkWell(
                onTap: _triggerSosCountdown,
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    gradient: const LinearGradient(colors: [Color(0xFFC62828), Color(0xFFEF5350)]),
                    boxShadow: [BoxShadow(color: const Color(0xFFC62828).withValues(alpha: 0.34), blurRadius: 18, offset: const Offset(0, 6))],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), shape: BoxShape.circle),
                        child: const Icon(Icons.sos_rounded, color: Colors.white, size: 32),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('आपातकालीन पुलिस / SOS', style: TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w900)),
                            SizedBox(height: 2),
                            Text('दबाते ही सायरन + वाइब्रेशन और 10s में 112 पर ऑटो कॉल', style: TextStyle(color: Colors.white, fontSize: 11.8)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: _triggerSosCountdown,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFFC62828),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: const Text('SOS दबाएँ', style: TextStyle(fontWeight: FontWeight.w900)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Emergency Helplines Grid (Bharat Taxi style)
              Row(
                children: [
                  Expanded(
                    child: _HelplineTile(
                      icon: Icons.woman_rounded,
                      color: const Color(0xFFD81B60),
                      title: 'महिला हेल्पलाइन',
                      number: '1091',
                      onTap: () => _dial('1091'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _HelplineTile(
                      icon: Icons.local_hospital_rounded,
                      color: const Color(0xFF00897B),
                      title: 'एम्बुलेंस',
                      number: '108',
                      onTap: () => _dial('108'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _HelplineTile(
                      icon: Icons.traffic_rounded,
                      color: const Color(0xFF006BD6),
                      title: 'हाईवे / पुलिस',
                      number: '100',
                      onTap: () => _dial('100'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _HelplineTile(
                      icon: Icons.support_agent_rounded,
                      color: const Color(0xFFFF7A00),
                      title: 'शिकायत दर्ज',
                      number: 'इन-ऐप',
                      onTap: () => _complaintDialog(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              LiquidGlassCard(
                radius: 22,
                opacity: 0.80,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text('Chalo Go सुरक्षा गाइड', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                    SizedBox(height: 10),
                    _TipRow(icon: Icons.verified_rounded, text: 'यात्रा शुरू करने से पहले गाड़ी का नंबर और स्टार्ट OTP ज़रूर मिलाएँ।'),
                    _TipRow(icon: Icons.location_on_rounded, text: 'लाइव मैप में GPS लोकेशन साझा करके परिवार को रूट बता सकते हैं।'),
                    _TipRow(icon: Icons.payments_rounded, text: 'किराया सीधे ड्राइवर को Cash, UPI या QR से दे सकते हैं।'),
                    _TipRow(icon: Icons.inventory_2_rounded, text: 'पार्सल भेजते समय प्रतिबंधित/खतरनाक सामान बिल्कुल न भेजें।'),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              FigmaPrimaryButton(
                label: 'शिकायत या फ़ीडबैक भेजें',
                backgroundColor: const Color(0xFF006BD6),
                foregroundColor: Colors.white,
                onPressed: () => _complaintDialog(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HelplineTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String number;
  final VoidCallback onTap;

  const _HelplineTile({required this.icon, required this.color, required this.title, required this.number, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return LiquidGlassCard(
      radius: 18,
      opacity: 0.80,
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(13)),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(height: 8),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
          Text(number, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: color)),
        ],
      ),
    );
  }
}

class _TipRow extends StatelessWidget {
  final IconData icon;
  final String text;
  const _TipRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: const Color(0xFF006BD6)),
          const SizedBox(width: 9),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12.5, color: AppTheme.textDark, height: 1.35))),
        ],
      ),
    );
  }
}
