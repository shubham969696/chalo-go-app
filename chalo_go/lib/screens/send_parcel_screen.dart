import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../services/locations.dart';
import '../theme/app_theme.dart';
import '../widgets/fare_breakdown_card.dart';

class SendParcelScreen extends StatefulWidget {
  final ApiService api;
  const SendParcelScreen({super.key, required this.api});

  @override
  State<SendParcelScreen> createState() => _SendParcelScreenState();
}

class _SendParcelScreenState extends State<SendParcelScreen> {
  PresetLocation _pickup = kPilotLocations[1];
  PresetLocation _drop = kPilotLocations[3];
  String _parcelType = 'document';
  String _size = 'small';
  double _weightKg = 1.5;
  bool _fragile = false;
  bool _prohibitedConfirmed = false;
  final _recvNameCtrl = TextEditingController(text: 'सुनील गुप्ता');
  final _recvPhoneCtrl = TextEditingController(text: '9800001122');
  final _descCtrl = TextEditingController();
  bool _submitting = false;

  Future<void> _submit(AppStrings s) async {
    if (!_prohibitedConfirmed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.isHi
              ? 'कृपया पुष्टि करें कि पार्सल में कोई प्रतिबंधित सामान नहीं है।'
              : 'Please confirm no prohibited items are inside.'),
        ),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      final p = await widget.api.createParcel(
        pickup: _pickup,
        drop: _drop,
        receiverName: _recvNameCtrl.text.trim(),
        receiverPhone: _recvPhoneCtrl.text.trim(),
        parcelType: _parcelType,
        size: _size,
        weightKg: _weightKg,
        isFragile: _fragile,
        description: _descCtrl.text.trim(),
        prohibitedConfirmed: _prohibitedConfirmed,
      );
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(s.isHi ? 'पार्सल अनुरोध पोस्ट हुआ!' : 'Parcel Request Posted!'),
          content: Text(
            s.isHi
                ? 'कुल शुल्क: ₹${p.totalAmount.toStringAsFixed(0)}\nपिकअप OTP: ${p.pickupOtp ?? "—"}\nडिलीवरी OTP: ${p.deliveryOtp ?? "—"}\n\nडिलीवरी OTP प्राप्तकर्ता को साझा करें।'
                : 'Total: ₹${p.totalAmount.toStringAsFixed(0)}\nPickup OTP: ${p.pickupOtp ?? "—"}\nDelivery OTP: ${p.deliveryOtp ?? "—"}',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                Navigator.pop(context);
              },
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.api.language);
    final dist = ApiService.estimateDistanceKm(_pickup, _drop);
    final fare = ApiService.localEstimateParcel(
      distanceKm: dist,
      size: _size,
      weightKg: _weightKg,
      isFragile: _fragile,
    );

    return Scaffold(
      appBar: AppBar(title: Text(s.sendParcel)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<PresetLocation>(
                    initialValue: _pickup,
                    decoration: InputDecoration(labelText: s.isHi ? 'पिकअप स्थान' : 'Pickup Location'),
                    items: kPilotLocations.map((l) => DropdownMenuItem(value: l, child: Text(l.name))).toList(),
                    onChanged: (v) => setState(() => _pickup = v!),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<PresetLocation>(
                    initialValue: _drop,
                    decoration: InputDecoration(labelText: s.isHi ? 'डिलीवरी स्थान' : 'Drop Location'),
                    items: kPilotLocations.map((l) => DropdownMenuItem(value: l, child: Text(l.name))).toList(),
                    onChanged: (v) => setState(() => _drop = v!),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _recvNameCtrl,
                    decoration: InputDecoration(labelText: s.isHi ? 'प्राप्तकर्ता का नाम *' : 'Receiver Name *'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _recvPhoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(labelText: s.isHi ? 'प्राप्तकर्ता का मोबाइल *' : 'Receiver Phone *'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _parcelType,
                          decoration: InputDecoration(labelText: s.isHi ? 'प्रकार' : 'Type'),
                          items: const [
                            DropdownMenuItem(value: 'document', child: Text('दस्तावेज़ / Doc')),
                            DropdownMenuItem(value: 'food', child: Text('खाना / Food')),
                            DropdownMenuItem(value: 'clothes', child: Text('कपड़े / Clothes')),
                            DropdownMenuItem(value: 'medicine', child: Text('दवाइयाँ / Medicine')),
                            DropdownMenuItem(value: 'electronics', child: Text('इलेक्ट्रॉनिक्स')),
                            DropdownMenuItem(value: 'other', child: Text('अन्य / Other')),
                          ],
                          onChanged: (v) => setState(() => _parcelType = v!),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _size,
                          decoration: InputDecoration(labelText: s.isHi ? 'आकार' : 'Size'),
                          items: const [
                            DropdownMenuItem(value: 'small', child: Text('Small')),
                            DropdownMenuItem(value: 'medium', child: Text('Medium')),
                            DropdownMenuItem(value: 'large', child: Text('Large')),
                          ],
                          onChanged: (v) => setState(() => _size = v!),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(s.isHi ? 'वज़न (kg):' : 'Weight (kg):', style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text('${_weightKg.toStringAsFixed(1)} kg', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                  Slider(
                    value: _weightKg,
                    min: 0.5,
                    max: 20,
                    divisions: 39,
                    activeColor: AppTheme.saffron,
                    onChanged: (v) => setState(() => _weightKg = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _fragile,
                    activeThumbColor: AppTheme.saffron,
                    onChanged: (v) => setState(() => _fragile = v),
                    title: Text(s.isHi ? 'नाज़ुक वस्तु (विशेष हैंडलिंग +₹20)' : 'Fragile item (+₹20 handling)'),
                  ),
                  TextField(
                    controller: _descCtrl,
                    decoration: InputDecoration(
                      labelText: s.isHi ? 'सामग्री का विवरण' : 'Parcel description',
                      hintText: s.isHi ? 'जैसे: सीलबंद फाइलें / टिफ़िन' : 'e.g. sealed envelope / box',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.softSaffron,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _prohibitedConfirmed,
                      activeColor: AppTheme.saffron,
                      onChanged: (v) => setState(() => _prohibitedConfirmed = v ?? false),
                      title: Text(
                        s.isHi
                            ? 'मैं पुष्टि करता/करती हूँ कि इसमें हथियार, नशीले पदार्थ, ज्वलनशील रसायन या अवैध/प्रतिबंधित वस्तु नहीं है।'
                            : 'I confirm this parcel contains no weapons, drugs, flammables, or prohibited items.',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          FareBreakdownCard(fare: fare, s: s),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.saffron),
            onPressed: _submitting ? null : () => _submit(s),
            icon: const Icon(Icons.send),
            label: Text(s.isHi ? 'पार्सल अनुरोध पोस्ट करें' : 'Post Parcel Request'),
          ),
        ],
      ),
    );
  }
}
