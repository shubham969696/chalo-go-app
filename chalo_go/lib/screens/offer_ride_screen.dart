import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../services/locations.dart';
import '../theme/app_theme.dart';
import '../widgets/fare_breakdown_card.dart';

class OfferRideScreen extends StatefulWidget {
  final ApiService api;
  const OfferRideScreen({super.key, required this.api});

  @override
  State<OfferRideScreen> createState() => _OfferRideScreenState();
}

class _OfferRideScreenState extends State<OfferRideScreen> {
  PresetLocation _origin = kPilotLocations[0];
  PresetLocation _dest = kPilotLocations[3];
  String _vehicleType = 'car';
  int _seats = 3;
  bool _acceptsParcel = true;
  final _notesCtrl = TextEditingController();
  bool _posting = false;

  Future<void> _post() async {
    if (_origin.name == _dest.name) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('प्रस्थान और गंतव्य अलग चुनें।')),
      );
      return;
    }
    setState(() => _posting = true);
    try {
      await widget.api.offerRide(
        origin: _origin,
        dest: _dest,
        vehicleType: _vehicleType,
        totalSeats: _seats,
        acceptsParcel: _acceptsParcel,
        notes: _notesCtrl.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('आपकी राइड सफलतापूर्वक पोस्ट हो गई!')),
      );
      Navigator.pop(context);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.api.language);
    final dist = ApiService.estimateDistanceKm(_origin, _dest);
    final fare = ApiService.localEstimateRide(distanceKm: dist, vehicleType: _vehicleType);

    return Scaffold(
      appBar: AppBar(title: Text(s.offerRide)),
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
                    initialValue: _origin,
                    decoration: InputDecoration(labelText: s.isHi ? 'प्रस्थान स्थान' : 'Origin', prefixIcon: const Icon(Icons.trip_origin)),
                    items: kPilotLocations.map((l) => DropdownMenuItem(value: l, child: Text(l.name))).toList(),
                    onChanged: (v) => setState(() => _origin = v!),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<PresetLocation>(
                    initialValue: _dest,
                    decoration: InputDecoration(labelText: s.isHi ? 'गंतव्य स्थान' : 'Destination', prefixIcon: const Icon(Icons.flag_outlined)),
                    items: kPilotLocations.map((l) => DropdownMenuItem(value: l, child: Text(l.name))).toList(),
                    onChanged: (v) => setState(() => _dest = v!),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _vehicleType,
                    decoration: InputDecoration(labelText: s.isHi ? 'वाहन प्रकार' : 'Vehicle Type', prefixIcon: const Icon(Icons.directions_car)),
                    items: const [
                      DropdownMenuItem(value: 'bike', child: Text('Bike (बाइक)')),
                      DropdownMenuItem(value: 'auto', child: Text('Auto (ऑटो)')),
                      DropdownMenuItem(value: 'car', child: Text('Car (कार)')),
                      DropdownMenuItem(value: 'suv', child: Text('SUV (एसयूवी)')),
                    ],
                    onChanged: (v) => setState(() => _vehicleType = v!),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(s.isHi ? 'खाली सीटें:' : 'Seats:', style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(width: 12),
                      for (final n in [1, 2, 3, 4])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text('$n'),
                            selected: _seats == n,
                            onSelected: (_) => setState(() => _seats = n),
                          ),
                        ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: AppTheme.primaryGreen,
                    value: _acceptsParcel,
                    onChanged: (v) => setState(() => _acceptsParcel = v),
                    title: Text(s.isHi ? 'रास्ते में छोटा पार्सल भी ले जाएँ?' : 'Also carry parcels on route?'),
                  ),
                  TextField(
                    controller: _notesCtrl,
                    decoration: InputDecoration(
                      labelText: s.isHi ? 'यात्रा निर्देश (वैकल्पिक)' : 'Trip notes (optional)',
                      hintText: s.isHi ? 'जैसे: AC कार, समय पर प्रस्थान' : 'e.g. AC car, punctual departure',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(s.isHi ? 'सुझाया गया किराया और आपकी कमाई (प्रति सीट)' : 'Suggested Fare & Earning (per seat)', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          FareBreakdownCard(fare: fare, s: s),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _posting ? null : _post,
            icon: const Icon(Icons.publish),
            label: Text(s.isHi ? 'राइड पोस्ट करें' : 'Post Ride'),
          ),
        ],
      ),
    );
  }
}
