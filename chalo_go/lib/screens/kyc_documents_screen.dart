import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

class _KycDocSpec {
  final String docType;
  final String title;
  final String subtitle;
  final String numberHint;
  final IconData icon;
  final bool isFaceSelfie;

  const _KycDocSpec({
    required this.docType,
    required this.title,
    required this.subtitle,
    required this.numberHint,
    required this.icon,
    this.isFaceSelfie = false,
  });
}

/// Ola/Uber/Rapido-style real KYC & Vehicle Document Upload hub:
/// - Official DigiLocker OAuth2 connection card (honest partner API status!)
/// - Live Front-Camera Face Selfie KYC (`face_selfie`)
/// - Aadhaar / ID, Driving License, Vehicle RC, Insurance & Vehicle Photo
class KycDocumentsScreen extends StatefulWidget {
  final ApiService api;
  const KycDocumentsScreen({super.key, required this.api});

  @override
  State<KycDocumentsScreen> createState() => _KycDocumentsScreenState();
}

class _KycDocumentsScreenState extends State<KycDocumentsScreen> {
  static const _specs = <_KycDocSpec>[
    _KycDocSpec(
      docType: 'face_selfie',
      title: 'चेहरा सेल्फी (Live Face KYC)',
      subtitle: 'सामने के कैमरे से अपनी साफ़ सेल्फी लें',
      numberHint: 'पूरा नाम (आधार के अनुसार)',
      icon: Icons.face_retouching_natural_rounded,
      isFaceSelfie: true,
    ),
    _KycDocSpec(
      docType: 'identity',
      title: 'आधार कार्ड / पहचान पत्र',
      subtitle: 'सामने की साफ़ फ़ोटो अपलोड करें',
      numberHint: 'आधार / ID नंबर (अंतिम 4 अंक या पूरा)',
      icon: Icons.badge_rounded,
    ),
    _KycDocSpec(
      docType: 'driving_license',
      title: 'ड्राइविंग लाइसेंस (DL)',
      subtitle: 'मान्य बाइक/ऑटो/कार ड्राइविंग लाइसेंस',
      numberHint: 'जैसे: UP32 20261234567',
      icon: Icons.credit_card_rounded,
    ),
    _KycDocSpec(
      docType: 'rc',
      title: 'वाहन RC (बाइक/गाड़ी कागज़)',
      subtitle: 'रजिस्ट्रेशन सर्टिफिकेट की साफ़ फ़ोटो',
      numberHint: 'गाड़ी नंबर (जैसे: UP32AB1234)',
      icon: Icons.description_rounded,
    ),
    _KycDocSpec(
      docType: 'insurance',
      title: 'वाहन बीमा (Insurance Paper)',
      subtitle: 'चालू पॉलिसी की फ़ोटो अपलोड करें',
      numberHint: 'पॉलिसी नंबर',
      icon: Icons.verified_user_rounded,
    ),
    _KycDocSpec(
      docType: 'vehicle_photo',
      title: 'गाड़ी / बाइक की फ़ोटो',
      subtitle: 'नंबर प्लेट साफ़ दिखाई देनी चाहिए',
      numberHint: 'मॉडल (जैसे: Honda Shine / Swift)',
      icon: Icons.two_wheeler_rounded,
    ),
  ];

  final _picker = ImagePicker();
  Map<String, Map<String, dynamic>> _uploaded = {};
  bool _loading = true;
  String? _uploadingType;

  // DigiLocker status
  bool _digiConfigured = false;
  bool _digiLoading = false;
  String _digiPortalUrl = 'https://www.digilocker.gov.in/';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        widget.api.fetchKycDocs().catchError((_) => <Map<String, dynamic>>[]),
        widget.api.fetchDigiLockerStatus().catchError((_) => <String, dynamic>{}),
      ]);
      final list = results[0] as List<Map<String, dynamic>>;
      final digi = results[1] as Map<String, dynamic>;
      final map = <String, Map<String, dynamic>>{};
      for (final d in list) {
        final t = d['docType']?.toString() ?? '';
        if (t.isNotEmpty && !map.containsKey(t)) map[t] = d;
      }
      if (mounted) {
        setState(() {
          _uploaded = map;
          _digiConfigured = digi['configured'] == true;
          _digiPortalUrl = digi['portalUrl']?.toString() ?? _digiPortalUrl;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _connectDigiLocker() async {
    if (_digiLoading) return;
    setState(() => _digiLoading = true);
    try {
      final res = await widget.api.startDigiLockerAuth();
      final authUrl = res['authorizeUrl']?.toString() ?? '';
      if (authUrl.isEmpty) {
        throw Exception('DigiLocker लिंक प्राप्त नहीं हुआ।');
      }
      final uri = Uri.parse(authUrl);
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ब्राउज़र में DigiLocker नहीं खुल सका।')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFFF3F8FF),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Row(
            children: [
              Icon(Icons.account_balance_rounded, color: Color(0xFF0052CC)),
              SizedBox(width: 8),
              Flexible(child: Text('DigiLocker कनेक्ट करें', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900))),
            ],
          ),
          content: Text(
            '$msg\n\nसरकारी DigiLocker OAuth2 के लिए Admin को Render सर्वर पर approved Partner API keys (DIGILOCKER_CLIENT_ID, DIGILOCKER_CLIENT_SECRET, DIGILOCKER_REDIRECT_URI) जोड़नी होती हैं।\n\nतब तक आप नीचे से Face Selfie और दस्तावेज़ अपलोड करके KYC पूरा कर सकते हैं।',
            style: const TextStyle(fontSize: 13, height: 1.45, color: AppTheme.textDark),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await launchUrl(Uri.parse(_digiPortalUrl), mode: LaunchMode.externalApplication);
              },
              child: const Text('DigiLocker वेबसाइट खोलें'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF006BD6), foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('ठीक है'),
            ),
          ],
        ),
      );
    } finally {
      if (mounted) setState(() => _digiLoading = false);
    }
  }

  Future<void> _openUploadSheet(_KycDocSpec spec) async {
    final existing = _uploaded[spec.docType];
    final numCtrl = TextEditingController(
      text: existing?['docNumberMasked']?.toString() ??
          (spec.isFaceSelfie ? (widget.api.user?.name ?? '') : ''),
    );
    String? pickedDataUri = existing?['fileRef']?.toString();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          Future<void> pick(ImageSource src) async {
            final file = await _picker.pickImage(
              source: src,
              preferredCameraDevice: spec.isFaceSelfie ? CameraDevice.front : CameraDevice.rear,
              maxWidth: spec.isFaceSelfie ? 800 : 1024,
              maxHeight: spec.isFaceSelfie ? 800 : 1024,
              imageQuality: 74,
            );
            if (file == null) return;
            final bytes = await file.readAsBytes();
            setSheetState(() => pickedDataUri = 'data:image/jpeg;base64,${base64Encode(bytes)}');
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(12, 12, 12, MediaQuery.of(ctx).viewInsets.bottom + 14),
            child: LiquidGlassCard(
              radius: 26,
              opacity: 0.96,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFF006BD6).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(spec.icon, color: const Color(0xFF006BD6), size: 22),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(spec.title, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900, color: AppTheme.textDark)),
                              Text(spec.subtitle, style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (spec.isFaceSelfie) ...[
                      Center(
                        child: Container(
                          width: 170,
                          height: 205,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(90),
                            color: const Color(0xFFEAF3FF),
                            border: Border.all(
                              color: pickedDataUri != null ? AppTheme.emerald : const Color(0xFF006BD6),
                              width: 3,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF006BD6).withValues(alpha: 0.15),
                                blurRadius: 14,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: pickedDataUri != null && pickedDataUri!.startsWith('data:image')
                              ? Image.memory(
                                  base64Decode(pickedDataUri!.split(',').last),
                                  fit: BoxFit.cover,
                                )
                              : const Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.face_rounded, size: 70, color: Color(0xFF006BD6)),
                                    SizedBox(height: 6),
                                    Text(
                                      'चेहरा साफ़\nरोशनी में रखें',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF0052CC)),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ] else if (pickedDataUri != null && pickedDataUri!.startsWith('data:image')) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.memory(
                          base64Decode(pickedDataUri!.split(',').last),
                          height: 160,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    TextField(
                      controller: numCtrl,
                      decoration: InputDecoration(labelText: spec.numberHint),
                    ),
                    const SizedBox(height: 12),
                    if (spec.isFaceSelfie)
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => pick(ImageSource.camera),
                          icon: const Icon(Icons.camera_front_rounded, size: 20),
                          label: const Text('सामने के कैमरे से Live सेल्फी लें', style: TextStyle(fontWeight: FontWeight.w800)),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            foregroundColor: const Color(0xFF0052CC),
                            side: const BorderSide(color: Color(0xFF006BD6), width: 1.4),
                          ),
                        ),
                      )
                    else
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => pick(ImageSource.camera),
                              icon: const Icon(Icons.camera_alt_rounded, size: 18),
                              label: const Text('कैमरा'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => pick(ImageSource.gallery),
                              icon: const Icon(Icons.photo_library_rounded, size: 18),
                              label: const Text('गैलरी'),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 12),
                    FigmaPrimaryButton(
                      label: spec.isFaceSelfie ? 'Face KYC सेल्फी जमा करें' : 'दस्तावेज़ अपलोड करें',
                      backgroundColor: const Color(0xFF006BD6),
                      foregroundColor: Colors.white,
                      loading: _uploadingType == spec.docType,
                      onPressed: () async {
                        if (spec.isFaceSelfie && (pickedDataUri == null || !pickedDataUri!.startsWith('data:image'))) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(content: Text('कृपया पहले सामने के कैमरे से अपनी Live सेल्फी लें।')),
                          );
                          return;
                        }
                        if (pickedDataUri == null && numCtrl.text.trim().isEmpty) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(content: Text('कृपया फ़ोटो चुनें या दस्तावेज़ नंबर लिखें।')),
                          );
                          return;
                        }
                        Navigator.pop(ctx);
                        setState(() => _uploadingType = spec.docType);
                        try {
                          await widget.api.submitKycDoc(
                            spec.docType,
                            numCtrl.text.trim(),
                            fileRef: pickedDataUri,
                          );
                          await _load();
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('${spec.title} अपलोड हो गया (समीक्षाधीन)! ✅'),
                              backgroundColor: AppTheme.primaryGreen,
                            ),
                          );
                        } catch (e) {
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: AppTheme.danger),
                          );
                        } finally {
                          if (mounted) setState(() => _uploadingType = null);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _statusPill(String? status) {
    if (status == 'verified') {
      return const FigmaPill(label: 'सत्यापित ✓', background: Color(0xFFD8F5E3), foreground: Color(0xFF0C6B37));
    }
    if (status == 'pending') {
      return const FigmaPill(label: 'समीक्षाधीन', background: Color(0xFFFFF3CD), foreground: Color(0xFF8A5300));
    }
    if (status == 'rejected') {
      return const FigmaPill(label: 'दोबारा भेजें', background: Color(0xFFFEE4E2), foreground: AppTheme.danger);
    }
    return const FigmaPill(label: 'अपलोड करें', background: Color(0xFFE6F0FF), foreground: Color(0xFF006BD6));
  }

  @override
  Widget build(BuildContext context) {
    final doneCount = _uploaded.length;
    final progress = (doneCount / _specs.length).clamp(0.0, 1.0);

    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FigmaTopBar(eyebrow: 'सेटिंग्स / KYC सत्यापन', onBack: () => Navigator.pop(context)),
                const SizedBox(height: 10),
                const Text('दस्तावेज़ और KYC', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900, color: AppTheme.textDark)),
                const SizedBox(height: 3),
                const Text('DigiLocker · Live Face सेल्फी · वाहन कागज़ सत्यापन', style: TextStyle(fontSize: 12.5, color: AppTheme.textMuted)),
                const SizedBox(height: 12),

                // Official DigiLocker OAuth2 Connection Card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF0B3D91), Color(0xFF1464D9)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0B3D91).withValues(alpha: 0.25),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
                        ),
                        child: const Icon(Icons.verified_rounded, color: Colors.white, size: 25),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Flexible(
                                  child: Text(
                                    'DigiLocker से KYC जोड़ें',
                                    style: TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w900),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: _digiConfigured ? const Color(0xFF22C55E) : const Color(0xFFFFB020),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    _digiConfigured ? 'LIVE' : 'SETUP',
                                    style: const TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w900),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _digiConfigured
                                  ? 'आधार और DL सीधे DigiLocker से सत्यापित करें'
                                  : 'Partner API सेट होने पर एक-क्लिक सत्यापन चालू होगा',
                              style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: _digiLoading ? null : _connectDigiLocker,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF0B3D91),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          minimumSize: Size.zero,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: _digiLoading
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('जोड़ें', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Progress Card
                LiquidGlassCard(
                  radius: 18,
                  opacity: 0.82,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('सत्यापन प्रगति', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                          Text('$doneCount / ${_specs.length} अपलोड', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF006BD6))),
                        ],
                      ),
                      const SizedBox(height: 7),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 7,
                          backgroundColor: Colors.black.withValues(alpha: 0.08),
                          valueColor: const AlwaysStoppedAnimation(Color(0xFF006BD6)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator(color: Color(0xFF006BD6)))
                      : ListView.separated(
                          itemCount: _specs.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (_, i) {
                            final spec = _specs[i];
                            final doc = _uploaded[spec.docType];
                            final status = doc?['status']?.toString();
                            final hasImg = doc?['fileRef']?.toString().startsWith('data:image') == true;
                            return LiquidGlassCard(
                              radius: 20,
                              opacity: 0.80,
                              padding: const EdgeInsets.all(13),
                              onTap: () => _openUploadSheet(spec),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(spec.isFaceSelfie ? 25 : 13),
                                    child: hasImg
                                        ? Image.memory(
                                            base64Decode(doc!['fileRef'].toString().split(',').last),
                                            width: 50,
                                            height: 50,
                                            fit: BoxFit.cover,
                                          )
                                        : Container(
                                            width: 50,
                                            height: 50,
                                            color: spec.isFaceSelfie
                                                ? const Color(0xFFFF7A00).withValues(alpha: 0.14)
                                                : const Color(0xFF006BD6).withValues(alpha: 0.12),
                                            child: Icon(
                                              spec.icon,
                                              color: spec.isFaceSelfie ? const Color(0xFFE66A00) : const Color(0xFF006BD6),
                                              size: 25,
                                            ),
                                          ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(spec.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                                        const SizedBox(height: 2),
                                        Text(
                                          doc?['docNumberMasked']?.toString().isNotEmpty == true
                                              ? (spec.isFaceSelfie ? 'नाम: ${doc!['docNumberMasked']}' : 'नंबर: ${doc!['docNumberMasked']}')
                                              : spec.subtitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  _uploadingType == spec.docType
                                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                                      : _statusPill(status),
                                ],
                              ),
                            );
                          },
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
