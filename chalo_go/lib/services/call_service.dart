import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../screens/in_app_call_screen.dart';
import 'api_service.dart';
import 'notification_service.dart';

/// Watches for incoming WhatsApp-style WebRTC in-app voice calls while the app is open
/// and immediately pops up the full-screen ringing call screen!
class CallService {
  static Timer? _timer;
  static bool _showing = false;
  static String? _lastCallId;

  static void startIncomingListener(BuildContext Function() getContext, ApiService api) {
    _timer?.cancel();
    if (api.demoMode || api.token == null) return;
    _timer = Timer.periodic(const Duration(milliseconds: 2800), (_) async {
      if (_showing || api.token == null || api.demoMode) return;
      try {
        final call = await api.fetchIncomingCall();
        if (call == null) return;
        final callId = call['id']?.toString();
        if (callId == null || callId == _lastCallId) return;
        _lastCallId = callId;
        _showing = true;

        final callerName = call['callerName']?.toString() ?? 'Chalo Go User';
        NotificationService.showSoundAlert(
          id: callId.hashCode & 0x7FFFFFFF,
          title: '📞 $callerName कॉल कर रहे हैं...',
          body: 'Chalo Go में इन-ऐप वॉइस कॉल आ रही है!',
        );

        final ctx = getContext();
        if (!ctx.mounted) {
          _showing = false;
          return;
        }
        await Navigator.of(ctx).push(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => InAppCallScreen(
              api: api,
              bookingType: call['bookingType']?.toString() ?? 'ride',
              bookingId: call['bookingId']?.toString() ?? '',
              otherName: callerName,
              isIncoming: true,
              incomingCallId: callId,
              incomingOfferSdp: call['offerSdp']?.toString(),
            ),
          ),
        );
      } catch (_) {
      } finally {
        _showing = false;
      }
    });
  }

  static void stop() {
    _timer?.cancel();
    _timer = null;
  }
}
