import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';

class AppNotificationItem {
  final String id;
  final String type;
  final String title;
  final String body;
  final bool isBroadcast;
  final bool isRead;
  final Map<String, dynamic>? data;
  final String createdAt;

  const AppNotificationItem({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.isBroadcast,
    required this.isRead,
    this.data,
    required this.createdAt,
  });

  factory AppNotificationItem.fromJson(Map<String, dynamic> j) => AppNotificationItem(
        id: j['id']?.toString() ?? '',
        type: j['type']?.toString() ?? 'system',
        title: j['title']?.toString() ?? 'Chalo Go',
        body: j['body']?.toString() ?? '',
        isBroadcast: j['isBroadcast'] == true,
        isRead: j['isRead'] == true,
        data: (j['data'] as Map?)?.cast<String, dynamic>(),
        createdAt: j['createdAt']?.toString() ?? '',
      );
}

/// Real Android local sound + vibration heads-up notification service.
/// Polls `/api/notifications` while the app is open so broadcast rides,
/// accepted rides, and new chat messages ring immediately on every phone!
class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static final ValueNotifier<int> unreadCount = ValueNotifier<int>(0);
  static const _seenKey = 'chalogo_seen_notif_ids_v1';
  static const _channelId = 'chalogo_alerts_brand_v2';
  static const _bookingChannelId = 'chalogo_booking_horn_v2';
  static bool _initialized = false;
  static Timer? _pollTimer;
  static Set<String> _seenIds = {};
  static void Function(AppNotificationItem item)? onIncomingRideRequest;

  static Future<void> init(ApiService api) async {
    if (_initialized) {
      _startPolling(api);
      return;
    }
    try {
      const androidInit = AndroidInitializationSettings('@drawable/ic_stat_chalogo');
      const initSettings = InitializationSettings(android: androidInit);
      await _plugin.initialize(settings: initSettings);

      // Request Android 13+ runtime notification permission
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.requestNotificationsPermission();

      // 1. Distinctive branded ChaloGo notification chime channel
      const brandChannel = AndroidNotificationChannel(
        _channelId,
        'Chalo Go Brand Alerts',
        description: 'नई राइड, सूचना और चैट के लिए Chalo Go की ख़ास टोन।',
        importance: Importance.max,
        playSound: true,
        sound: RawResourceAndroidNotificationSound('chalogo_alert'),
        enableVibration: true,
      );
      await androidImpl?.createNotificationChannel(brandChannel);

      // 2. Ride booked / request / accepted Horn ("beep-beep!") channel
      const hornChannel = AndroidNotificationChannel(
        _bookingChannelId,
        'Chalo Go Ride Booked Horn',
        description: 'राइड बुक या स्वीकार होने पर ख़ास हॉर्न टोन।',
        importance: Importance.max,
        playSound: true,
        sound: RawResourceAndroidNotificationSound('chalogo_ride_booked'),
        enableVibration: true,
      );
      await androidImpl?.createNotificationChannel(hornChannel);

      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_seenKey) ?? [];
      _seenIds = saved.toSet();
      _initialized = true;
    } catch (_) {
      // Safe no-op in headless widget tests
    }
    _startPolling(api);
  }

  static void stop() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  static void _startPolling(ApiService api) {
    _pollTimer?.cancel();
    if (api.demoMode || api.token == null) return;
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) => checkNow(api));
    checkNow(api);
  }

  /// Writes an image (base64 data URI or http/https URL) to a temp file for Android BigPicture notifications.
  static Future<String?> _prepareNotifImageFile(String? imageUrl, int id) async {
    if (imageUrl == null || imageUrl.trim().isEmpty) return null;
    try {
      List<int>? bytes;
      final trimmed = imageUrl.trim();
      if (trimmed.startsWith('data:image')) {
        final parts = trimmed.split(',');
        if (parts.length >= 2) {
          bytes = base64Decode(parts.last);
        }
      } else if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
        final res = await http.get(Uri.parse(trimmed)).timeout(const Duration(seconds: 6));
        if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
          bytes = res.bodyBytes;
        }
      }
      if (bytes == null || bytes.isEmpty) return null;
      final file = File('${Directory.systemTemp.path}/chalogo_notif_$id.jpg');
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  /// Plays a crisp ringing heads-up notification immediately on the device.
  /// Uses ChaloGo's custom branded chime, or the horn sound for booking confirmations/requests!
  static Future<void> showSoundAlert({
    required int id,
    required String title,
    required String body,
    String? imageUrl,
    bool useBookingHorn = false,
  }) async {
    if (!_initialized) return;
    try {
      final imagePath = await _prepareNotifImageFile(imageUrl, id);
      final StyleInformation styleInfo = imagePath != null
          ? BigPictureStyleInformation(
              FilePathAndroidBitmap(imagePath),
              contentTitle: title,
              summaryText: body,
            )
          : BigTextStyleInformation(body, contentTitle: title);

      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          useBookingHorn ? _bookingChannelId : _channelId,
          useBookingHorn ? 'Chalo Go Ride Booked Horn' : 'Chalo Go Brand Alerts',
          channelDescription: useBookingHorn
              ? 'राइड बुक या स्वीकार होने पर ख़ास हॉर्न टोन।'
              : 'नई राइड, सूचना और चैट के लिए Chalo Go की ख़ास टोन।',
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
          sound: RawResourceAndroidNotificationSound(
            useBookingHorn ? 'chalogo_ride_booked' : 'chalogo_alert',
          ),
          enableVibration: true,
          ticker: 'Chalo Go',
          icon: '@drawable/ic_stat_chalogo',
          color: const Color(0xFF006BD6),
          styleInformation: styleInfo,
        ),
      );
      await _plugin.show(id: id, title: title, body: body, notificationDetails: details);
    } catch (_) {}
  }

  /// Plays the ChaloGo ride-booked horn confirmation alert locally.
  static Future<void> playBookingHornAlert({
    required String title,
    required String body,
  }) async {
    await showSoundAlert(
      id: DateTime.now().millisecondsSinceEpoch & 0x7FFFFFFF,
      title: title,
      body: body,
      useBookingHorn: true,
    );
  }

  static Future<List<AppNotificationItem>> fetchAll(ApiService api) async {
    if (api.demoMode || api.token == null) return [];
    try {
      final res = await http
          .get(
            Uri.parse('${api.baseUrl}/api/notifications'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${api.token}',
            },
          )
          .timeout(const Duration(seconds: 7));
      if (res.statusCode == 401) {
        await api.handleSessionExpired();
        return [];
      }
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        unreadCount.value = (data['unreadCount'] as num?)?.toInt() ?? 0;
        final list = ((data['notifications'] as List?) ?? [])
            .map((e) => AppNotificationItem.fromJson((e as Map).cast<String, dynamic>()))
            .toList();
        return list;
      }
    } catch (_) {}
    return [];
  }

  static Future<void> markAllRead(ApiService api) async {
    if (api.demoMode || api.token == null) {
      unreadCount.value = 0;
      return;
    }
    try {
      await http
          .post(
            Uri.parse('${api.baseUrl}/api/notifications/read'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${api.token}',
            },
            body: jsonEncode({}),
          )
          .timeout(const Duration(seconds: 6));
      unreadCount.value = 0;
    } catch (_) {}
  }

  static Future<bool> deleteOne(ApiService api, String id) async {
    if (api.demoMode || api.token == null) return true;
    try {
      final res = await http
          .delete(
            Uri.parse('${api.baseUrl}/api/notifications/$id'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${api.token}',
            },
          )
          .timeout(const Duration(seconds: 7));
      return res.statusCode < 400;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> clearAll(ApiService api) async {
    if (api.demoMode || api.token == null) {
      unreadCount.value = 0;
      return true;
    }
    try {
      final res = await http
          .delete(
            Uri.parse('${api.baseUrl}/api/notifications'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${api.token}',
            },
          )
          .timeout(const Duration(seconds: 7));
      if (res.statusCode < 400) {
        unreadCount.value = 0;
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> checkNow(ApiService api) async {
    final items = await fetchAll(api);
    if (items.isEmpty) return;

    final now = DateTime.now().toUtc();
    bool changed = false;
    int alerted = 0;
    for (final item in items) {
      if (_seenIds.add(item.id)) {
        changed = true;
        // Ring immediately for ANY newly seen unread alert (even on first run if created recently!)
        final createdAt = DateTime.tryParse(item.createdAt)?.toUtc();
        final isRecent = createdAt == null || now.difference(createdAt).inMinutes.abs() <= 20;
        if (!item.isRead && isRecent && alerted < 3) {
          alerted++;
          final isBookingEvent = ['ride_request', 'open_ride_request', 'ride_accepted', 'parcel_accepted', 'booking_confirmed']
              .contains(item.type);
          await showSoundAlert(
            id: item.id.hashCode & 0x7FFFFFFF,
            title: item.title,
            body: item.body,
            imageUrl: item.data?['imageUrl']?.toString(),
            useBookingHorn: isBookingEvent,
          );
          final isIncomingOwn = item.data?['riderId']?.toString() == api.user?.id;
          if ((item.type == 'ride_request' || (item.type == 'open_ride_request' && !isIncomingOwn)) &&
              onIncomingRideRequest != null) {
            onIncomingRideRequest!(item);
          }
        }
      }
    }
    if (changed) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final trimmed = _seenIds.toList();
        if (trimmed.length > 150) {
          _seenIds = trimmed.sublist(trimmed.length - 150).toSet();
        }
        await prefs.setStringList(_seenKey, _seenIds.toList());
      } catch (_) {}
    }
  }
}
