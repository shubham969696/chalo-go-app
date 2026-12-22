import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class BookingsScreen extends StatefulWidget {
  final ApiService api;
  const BookingsScreen({super.key, required this.api});

  @override
  State<BookingsScreen> createState() => _BookingsScreenState();
}

class _BookingsScreenState extends State<BookingsScreen> {
  List<RideBookingModel> _rides = [];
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
      final r = await widget.api.fetchRideBookings();
      final p = await widget.api.fetchParcels(mine: true);
      setState(() {
        _rides = r;
        _parcels = p;
      });
    } catch (_) {
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _pay(String type, String id) async {
    try {
      await widget.api.payBooking(bookingType: type, bookingId: id, method: 'upi');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('मॉक UPI भुगतान सत्यापित और पूरा हुआ!')),
      );
      _load();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.api.language);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.navBookings),
          actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
          bottom: TabBar(
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: [
              Tab(text: s.isHi ? 'राइड बुकिंग (${_rides.length})' : 'Rides (${_rides.length})'),
              Tab(text: s.isHi ? 'पार्सल (${_parcels.length})' : 'Parcels (${_parcels.length})'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  _rides.isEmpty
                      ? Center(child: Text(s.isHi ? 'अभी कोई राइड बुकिंग नहीं है।' : 'No ride bookings yet.'))
                      : ListView.builder(
                          padding: const EdgeInsets.all(14),
                          itemCount: _rides.length,
                          itemBuilder: (_, i) {
                            final b = _rides[i];
                            final isDriver = widget.api.user?.id == b.driverId;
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
                                          label: Text(s.statusLabel(b.status), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                          backgroundColor: AppTheme.softGreen,
                                          visualDensity: VisualDensity.compact,
                                        ),
                                        Text('₹${b.totalAmount.toStringAsFixed(0)}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppTheme.primaryGreen)),
                                      ],
                                    ),
                                    Text('${b.pickupName} → ${b.dropName}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                    Text(
                                      '${b.seatsRequested} सीट • ${s.isHi ? "भुगतान" : "Payment"}: ${b.paymentStatus}',
                                      style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                                    ),
                                    if (b.startOtp != null)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: Text('Start OTP: ${b.startOtp}', style: const TextStyle(fontWeight: FontWeight.w800, color: AppTheme.saffron)),
                                      ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        if (b.paymentStatus != 'paid' && !isDriver && b.status != 'cancelled')
                                          Expanded(
                                            child: ElevatedButton(
                                              onPressed: () => _pay('ride', b.id),
                                              child: Text(s.isHi ? 'UPI भुगतान करें' : 'Pay Now (UPI)'),
                                            ),
                                          ),
                                        if (isDriver && b.status == 'requested')
                                          Expanded(
                                            child: ElevatedButton(
                                              onPressed: () async {
                                                await widget.api.rideBookingAction(b.id, 'accept');
                                                _load();
                                              },
                                              child: Text(s.isHi ? 'स्वीकार करें' : 'Accept'),
                                            ),
                                          ),
                                        if (b.status != 'cancelled' && b.status != 'completed') ...[
                                          const SizedBox(width: 8),
                                          TextButton(
                                            onPressed: () async {
                                              await widget.api.rideBookingAction(b.id, 'cancel');
                                              _load();
                                            },
                                            child: Text(s.isHi ? 'रद्द करें' : 'Cancel', style: const TextStyle(color: AppTheme.danger)),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                  _parcels.isEmpty
                      ? Center(child: Text(s.isHi ? 'अभी कोई पार्सल रिकॉर्ड नहीं है।' : 'No parcels yet.'))
                      : ListView.builder(
                          padding: const EdgeInsets.all(14),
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
                                          backgroundColor: AppTheme.softSaffron,
                                          visualDensity: VisualDensity.compact,
                                        ),
                                        Text('₹${p.totalAmount.toStringAsFixed(0)}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppTheme.saffron)),
                                      ],
                                    ),
                                    Text('${p.pickupName} → ${p.dropName}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                    Text('${p.size.toUpperCase()} • ${p.weightKg} kg • ${p.paymentStatus}', style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                                    if (p.pickupOtp != null || p.deliveryOtp != null)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: Text(
                                          'Pickup OTP: ${p.pickupOtp ?? "—"}   |   Delivery OTP: ${p.deliveryOtp ?? "—"}',
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.primaryGreen),
                                        ),
                                      ),
                                    if (p.paymentStatus != 'paid' && widget.api.user?.id == p.senderId) ...[
                                      const SizedBox(height: 8),
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(backgroundColor: AppTheme.saffron),
                                        onPressed: () => _pay('parcel', p.id),
                                        child: Text(s.isHi ? 'पार्सल भुगतान करें' : 'Pay Parcel'),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ],
              ),
      ),
    );
  }
}
