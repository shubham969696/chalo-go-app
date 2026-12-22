import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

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
          title: Text(s.isHi ? 'पार्सल डिलीवरी स्वीकार करें' : 'Accept Parcel Delivery'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${p.pickupName} → ${p.dropName}', style: const TextStyle(fontWeight: FontWeight.w700)),
              Text('${p.size.toUpperCase()} • ${p.weightKg} kg • कमाई: ₹${p.providerEarning.toStringAsFixed(0)}'),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: confirmed,
                onChanged: (v) => setD(() => confirmed = v ?? false),
                title: Text(
                  s.isHi
                      ? 'मेरे पास क्षमता है और मैं प्रतिबंधित सामान नियमों का पालन करूँगा/करूँगी।'
                      : 'I confirm capacity and prohibited-item safety rules.',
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
        SnackBar(content: Text(s.isHi ? 'पार्सल स्वीकार किया गया! पिकअप पर OTP लें।' : 'Parcel accepted! Verify OTP at pickup.')),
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
        title: Text(stage == 'pickup'
            ? (s.isHi ? 'पिकअप OTP सत्यापन' : 'Verify Pickup OTP')
            : (s.isHi ? 'डिलीवरी OTP सत्यापन' : 'Verify Delivery OTP')),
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
      appBar: AppBar(
        title: Text(s.deliverParcel),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _parcels.isEmpty
              ? Center(child: Text(s.isHi ? 'अभी कोई खुला पार्सल अनुरोध नहीं है।' : 'No open parcel requests right now.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _parcels.length,
                  itemBuilder: (_, i) {
                    final p = _parcels[i];
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Chip(
                                  label: Text(s.statusLabel(p.status), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                  backgroundColor: AppTheme.softGreen,
                                  visualDensity: VisualDensity.compact,
                                ),
                                Text(
                                  '+₹${p.providerEarning.toStringAsFixed(0)} कमाई',
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.emerald),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text('${p.pickupName} → ${p.dropName}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                            const SizedBox(height: 4),
                            Text(
                              '${p.parcelType.toUpperCase()} • ${p.size.toUpperCase()} • ${p.weightKg} kg${p.isFragile ? " • नाज़ुक" : ""}',
                              style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                            ),
                            if (p.description != null && p.description!.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(p.description!, style: const TextStyle(fontSize: 12)),
                              ),
                            const SizedBox(height: 10),
                            if (p.status == 'open')
                              ElevatedButton(
                                onPressed: () => _accept(p, s),
                                child: Text(s.isHi ? 'पार्सल स्वीकार करें' : 'Accept Parcel'),
                              )
                            else if (p.status == 'pickup_pending')
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.saffron),
                                onPressed: () => _verifyOtpAction(p, 'pickup', s),
                                child: Text(s.isHi ? 'पिकअप OTP दर्ज करें' : 'Enter Pickup OTP'),
                              )
                            else if (p.status == 'in_transit')
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.emerald),
                                onPressed: () => _verifyOtpAction(p, 'deliver', s),
                                child: Text(s.isHi ? 'डिलीवरी OTP दर्ज करें' : 'Enter Delivery OTP'),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
