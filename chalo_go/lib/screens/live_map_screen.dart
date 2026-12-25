import 'dart:async';
import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';
import '../services/locations.dart';
import '../services/location_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

/// Ola/Uber/Rapido-style real-time interactive map & live GPS tracker
/// using free OpenStreetMap tiles + OSRM road routing + ChaloGo live backend sync.
class LiveMapScreen extends StatefulWidget {
  final ApiService api;
  final String? bookingType; // 'ride' | 'parcel' | null (explore map)
  final String? bookingId;
  final String pickupName;
  final LatLng pickup;
  final String dropName;
  final LatLng drop;
  final bool isProvider; // Driver or carrier pushes live vehicle coordinates

  const LiveMapScreen({
    super.key,
    required this.api,
    this.bookingType,
    this.bookingId,
    required this.pickupName,
    required this.pickup,
    required this.dropName,
    required this.drop,
    this.isProvider = false,
  });

  factory LiveMapScreen.explore(ApiService api) {
    final lko = kPilotLocations[0];
    final bbk = kPilotLocations[3];
    return LiveMapScreen(
      api: api,
      pickupName: lko.name,
      pickup: LatLng(lko.lat, lko.lng),
      dropName: bbk.name,
      drop: LatLng(bbk.lat, bbk.lng),
    );
  }

  @override
  State<LiveMapScreen> createState() => _LiveMapScreenState();
}

class _LiveMapScreenState extends State<LiveMapScreen> {
  final MapController _mapCtrl = MapController();
  List<LatLng> _routePoints = [];
  LatLng? _myPos;
  LatLng? _vehiclePos;
  double _vehicleHeading = 0;
  double _remainingKm = 0;
  int _etaMinutes = 0;
  bool _shareGps = false;
  bool _simulating = false;
  bool _gpsReady = false;
  int _simIndex = 0;
  String? _statusMsg;

  StreamSubscription<Position>? _gpsSub;
  Timer? _syncTimer;
  Timer? _simTimer;

  @override
  void initState() {
    super.initState();
    _routePoints = [widget.pickup, widget.drop];
    _vehiclePos = widget.pickup;
    _updateEta(widget.pickup, widget.drop);
    _initMapData();
  }

  @override
  void dispose() {
    _gpsSub?.cancel();
    _syncTimer?.cancel();
    _simTimer?.cancel();
    super.dispose();
  }

  void _updateEta(LatLng from, LatLng to) {
    final km = LocationService.estimateRoadKm(from, to);
    _remainingKm = km;
    _etaMinutes = LocationService.estimateEtaMinutes(km);
  }

  Future<void> _initMapData() async {
    // 1. Fetch real highway/road route via free OSRM
    final pts = await LocationService.fetchRoadRoute(widget.pickup, widget.drop);
    if (mounted) {
      setState(() => _routePoints = pts);
      _fitRoute();
    }

    // 2. Get device's real GPS location
    final pos = await LocationService.getCurrentPosition();
    if (pos != null && mounted) {
      setState(() {
        _myPos = LatLng(pos.latitude, pos.longitude);
        _gpsReady = true;
      });
    }

    // 3. Start polling live backend if attached to a booking
    if (widget.bookingType != null && widget.bookingId != null && !widget.api.demoMode) {
      _syncTimer = Timer.periodic(const Duration(seconds: 4), (_) => _pollLiveLocation());
      _pollLiveLocation();
    }
  }

  void _fitRoute() {
    if (_routePoints.length < 2) return;
    final bounds = LatLngBounds.fromPoints(_routePoints);
    try {
      _mapCtrl.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.fromLTRB(48, 120, 48, 250),
        ),
      );
    } catch (_) {}
  }

  Future<void> _pollLiveLocation() async {
    if (widget.bookingType == null || widget.bookingId == null) return;
    try {
      final data = await widget.api.fetchLiveLocation(
        bookingType: widget.bookingType!,
        bookingId: widget.bookingId!,
      );
      final pLoc = data['providerLocation'] as Map?;
      if (pLoc != null && mounted) {
        final next = LatLng((pLoc['lat'] as num).toDouble(), (pLoc['lng'] as num).toDouble());
        setState(() {
          _vehiclePos = next;
          _vehicleHeading = (pLoc['heading'] as num?)?.toDouble() ?? 0;
          if (data['remainingKm'] != null) {
            _remainingKm = (data['remainingKm'] as num).toDouble();
          }
          if (data['etaMinutes'] != null) {
            _etaMinutes = (data['etaMinutes'] as num).toInt();
          }
        });
      }
    } catch (_) {
      // Backend may not have /api/location deployed yet — keep smooth local map working
    }
  }

  Future<void> _toggleShareGps(bool enabled) async {
    if (!enabled) {
      await _gpsSub?.cancel();
      _gpsSub = null;
      setState(() {
        _shareGps = false;
        _statusMsg = null;
      });
      return;
    }

    final ok = await LocationService.ensurePermission();
    if (!ok) {
      setState(() => _statusMsg = 'GPS अनुमति बंद है। फ़ोन Settings में Location चालू करें।');
      return;
    }

    setState(() {
      _shareGps = true;
      _statusMsg = 'लाइव GPS शेयरिंग चालू (केवल इस सक्रिय यात्रा के दौरान)';
    });

    _gpsSub?.cancel();
    _gpsSub = LocationService.liveStream().listen((pos) {
      final latLng = LatLng(pos.latitude, pos.longitude);
      if (mounted) {
        setState(() {
          _myPos = latLng;
          _gpsReady = true;
          if (widget.isProvider || widget.bookingId == null) {
            _vehiclePos = latLng;
            _vehicleHeading = pos.heading;
            _updateEta(latLng, widget.drop);
          }
        });
      }
      if (widget.bookingType != null && widget.bookingId != null && !widget.api.demoMode) {
        widget.api
            .updateLiveLocation(
              bookingType: widget.bookingType!,
              bookingId: widget.bookingId!,
              lat: pos.latitude,
              lng: pos.longitude,
              heading: pos.heading,
              speedKmh: max(0, pos.speed * 3.6),
            )
            .catchError((_) {});
      }
    });
  }

  void _toggleSimulation() {
    if (_simulating) {
      _simTimer?.cancel();
      setState(() => _simulating = false);
      return;
    }
    if (_routePoints.length < 2) return;
    _simIndex = 0;
    setState(() {
      _simulating = true;
      _vehiclePos = _routePoints.first;
    });

    // Smoothly move vehicle along actual OSRM road route (100% Ola/Uber preview feel!)
    final step = max(1, (_routePoints.length / 80).floor());
    _simTimer = Timer.periodic(const Duration(milliseconds: 220), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      _simIndex += step;
      if (_simIndex >= _routePoints.length) {
        _simIndex = _routePoints.length - 1;
        timer.cancel();
        setState(() {
          _simulating = false;
          _vehiclePos = _routePoints.last;
          _remainingKm = 0;
          _etaMinutes = 0;
        });
        return;
      }
      final prev = _vehiclePos ?? _routePoints.first;
      final next = _routePoints[_simIndex];
      final bearing = atan2(next.longitude - prev.longitude, next.latitude - prev.latitude) * 180 / pi;
      setState(() {
        _vehiclePos = next;
        _vehicleHeading = bearing;
        _updateEta(next, widget.drop);
      });
    });
  }

  Future<void> _recenterOnMe() async {
    if (_myPos == null) {
      final pos = await LocationService.getCurrentPosition();
      if (pos != null && mounted) {
        setState(() {
          _myPos = LatLng(pos.latitude, pos.longitude);
          _gpsReady = true;
        });
      }
    }
    if (_myPos != null) {
      _mapCtrl.move(_myPos!, 15.0);
    } else {
      _fitRoute();
    }
  }

  Future<void> _openInGoogleMaps() async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1'
      '&origin=${widget.pickup.latitude},${widget.pickup.longitude}'
      '&destination=${widget.drop.latitude},${widget.drop.longitude}'
      '&travelmode=driving',
    );
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Google Maps ऐप नहीं खुल सका।')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.api.language);
    final isParcel = widget.bookingType == 'parcel';
    final center = _vehiclePos ?? widget.pickup;

    return Scaffold(
      backgroundColor: AppTheme.surfaceBg,
      body: Stack(
        children: [
          // 1. Real-time Interactive Street Map (OpenStreetMap / Carto Voyager — free, zero key!)
          FlutterMap(
            mapController: _mapCtrl,
            options: MapOptions(
              initialCenter: center,
              initialZoom: 11.5,
              minZoom: 4,
              maxZoom: 19,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
                userAgentPackageName: 'com.chalogo.app',
                fallbackUrl: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                maxNativeZoom: 18,
              ),
              // Route polyline with crisp white halo + ChaloGo dark forest green core
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: _routePoints,
                    color: Colors.white,
                    strokeWidth: 8.5,
                    strokeCap: StrokeCap.round,
                    strokeJoin: StrokeJoin.round,
                  ),
                  Polyline(
                    points: _routePoints,
                    color: AppTheme.primaryGreen,
                    strokeWidth: 5.0,
                    strokeCap: StrokeCap.round,
                    strokeJoin: StrokeJoin.round,
                  ),
                ],
              ),
              MarkerLayer(
                markers: [
                  // Pickup Pin (Lime circle matching Figma hero!)
                  Marker(
                    point: widget.pickup,
                    width: 28,
                    height: 28,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppTheme.lime,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppTheme.primaryGreen, width: 3.5),
                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 6)],
                      ),
                    ),
                  ),
                  // Drop Pin (Dark green pin)
                  Marker(
                    point: widget.drop,
                    width: 34,
                    height: 34,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppTheme.primaryGreen,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white, width: 2.5),
                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 6)],
                      ),
                      child: const Icon(Icons.flag_rounded, color: AppTheme.lime, size: 18),
                    ),
                  ),
                  // User's real GPS blue dot
                  if (_myPos != null)
                    Marker(
                      point: _myPos!,
                      width: 26,
                      height: 26,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF1A73E8).withValues(alpha: 0.22),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Container(
                          width: 13,
                          height: 13,
                          decoration: BoxDecoration(
                            color: const Color(0xFF1A73E8),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.2),
                          ),
                        ),
                      ),
                    ),
                  // Live Moving Vehicle / Carrier Marker
                  if (_vehiclePos != null)
                    Marker(
                      point: _vehiclePos!,
                      width: 48,
                      height: 48,
                      child: Transform.rotate(
                        angle: _vehicleHeading * pi / 180,
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppTheme.primaryGreen,
                            shape: BoxShape.circle,
                            border: Border.all(color: AppTheme.lime, width: 3),
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 10)],
                          ),
                          child: Icon(
                            isParcel ? Icons.local_shipping_rounded : Icons.directions_car_filled_rounded,
                            color: AppTheme.lime,
                            size: 23,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),

          // 2. Top Floating Header (Back + Live Badge)
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Row(
                children: [
                  Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(13),
                    elevation: 3,
                    child: InkWell(
                      onTap: () => Navigator.pop(context),
                      borderRadius: BorderRadius.circular(13),
                      child: const SizedBox(
                        width: 42,
                        height: 42,
                        child: Icon(Icons.arrow_back_rounded, color: AppTheme.textDark),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryGreen,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 8)],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: (_shareGps || _simulating || _gpsReady) ? AppTheme.lime : Colors.amber,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          _simulating
                              ? 'LIVE PREVIEW'
                              : (_shareGps ? 'LIVE GPS ON' : (s.isHi ? 'लाइव मैप' : 'LIVE MAP')),
                          style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(13),
                    elevation: 3,
                    child: InkWell(
                      onTap: _fitRoute,
                      borderRadius: BorderRadius.circular(13),
                      child: const SizedBox(
                        width: 42,
                        height: 42,
                        child: Icon(Icons.zoom_out_map_rounded, color: AppTheme.textDark, size: 20),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(13),
                    elevation: 3,
                    child: InkWell(
                      onTap: _recenterOnMe,
                      borderRadius: BorderRadius.circular(13),
                      child: const SizedBox(
                        width: 42,
                        height: 42,
                        child: Icon(Icons.my_location_rounded, color: AppTheme.primaryGreen, size: 20),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 3. Bottom Ola/Uber-style Floating ETA & Tracking Card
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              margin: const EdgeInsets.all(14),
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppTheme.cardBorder),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.14), blurRadius: 18, offset: const Offset(0, 6))],
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        FigmaPill(
                          label: _etaMinutes == 0
                              ? (s.isHi ? 'पहुँच गए!' : 'Arrived!')
                              : (s.isHi ? 'ETA · $_etaMinutes मिनट' : 'ETA · $_etaMinutes min'),
                          background: AppTheme.lime,
                          foreground: AppTheme.textDark,
                        ),
                        Text(
                          '${_remainingKm.toStringAsFixed(1)} km ${s.isHi ? "बाकी" : "left"}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${widget.pickupName} → ${widget.dropName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                    ),
                    if (_statusMsg != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(_statusMsg!, style: const TextStyle(fontSize: 11.5, color: AppTheme.emerald, fontWeight: FontWeight.w600)),
                      ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      activeThumbColor: AppTheme.primaryGreen,
                      value: _shareGps,
                      onChanged: _toggleShareGps,
                      title: Text(
                        s.isHi ? 'मेरी लाइव GPS लोकेशन साझा करें' : 'Share my live GPS location',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.textDark),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: FigmaPrimaryButton(
                            label: _simulating
                                ? (s.isHi ? 'प्रीव्यू रोकें' : 'Stop Preview')
                                : (s.isHi ? 'गाड़ी चलाकर देखें' : 'Preview Ride'),
                            backgroundColor: _simulating ? AppTheme.primaryGreen : AppTheme.lime,
                            foregroundColor: _simulating ? Colors.white : AppTheme.textDark,
                            onPressed: _toggleSimulation,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Material(
                          color: const Color(0xFFFEE4E2),
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('आपात सहायता: कृपया 112 पर कॉल करें।')),
                              );
                            },
                            child: const SizedBox(
                              width: 52,
                              height: 52,
                              child: Icon(Icons.sos_rounded, color: AppTheme.danger),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton.icon(
                        onPressed: _openInGoogleMaps,
                        icon: const Icon(Icons.directions_rounded, size: 17, color: AppTheme.primaryGreen),
                        label: Text(
                          s.isHi ? 'असली Google Maps में नेविगेट करें' : 'Navigate in Google Maps',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.primaryGreen),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
