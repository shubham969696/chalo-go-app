import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';
import '../services/api_service.dart';

/// Full-screen WhatsApp-style Native In-App Audio Calling UI powered by WebRTC.
/// Runs 100% inside ChaloGo — NEVER opens Chrome, Jitsi, or any external app!
class InAppCallScreen extends StatefulWidget {
  final ApiService api;
  final String bookingType;
  final String bookingId;
  final String otherName;
  final bool isIncoming;
  final String? incomingCallId;
  final String? incomingOfferSdp;

  const InAppCallScreen({
    super.key,
    required this.api,
    required this.bookingType,
    required this.bookingId,
    required this.otherName,
    this.isIncoming = false,
    this.incomingCallId,
    this.incomingOfferSdp,
  });

  @override
  State<InAppCallScreen> createState() => _InAppCallScreenState();
}

class _InAppCallScreenState extends State<InAppCallScreen> with SingleTickerProviderStateMixin {
  RTCPeerConnection? _pc;
  MediaStream? _localStream;
  String? _callId;
  String _statusText = 'कॉल लग रही है...';
  bool _ringingIncoming = false;
  bool _connected = false;
  bool _ended = false;
  bool _muted = false;
  bool _speakerOn = false;
  int _lastSeq = 0;
  int _elapsedSec = 0;
  bool _remoteDescSet = false;
  final List<RTCIceCandidate> _pendingRemoteIce = [];
  final List<Map<String, dynamic>> _pendingLocalIce = [];

  Timer? _pollTimer;
  Timer? _iceFlushTimer;
  Timer? _callTimer;
  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();

    if (widget.isIncoming) {
      _callId = widget.incomingCallId;
      _ringingIncoming = true;
      _statusText = 'इनकमिंग वॉइस कॉल...';
      _startStatePolling();
    } else {
      _startOutgoingCall();
    }
  }

  @override
  void dispose() {
    _ended = true;
    _pollTimer?.cancel();
    _iceFlushTimer?.cancel();
    _callTimer?.cancel();
    _pulseCtrl.dispose();
    _cleanupRtc();
    super.dispose();
  }

  Future<void> _cleanupRtc() async {
    try {
      final tracks = _localStream?.getTracks() ?? [];
      for (final t in tracks) {
        await t.stop();
      }
      await _localStream?.dispose();
    } catch (_) {}
    try {
      await _pc?.close();
      await _pc?.dispose();
    } catch (_) {}
    _localStream = null;
    _pc = null;
  }

  Future<bool> _ensureMicPermission() async {
    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      if (mounted) {
        setState(() => _statusText = 'माइक की अनुमति नहीं मिली');
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('इन-ऐप कॉल के लिए कृपया माइक (Microphone) की अनुमति दें।'),
            backgroundColor: Colors.redAccent,
          ),
        );
        await Future.delayed(const Duration(milliseconds: 900));
        if (mounted) Navigator.pop(context);
      }
      return false;
    }
    return true;
  }

  Future<RTCPeerConnection> _initPeerConnection() async {
    final pc = await createPeerConnection({
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
        {'urls': 'stun:stun1.l.google.com:19302'},
        {'urls': 'stun:stun2.l.google.com:19302'},
        {'urls': 'stun:stun3.l.google.com:19302'},
      ],
    });

    final stream = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': false,
    });
    _localStream = stream;
    for (final track in stream.getTracks()) {
      await pc.addTrack(track, stream);
    }

    pc.onIceCandidate = (RTCIceCandidate cand) {
      if (cand.candidate == null || cand.candidate!.isEmpty) return;
      _pendingLocalIce.add({
        'candidate': cand.candidate,
        'sdpMid': cand.sdpMid,
        'sdpMLineIndex': cand.sdpMLineIndex,
      });
    };

    pc.onConnectionState = (RTCPeerConnectionState state) {
      if (!mounted || _ended) return;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _markConnected();
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        setState(() => _statusText = 'नेटवर्क कनेक्शन टूट गया');
      }
    };

    _iceFlushTimer?.cancel();
    _iceFlushTimer = Timer.periodic(const Duration(milliseconds: 450), (_) => _flushIce());

    return pc;
  }

  Future<void> _flushIce() async {
    if (_callId == null || _pendingLocalIce.isEmpty || _ended) return;
    final batch = List<Map<String, dynamic>>.from(_pendingLocalIce);
    _pendingLocalIce.clear();
    try {
      await widget.api.sendCallIce(_callId!, batch);
    } catch (_) {}
  }

  Future<void> _startOutgoingCall() async {
    if (!await _ensureMicPermission()) return;
    try {
      setState(() => _statusText = 'कनेक्ट हो रहा है...');
      final pc = await _initPeerConnection();
      _pc = pc;
      final offer = await pc.createOffer({'offerToReceiveAudio': 1, 'offerToReceiveVideo': 0});
      await pc.setLocalDescription(offer);

      final res = await widget.api.startVoiceCall(
        bookingType: widget.bookingType,
        bookingId: widget.bookingId,
        offerSdp: offer.sdp ?? '',
      );
      final call = (res['call'] as Map).cast<String, dynamic>();
      _callId = call['id']?.toString();
      if (!mounted || _ended) return;
      setState(() => _statusText = 'रिंग हो रही है...');
      _startStatePolling();
      await _flushIce();
    } catch (e) {
      if (!mounted || _ended) return;
      setState(() => _statusText = e.toString().replaceFirst('Exception: ', ''));
      await Future.delayed(const Duration(seconds: 2));
      if (mounted) Navigator.pop(context);
    }
  }

  Future<void> _acceptIncomingCall() async {
    if (_callId == null || widget.incomingOfferSdp == null) return;
    if (!await _ensureMicPermission()) return;
    setState(() {
      _ringingIncoming = false;
      _statusText = 'कनेक्ट हो रहा है...';
    });
    try {
      final pc = await _initPeerConnection();
      _pc = pc;
      await pc.setRemoteDescription(RTCSessionDescription(widget.incomingOfferSdp!, 'offer'));
      _remoteDescSet = true;
      await _drainPendingRemoteIce();

      final answer = await pc.createAnswer({'offerToReceiveAudio': 1, 'offerToReceiveVideo': 0});
      await pc.setLocalDescription(answer);

      await widget.api.answerVoiceCall(_callId!, answer.sdp ?? '');
      await _flushIce();
      _markConnected();
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusText = e.toString().replaceFirst('Exception: ', ''));
      await Future.delayed(const Duration(seconds: 2));
      if (mounted) Navigator.pop(context);
    }
  }

  void _startStatePolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 1100), (_) => _pollState());
  }

  Future<void> _pollState() async {
    if (_callId == null || _ended) return;
    try {
      final state = await widget.api.fetchCallState(_callId!, since: _lastSeq);
      if (!mounted || _ended) return;
      final status = state['status']?.toString() ?? '';

      if (['ended', 'rejected', 'cancelled', 'missed'].contains(status)) {
        _ended = true;
        _pollTimer?.cancel();
        _callTimer?.cancel();
        setState(() {
          _connected = false;
          _ringingIncoming = false;
          _statusText = status == 'rejected'
              ? 'कॉल काट दी गई'
              : status == 'missed'
                  ? 'कोई जवाब नहीं मिला'
                  : 'कॉल समाप्त हुई';
        });
        await _cleanupRtc();
        await Future.delayed(const Duration(milliseconds: 900));
        if (mounted) Navigator.pop(context);
        return;
      }

      // Outgoing caller receives remote answer SDP
      if (!widget.isIncoming && !_remoteDescSet && status == 'active') {
        final ans = state['answerSdp']?.toString();
        if (ans != null && ans.isNotEmpty && _pc != null) {
          await _pc!.setRemoteDescription(RTCSessionDescription(ans, 'answer'));
          _remoteDescSet = true;
          await _drainPendingRemoteIce();
          _markConnected();
        }
      }

      // Apply any new ICE candidates from other party
      final cands = (state['candidates'] as List?) ?? [];
      for (final item in cands) {
        final m = (item as Map).cast<String, dynamic>();
        final seq = (m['seq'] as num?)?.toInt() ?? _lastSeq;
        if (seq > _lastSeq) _lastSeq = seq;
        final c = (m['candidate'] as Map?)?.cast<String, dynamic>();
        if (c == null || c['candidate'] == null) continue;
        final ice = RTCIceCandidate(
          c['candidate']?.toString(),
          c['sdpMid']?.toString(),
          (c['sdpMLineIndex'] as num?)?.toInt(),
        );
        if (_remoteDescSet && _pc != null) {
          await _pc!.addCandidate(ice);
        } else {
          _pendingRemoteIce.add(ice);
        }
      }
    } catch (_) {}
  }

  Future<void> _drainPendingRemoteIce() async {
    if (_pc == null) return;
    final copy = List<RTCIceCandidate>.from(_pendingRemoteIce);
    _pendingRemoteIce.clear();
    for (final ice in copy) {
      try {
        await _pc!.addCandidate(ice);
      } catch (_) {}
    }
  }

  void _markConnected() {
    if (_connected || !mounted) return;
    setState(() {
      _connected = true;
      _statusText = 'कनेक्टेड';
    });
    _callTimer?.cancel();
    _callTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && !_ended) setState(() => _elapsedSec++);
    });
  }

  Future<void> _toggleMute() async {
    final next = !_muted;
    final tracks = _localStream?.getAudioTracks() ?? [];
    for (final t in tracks) {
      t.enabled = !next;
    }
    setState(() => _muted = next);
  }

  Future<void> _toggleSpeaker() async {
    final next = !_speakerOn;
    try {
      await Helper.setSpeakerphoneOn(next);
    } catch (_) {}
    setState(() => _speakerOn = next);
  }

  Future<void> _hangUp() async {
    if (_ended) {
      if (mounted) Navigator.pop(context);
      return;
    }
    _ended = true;
    _pollTimer?.cancel();
    _iceFlushTimer?.cancel();
    _callTimer?.cancel();
    if (_callId != null) {
      try {
        await widget.api.endVoiceCall(_callId!);
      } catch (_) {}
    }
    await _cleanupRtc();
    if (mounted) Navigator.pop(context);
  }

  String _formatDuration(int totalSec) {
    final m = (totalSec ~/ 60).toString().padLeft(2, '0');
    final s = (totalSec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final initial = widget.otherName.trim().isNotEmpty
        ? widget.otherName.trim().substring(0, 1).toUpperCase()
        : 'C';

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF041C3A), Color(0xFF063268), Color(0xFF006BD6)],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 38),
            child: Column(
              children: [
                // Top privacy badge (WhatsApp-style)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.lock_rounded, color: Color(0xFF7BE8FF), size: 14),
                      SizedBox(width: 6),
                      Text(
                        'ChaloGo सुरक्षित इन-ऐप वॉइस कॉल',
                        style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),

                const Spacer(),

                // Caller Name + Live Status / Timer
                Text(
                  widget.otherName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _connected ? _formatDuration(_elapsedSec) : _statusText,
                  style: TextStyle(
                    color: _connected ? const Color(0xFF7EF7B4) : Colors.white70,
                    fontSize: _connected ? 20 : 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),

                const SizedBox(height: 38),

                // Pulsing WhatsApp-style Avatar Ring
                AnimatedBuilder(
                  animation: _pulseCtrl,
                  builder: (_, __) {
                    final v = _pulseCtrl.value;
                    final scale = _connected ? 1.0 + (0.04 * (0.5 - (v - 0.5).abs()) * 2) : 1.0 + (v * 0.26);
                    final ringAlpha = _connected ? 0.22 : (1 - v) * 0.40;
                    return SizedBox(
                      width: 190,
                      height: 190,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Transform.scale(
                            scale: scale,
                            child: Container(
                              width: 140,
                              height: 140,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0xFF00B4FF).withValues(alpha: ringAlpha),
                              ),
                            ),
                          ),
                          Container(
                            width: 126,
                            height: 126,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: const LinearGradient(
                                colors: [Color(0xFF00B4FF), Color(0xFF005BEA)],
                              ),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 3),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.28),
                                  blurRadius: 24,
                                  offset: const Offset(0, 10),
                                ),
                              ],
                            ),
                            child: Center(
                              child: Text(
                                initial,
                                style: const TextStyle(color: Colors.white, fontSize: 52, fontWeight: FontWeight.w900),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),

                const Spacer(),

                // Bottom Call Controls (Incoming vs Active/Outgoing)
                if (_ringingIncoming)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _BigCallButton(
                        icon: Icons.call_end_rounded,
                        label: 'काटें',
                        color: const Color(0xFFE53935),
                        onTap: _hangUp,
                      ),
                      _BigCallButton(
                        icon: Icons.call_rounded,
                        label: 'उठाएँ',
                        color: const Color(0xFF1F9D55),
                        onTap: _acceptIncomingCall,
                      ),
                    ],
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(32),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.20)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _SmallControlBtn(
                          icon: _muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                          label: _muted ? 'म्यूट है' : 'म्यूट',
                          active: _muted,
                          onTap: _toggleMute,
                        ),
                        _BigCallButton(
                          icon: Icons.call_end_rounded,
                          label: 'काटें',
                          color: const Color(0xFFE53935),
                          onTap: _hangUp,
                        ),
                        _SmallControlBtn(
                          icon: _speakerOn ? Icons.volume_up_rounded : Icons.hearing_rounded,
                          label: _speakerOn ? 'स्पीकर ON' : 'स्पीकर',
                          active: _speakerOn,
                          onTap: _toggleSpeaker,
                        ),
                      ],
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

class _BigCallButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _BigCallButton({required this.icon, required this.label, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 18, offset: const Offset(0, 6))],
            ),
            child: Icon(icon, color: Colors.white, size: 32),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
      ],
    );
  }
}

class _SmallControlBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _SmallControlBtn({required this.icon, required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: active ? Colors.white : Colors.white.withValues(alpha: 0.18),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: active ? const Color(0xFF042B5E) : Colors.white, size: 25),
          ),
        ),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
