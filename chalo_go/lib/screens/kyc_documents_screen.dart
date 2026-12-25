import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

class _KycDocSpec {
  final String docType;
  final String title;
  final String subtitle;
  final String numberHint;
  final IconData icon;

  const _KycDocSpec({
    required this.docType,
    required this.title,
    required this.subtitle,
    required this.numberHint,
    required this.icon,
  });
}

/// Ola/Uber/Rapido-style real KYC & Vehicle Document Upload hub.
class KycDocumentsScreen extends StatefulWidget {
  final ApiService api;
  const KycDocumentsScreen({super.key, required this.api});

  @override
  State<KycDocumentsScreen> createState() => _KycDocumentsScreenState();
}

class _KycDocumentsScreenState extends State<KycDocumentsScreen> {
  static const _specs = <_KycDocSpec>[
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await widget.api.fetchKycDocs();
      final map = <String, Map<String, dynamic>>{};
      for (final d in list) {
        final t = d['docType']?.toString() ?? '';
        if (t.isNotEmpty && !map.containsKey(t)) map[t] = d;
      }
      if (mounted) setState(() => _uploaded = map);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openUploadSheet(_KycDocSpec spec) async {
    final existing = _uploaded[spec.docType];
    final numCtrl = TextEditingController(text: existing?['docNumberMasked']?.toString() ?? '');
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
              maxWidth: 1024,
              maxHeight: 1024,
              imageQuality: 72,
            );
            if (file == null) return;
            final bytes = await file.readAsBytes();
            setSheetState(() => pickedDataUri = 'data:image/jpeg;base64,${base64Encode(bytes)}');
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(12, 12, 12, MediaQuery.of(ctx).viewInsets.bottom + 14),
            child: LiquidGlassCard(
              radius: 26,
              opacity: 0.94,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(spec.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppTheme.textDark)),
                    const SizedBox(height: 3),
                    Text(spec.subtitle, style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                    const SizedBox(height: 12),
                    TextField(
                      controller: numCtrl,
                      decoration: InputDecoration(labelText: spec.numberHint),
                    ),
                    const SizedBox(height: 12),
                    if (pickedDataUri != null && pickedDataUri!.startsWith('data:image'))
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.memory(
                          base64Decode(pickedDataUri!.split(',').last),
                          height: 160,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      ),
                    const SizedBox(height: 12),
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
                      label: 'दस्तावेज़ अपलोड करें',
                      backgroundColor: const Color(0xFF006BD6),
                      foregroundColor: Colors.white,
                      loading: _uploadingType == spec.docType,
                      onPressed: () async {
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
                const SizedBox(height: 12),
                const Text('दस्तावेज़ और KYC', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppTheme.textDark)),
                const SizedBox(height: 4),
                const Text('Ola / Uber जैसा पूरा ड्राइवर व वाहन सत्यापन', style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
                const SizedBox(height: 14),
                // Progress Card
                LiquidGlassCard(
                  radius: 20,
                  opacity: 0.80,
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
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 8,
                          backgroundColor: Colors.black.withValues(alpha: 0.08),
                          valueColor: const AlwaysStoppedAnimation(Color(0xFF006BD6)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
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
                              opacity: 0.78,
                              padding: const EdgeInsets.all(13),
                              onTap: () => _openUploadSheet(spec),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(13),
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
                                            color: const Color(0xFF006BD6).withValues(alpha: 0.12),
                                            child: Icon(spec.icon, color: const Color(0xFF006BD6), size: 24),
                                          ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(spec.title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                                        const SizedBox(height: 2),
                                        Text(
                                          doc?['docNumberMasked']?.toString().isNotEmpty == true
                                              ? 'नंबर: ${doc!['docNumberMasked']}'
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
