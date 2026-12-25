import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import '../services/api_service.dart';
import '../services/call_helper.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

/// In-app Ride & Parcel Chat with auto-welcome message + dual Call options.
class ChatScreen extends StatefulWidget {
  final ApiService api;
  final String bookingType; // 'ride' | 'parcel'
  final String bookingId;
  final String otherName;
  final String? otherPhone;
  final String routeSummary;

  const ChatScreen({
    super.key,
    required this.api,
    required this.bookingType,
    required this.bookingId,
    required this.otherName,
    this.otherPhone,
    required this.routeSummary,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  List<Map<String, dynamic>> _messages = [];
  String? _resolvedPhone;
  bool _loading = true;
  bool _sending = false;
  Timer? _pollTimer;

  static const _quickReplies = [
    'मैं निकल गया हूँ 🚗',
    'पिकअप पर पहुँच गया 📍',
    '5 मिनट में आ रहा हूँ',
    'कृपया कॉल करें 📞',
  ];

  @override
  void initState() {
    super.initState();
    _resolvedPhone = widget.otherPhone;
    _loadMessages();
    if (!widget.api.demoMode) {
      _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) => _loadMessages(silent: true));
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadMessages({bool silent = false}) async {
    if (widget.api.demoMode) {
      if (!silent) {
        setState(() {
          _messages = [
            {
              'id': 'welcome',
              'senderName': 'Chalo Go',
              'message': 'नमस्ते! 🎉 आपकी बुकिंग (${widget.routeSummary}) कन्फर्म हो गई है। आप यहाँ सुरक्षित चैट या कॉल कर सकते हैं।',
              'isSystem': true,
              'isMine': false,
            },
          ];
          _loading = false;
        });
      }
      return;
    }

    try {
      final res = await http
          .get(
            Uri.parse('${widget.api.baseUrl}/api/chat/${widget.bookingType}/${widget.bookingId}'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${widget.api.token ?? ""}',
            },
          )
          .timeout(const Duration(seconds: 7));
      if (res.statusCode == 200 && mounted) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final other = (data['otherParty'] as Map?)?.cast<String, dynamic>();
        final list = ((data['messages'] as List?) ?? [])
            .map((e) => (e as Map).cast<String, dynamic>())
            .toList();
        final grew = list.length > _messages.length;
        setState(() {
          _messages = list;
          if (other?['phone'] != null) _resolvedPhone = other!['phone'].toString();
          _loading = false;
        });
        if (grew) _scrollToBottom();
      } else if (!silent && mounted) {
        setState(() => _loading = false);
      }
    } catch (_) {
      if (!silent && mounted) setState(() => _loading = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send([String? quickText]) async {
    final text = (quickText ?? _msgCtrl.text).trim();
    if (text.isEmpty || _sending) return;
    if (quickText == null) _msgCtrl.clear();

    if (widget.api.demoMode) {
      setState(() {
        _messages.add({
          'id': DateTime.now().millisecondsSinceEpoch.toString(),
          'senderName': widget.api.user?.name ?? 'आप',
          'message': text,
          'isSystem': false,
          'isMine': true,
        });
      });
      _scrollToBottom();
      return;
    }

    setState(() => _sending = true);
    try {
      final res = await http
          .post(
            Uri.parse('${widget.api.baseUrl}/api/chat/${widget.bookingType}/${widget.bookingId}'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${widget.api.token ?? ""}',
            },
            body: jsonEncode({'message': text}),
          )
          .timeout(const Duration(seconds: 7));
      if (res.statusCode == 201 && mounted) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        setState(() => _messages.add((data['message'] as Map).cast<String, dynamic>()));
        _scrollToBottom();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('मैसेज नहीं भेजा जा सका: $e')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Column(
            children: [
              // Liquid Glass Header with Call Button
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                child: LiquidGlassCard(
                  radius: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back_rounded, color: AppTheme.textDark),
                        onPressed: () => Navigator.pop(context),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.otherName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                            ),
                            Text(
                              widget.routeSummary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                            ),
                          ],
                        ),
                      ),
                      Material(
                        color: const Color(0xFF006BD6),
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => CallHelper.showCallOptions(
                            context,
                            api: widget.api,
                            bookingType: widget.bookingType,
                            bookingId: widget.bookingId,
                            otherName: widget.otherName,
                            otherPhone: _resolvedPhone,
                          ),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.call_rounded, color: Colors.white, size: 17),
                                SizedBox(width: 5),
                                Text('कॉल', style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Messages list
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: Color(0xFF006BD6)))
                    : ListView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                        itemCount: _messages.length,
                        itemBuilder: (_, i) {
                          final m = _messages[i];
                          final isSystem = m['isSystem'] == true;
                          final isMine = m['isMine'] == true;
                          final text = m['message']?.toString() ?? '';

                          if (isSystem) {
                            return Center(
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 8),
                                padding: const EdgeInsets.all(13),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF006BD6).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: const Color(0xFF006BD6).withValues(alpha: 0.25)),
                                ),
                                child: Text(
                                  text,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF0A3A70), height: 1.4),
                                ),
                              ),
                            );
                          }

                          return Align(
                            alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.76),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                gradient: isMine
                                    ? const LinearGradient(colors: [Color(0xFF006BD6), Color(0xFF0088FF)])
                                    : null,
                                color: isMine ? null : Colors.white.withValues(alpha: 0.92),
                                borderRadius: BorderRadius.only(
                                  topLeft: const Radius.circular(16),
                                  topRight: const Radius.circular(16),
                                  bottomLeft: Radius.circular(isMine ? 16 : 4),
                                  bottomRight: Radius.circular(isMine ? 4 : 16),
                                ),
                                boxShadow: [
                                  BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 8, offset: const Offset(0, 3)),
                                ],
                              ),
                              child: Text(
                                text,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: isMine ? Colors.white : AppTheme.textDark,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),

              // Quick Reply Chips
              SizedBox(
                height: 38,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  scrollDirection: Axis.horizontal,
                  itemCount: _quickReplies.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => ActionChip(
                    backgroundColor: Colors.white.withValues(alpha: 0.82),
                    side: BorderSide(color: Colors.white.withValues(alpha: 0.9)),
                    label: Text(_quickReplies[i], style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppTheme.textDark)),
                    onPressed: () => _send(_quickReplies[i]),
                  ),
                ),
              ),
              const SizedBox(height: 8),

              // Composer
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: LiquidGlassCard(
                  radius: 22,
                  opacity: 0.88,
                  padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _msgCtrl,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: const InputDecoration(
                            hintText: 'मैसेज लिखें...',
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                          ),
                        ),
                      ),
                      IconButton.filled(
                        style: IconButton.styleFrom(backgroundColor: const Color(0xFF006BD6)),
                        onPressed: _sending ? null : _send,
                        icon: _sending
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.send_rounded, color: Colors.white, size: 19),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
