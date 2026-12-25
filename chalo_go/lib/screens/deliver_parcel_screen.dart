import 'package:material_ui/material_ui.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

class DeliverParcelScreen extends StatefulWidget {
  final ApiService api;
  const DeliverParcelScreen({super.key, required this.api});

  @override
  State<DeliverParcelScreen> createState() => _DeliverParcelScreenState();
}

class _DeliverParcelScreenState extends State<DeliverParcelScreen> {
  List<ParcelModel> _parcels = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await widget.api.fetchParcels(mine: false);
      setState(() => _parcels = list);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _accept(ParcelModel p, AppStrings s) async {
    bool confirmed = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: AppTheme.surfaceBg,
          title: Text(s.isHi ? 'पार्सल डिलीवरी स्वीकार करें' : 'Accept Parcel Delivery'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${p.pickupName} → ${p.dropName}', style: const TextStyle(fontWeight: FontWeight.w700)),
              Text('${p.size.toUpperCase()} · ${p.weightKg} kg · कमाई: ₹${p.providerEarning.toStringAsFixed(0)}'),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: confirmed,
                activeColor: AppTheme.primaryGreen,
                onChanged: (v) => setD(() => confirmed = v ?? false),
                title: Text(
                  s.isHi ? 'मेरे पास क्षमता है और मैं सुरक्षा नियमों का पालन करूँगा/करूँगी।' : 'I confirm capacity & safety rules.',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.isHi ? 'रद्द करें' : 'Cancel')),
            ElevatedButton(
              onPressed: confirmed ? () => Navigator.pop(ctx, true) : null,
              child: Text(s.isHi ? 'स्वीकार करें' : 'Accept'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.parcelAction(p.id, 'accept', body: {'capacityAndRulesConfirmed': true});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.isHi ? 'पार्सल स्वीकार किया गया! पिकअप पर OTP लें।' : 'Parcel accepted!')),
      );
      _load();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _verifyOtpAction(ParcelModel p, String stage, AppStrings s) async {
    final otpCtrl = TextEditingController(
      text: widget.api.demoMode ? (stage == 'pickup' ? (p.pickupOtp ?? '') : (p.deliveryOtp ?? '')) : '',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.surfaceBg,
        title: Text(stage == 'pickup' ? (s.isHi ? 'पिकअप OTP सत्यापन' : 'Verify Pickup OTP') : (s.isHi ? 'डिलीवरी OTP सत्यापन' : 'Verify Delivery OTP')),
        content: TextField(
          controller: otpCtrl,
          keyboardType: TextInputType.number,
          maxLength: 4,
          decoration: const InputDecoration(labelText: '4-digit OTP'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Verify')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.parcelAction(p.id, stage, body: {
        'otp': otpCtrl.text.trim(),
        'conditionNote': stage == 'pickup' ? 'सही हालत में प्राप्त' : 'सुरक्षित सौंपा गया',
      });
      _load();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.api.language);
    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FigmaTopBar(
                eyebrow: s.isHi ? '01  /  पार्सल पहुँचाएँ' : '01  /  Deliver Parcels',
                onBack: () => Navigator.pop(context),
                trailing: IconButton(icon: const Icon(Icons.refresh_rounded, color: AppTheme.textDark), onPressed: _load),
              ),
              const SizedBox(height: 16),
              Text(
                s.isHi ? 'रूट पर पार्सल अनुरोध' : 'Parcels on your route',
                style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w800, color: AppTheme.textDark),
              ),
              const SizedBox(height: 4),
              Text(
                s.isHi ? '1 पार्सल = 1 कैरियर = सीधा पिकअप से ड्रॉप।' : '1 Parcel = 1 Carrier = Direct delivery.',
                style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: AppTheme.primaryGreen))
                    : _parcels.isEmpty
                        ? Center(
                            child: FigmaInfoBanner(
                              icon: Icons.inventory_2_outlined,
                              text: s.isHi ? 'अभी कोई खुला पार्सल अनुरोध नहीं है।' : 'No open parcel requests right now.',
                            ),
                          )
                        : ListView.builder(
                            itemCount: _parcels.length,
                            itemBuilder: (_, i) {
                              final p = _parcels[i];
                              return Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.all(15),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: AppTheme.cardBorder),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        FigmaPill(
                                          label: s.statusLabel(p.status),
                                          background: p.status == 'open' ? AppTheme.warningBg : AppTheme.softGreen,
                                          foreground: p.status == 'open' ? AppTheme.warningText : AppTheme.textDark,
                                        ),
                                        FigmaPill(
                                          label: '+₹${p.providerEarning.toStringAsFixed(0)} कमाई',
                                          background: AppTheme.lime,
                                          foreground: AppTheme.textDark,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Text('${p.pickupName} → ${p.dropName}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: AppTheme.textDark)),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${p.parcelType.toUpperCase()} · ${p.size.toUpperCase()} · ${p.weightKg} kg${p.isFragile ? " · नाज़ुक" : ""}',
                                      style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                                    ),
                                    if (p.description != null && p.description!.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 5),
                                        child: Text(p.description!, style: const TextStyle(fontSize: 12, color: AppTheme.textDark)),
                                      ),
                                    const SizedBox(height: 12),
                                    if (p.status == 'open')
                                      FigmaPrimaryButton(
                                        label: s.isHi ? 'पार्सल स्वीकार करें' : 'Accept Parcel',
                                        backgroundColor: const Color(0xFF006BD6),
                                        foregroundColor: Colors.white,
                                        onPressed: () => _accept(p, s),
                                      )
                                    else if (p.status == 'pickup_pending')
                                      FigmaPrimaryButton(
                                        label: s.isHi ? 'पिकअप OTP दर्ज करें' : 'Enter Pickup OTP',
                                        backgroundColor: const Color(0xFFFF7A00),
                                        foregroundColor: Colors.white,
                                        onPressed: () => _verifyOtpAction(p, 'pickup', s),
                                      )
                                    else if (p.status == 'in_transit')
                                      FigmaPrimaryButton(
                                        label: s.isHi ? 'डिलीवरी OTP दर्ज करें' : 'Enter Delivery OTP',
                                        backgroundColor: AppTheme.emerald,
                                        foregroundColor: Colors.white,
                                        onPressed: () => _verifyOtpAction(p, 'deliver', s),
                                      ),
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
