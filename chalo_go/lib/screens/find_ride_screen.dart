import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/locations.dart';
import '../theme/app_theme.dart';
import '../widgets/fare_breakdown_card.dart';

class FindRideScreen extends StatefulWidget {
  final ApiService api;
  const FindRideScreen({super.key, required this.api});

  @override
  State<FindRideScreen> createState() => _FindRideScreenState();
}

class _FindRideScreenState extends State<FindRideScreen> {
  PresetLocation _pickup = kPilotLocations[1]; // Chinhat
  PresetLocation _drop = kPilotLocations[3]; // Barabanki
  int _seats = 1;
  double _maxDetourKm = 12;
  bool _loading = false;
  List<RideMatch> _matches = [];
  bool _searched = false;

  Future<void> _search() async {
    if (_pickup.name == _drop.name) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('पिकअप और ड्रॉप अलग-अलग चुनें।')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      final res = await widget.api.searchRides(
        pickup: _pickup,
        drop: _drop,
        seats: _seats,
        maxDetourKm: _maxDetourKm,
      );
      setState(() {
        _matches = res;
        _searched = true;
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _book(RideMatch m, AppStrings s) async {
    final confirm = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.isHi ? 'बुकिंग की पुष्टि और किराया विवरण' : 'Confirm Booking & Fare Breakdown',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text('${_pickup.name} → ${_drop.name}  ($_seats सीट)', style: const TextStyle(color: AppTheme.textMuted)),
            const SizedBox(height: 12),
            FareBreakdownCard(fare: m.fare, s: s),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(s.isHi ? 'राइड अनुरोध भेजें' : 'Send Ride Request'),
            ),
          ],
        ),
      ),
    );
    if (confirm != true) return;
    try {
      final booking = await widget.api.bookRide(match: m, pickup: _pickup, drop: _drop, seats: _seats);
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(s.isHi ? 'बुकिंग अनुरोध भेजा गया!' : 'Booking Requested!'),
          content: Text(
            s.isHi
                ? 'ड्राइवर: ${booking.driverName}\nकुल किराया: ₹${booking.totalAmount.toStringAsFixed(0)}\nस्टार्ट OTP: ${booking.startOtp ?? "—"}\n\nबुकिंग टैब से स्थिति देखें और भुगतान करें।'
                : 'Driver: ${booking.driverName}\nTotal: ₹${booking.totalAmount.toStringAsFixed(0)}\nStart OTP: ${booking.startOtp ?? "—"}',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK')),
          ],
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.api.language);
    return Scaffold(
      appBar: AppBar(title: Text(s.findRide)),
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
                    decoration: InputDecoration(labelText: s.isHi ? 'पिकअप स्थान' : 'Pickup Location', prefixIcon: const Icon(Icons.my_location)),
                    items: kPilotLocations.map((l) => DropdownMenuItem(value: l, child: Text(l.name))).toList(),
                    onChanged: (v) => setState(() => _pickup = v!),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<PresetLocation>(
                    initialValue: _drop,
                    decoration: InputDecoration(labelText: s.isHi ? 'गंतव्य स्थान' : 'Drop Location', prefixIcon: const Icon(Icons.location_on)),
                    items: kPilotLocations.map((l) => DropdownMenuItem(value: l, child: Text(l.name))).toList(),
                    onChanged: (v) => setState(() => _drop = v!),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text(s.isHi ? 'सीटें:' : 'Seats:', style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(width: 12),
                      for (final n in [1, 2, 3])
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
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(s.isHi ? 'अधिकतम अतिरिक्त दूरी' : 'Max Extra Detour', style: const TextStyle(fontSize: 13)),
                      Text('${_maxDetourKm.round()} km', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                  Slider(
                    value: _maxDetourKm,
                    min: 3,
                    max: 20,
                    divisions: 17,
                    activeColor: AppTheme.primaryGreen,
                    onChanged: (v) => setState(() => _maxDetourKm = v),
                  ),
                  ElevatedButton.icon(
                    onPressed: _loading ? null : _search,
                    icon: const Icon(Icons.search),
                    label: Text(s.isHi ? 'रूट मैच खोजें' : 'Find Matching Rides'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
          else if (_searched && _matches.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  s.isHi
                      ? 'इस रूट और समय के लिए अभी कोई राइड नहीं मिली। अतिरिक्त दूरी सीमा बढ़ाकर या बाद में कोशिश करें।'
                      : 'No matching rides found for this corridor. Try increasing detour limit.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.textMuted),
                ),
              ),
            )
          else
            ..._matches.map((m) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor: AppTheme.softGreen,
                                  child: Text(m.ride.driverName.substring(0, 1), style: const TextStyle(color: AppTheme.primaryGreen, fontWeight: FontWeight.w700)),
                                ),
                                const SizedBox(width: 10),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(m.ride.driverName, style: const TextStyle(fontWeight: FontWeight.w700)),
                                        if (m.ride.driverVerified) ...[
                                          const SizedBox(width: 4),
                                          const Icon(Icons.verified, size: 15, color: AppTheme.emerald),
                                        ],
                                      ],
                                    ),
                                    Text('${m.ride.vehicleModel} • ★ ${m.ride.driverRating}', style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                                  ],
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(color: AppTheme.softGreen, borderRadius: BorderRadius.circular(20)),
                              child: Text('${m.matchScore.round()}% मैच', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.primaryGreen)),
                            ),
                          ],
                        ),
                        const Divider(height: 18),
                        Text('${m.ride.originName} → ${m.ride.destName}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                        const SizedBox(height: 4),
                        Text(
                          '${s.isHi ? "अतिरिक्त दूरी" : "Detour"}: +${m.totalDetourKm} km (${m.detourMin} min) • ${m.ride.availableSeats} ${s.isHi ? "सीट खाली" : "seats left"}',
                          style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('₹${m.fare.totalAmount.toStringAsFixed(0)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppTheme.primaryGreen)),
                                Text(s.isHi ? 'कमीशन सहित पारदर्शी किराया' : 'Transparent fare incl. fee', style: const TextStyle(fontSize: 10, color: AppTheme.textMuted)),
                              ],
                            ),
                            SizedBox(
                              width: 150,
                              child: ElevatedButton(
                                onPressed: () => _book(m, s),
                                child: Text(s.isHi ? 'बुक करें' : 'Book Ride'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                )),
        ],
      ),
    );
  }
}
