import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

/// Notifications inbox showing broadcast new rides, booking updates & chat alerts.
class NotificationsScreen extends StatefulWidget {
  final ApiService api;
  const NotificationsScreen({super.key, required this.api});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<AppNotificationItem> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final items = await NotificationService.fetchAll(widget.api);
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  Future<void> _markAllRead() async {
    await NotificationService.markAllRead(widget.api);
    _load();
  }

  Future<void> _testRing() async {
    await NotificationService.showSoundAlert(
      id: 9991,
      title: 'Chalo Go साउंड अलर्ट टेस्ट 🔔',
      body: 'बढ़िया! नई राइड, बुकिंग और चैट के नोटिफिकेशन ऐसे ही बजेंगे।',
    );
  }

  IconData _iconFor(String type) {
    switch (type) {
      case 'new_ride':
        return Icons.directions_car_filled_rounded;
      case 'ride_accepted':
      case 'parcel_accepted':
        return Icons.check_circle_rounded;
      case 'chat_message':
        return Icons.chat_bubble_rounded;
      case 'ride_request':
        return Icons.notifications_active_rounded;
      default:
        return Icons.campaign_rounded;
    }
  }

  Color _colorFor(String type) {
    switch (type) {
      case 'new_ride':
        return const Color(0xFF006BD6);
      case 'ride_accepted':
      case 'parcel_accepted':
        return AppTheme.emerald;
      case 'chat_message':
        return const Color(0xFFFF9800);
      default:
        return AppTheme.primaryGreen;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FigmaTopBar(
                  eyebrow: 'नोटिफिकेशन / Alerts',
                  onBack: () => Navigator.pop(context),
                  trailing: TextButton.icon(
                    onPressed: _testRing,
                    icon: const Icon(Icons.volume_up_rounded, size: 17, color: Color(0xFF006BD6)),
                    label: const Text('टेस्ट साउंड', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF006BD6))),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'ताज़ा सूचनाएँ',
                        style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppTheme.textDark),
                      ),
                    ),
                    if (_items.any((e) => !e.isRead))
                      TextButton(
                        onPressed: _markAllRead,
                        child: const Text('सभी पढ़ा मानें', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.primaryGreen)),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator(color: Color(0xFF006BD6)))
                      : _items.isEmpty
                          ? const Center(
                              child: LiquidGlassCard(
                                child: Text(
                                  'अभी कोई नई सूचना नहीं है।\nजैसे ही कोई नई राइड देगा या मैसेज भेजेगा, यहाँ और नोटिफिकेशन बार में आवाज़ के साथ दिखेगा!',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 13.5, color: AppTheme.textMuted, height: 1.5),
                                ),
                              ),
                            )
                          : RefreshIndicator(
                              onRefresh: _load,
                              child: ListView.separated(
                                itemCount: _items.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 10),
                                itemBuilder: (_, i) {
                                  final n = _items[i];
                                  final color = _colorFor(n.type);
                                  return LiquidGlassCard(
                                    padding: const EdgeInsets.all(14),
                                    opacity: n.isRead ? 0.55 : 0.85,
                                    borderColor: n.isRead ? Colors.white.withValues(alpha: 0.6) : color.withValues(alpha: 0.45),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          width: 40,
                                          height: 40,
                                          decoration: BoxDecoration(
                                            color: color.withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Icon(_iconFor(n.type), color: color, size: 20),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      n.title,
                                                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                                                    ),
                                                  ),
                                                  if (n.isBroadcast)
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                      decoration: BoxDecoration(
                                                        color: const Color(0xFFFF9800).withValues(alpha: 0.18),
                                                        borderRadius: BorderRadius.circular(8),
                                                      ),
                                                      child: const Text('सभी के लिए', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF9A5800))),
                                                    ),
                                                ],
                                              ),
                                              const SizedBox(height: 3),
                                              Text(n.body, style: const TextStyle(fontSize: 12.5, color: AppTheme.textMuted, height: 1.35)),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
