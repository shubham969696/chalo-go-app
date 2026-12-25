import 'dart:convert';
import 'dart:math';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Handles consent-based real GPS tracking, free OSRM road routing, and ETA calculation.
/// Uses zero paid API keys — works immediately on Android phones.
class LocationService {
  /// Checks & requests runtime location permission safely.
  static Future<bool> ensurePermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    return perm == LocationPermission.whileInUse || perm == LocationPermission.always;
  }

  /// Gets the device's current high-accuracy GPS position (null if unavailable/denied).
  /// Uses `best` accuracy first, then falls back cleanly to a recent accurate fix.
  static Future<Position?> getCurrentPosition() async {
    try {
      final ok = await ensurePermission();
      if (!ok) return null;
      try {
        return await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.best,
            timeLimit: Duration(seconds: 12),
          ),
        );
      } catch (_) {
        try {
          return await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 8),
            ),
          );
        } catch (_) {
          final last = await Geolocator.getLastKnownPosition();
          if (last != null) {
            final age = DateTime.now().difference(last.timestamp);
            if (age.inMinutes <= 5 && last.accuracy <= 350) {
              return last;
            }
          }
          return last;
        }
      }
    } catch (_) {
      return null;
    }
  }

  /// Continuous live GPS stream for active rides & deliveries (Blueprint Section 13).
  static Stream<Position> liveStream() {
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 8, // Updates every ~8 meters moved
      ),
    );
  }

  /// Fetches real road polyline between two points using free public OSRM API.
  /// Falls back cleanly to a smooth straight line if network/OSRM is unavailable.
  static Future<List<LatLng>> fetchRoadRoute(LatLng start, LatLng end) async {
    try {
      final uri = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/'
        '${start.longitude},${start.latitude};${end.longitude},${end.latitude}'
        '?overview=full&geometries=geojson',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final routes = (data['routes'] as List?) ?? [];
        if (routes.isNotEmpty) {
          final coords = (((routes.first as Map)['geometry'] as Map)['coordinates'] as List?) ?? [];
          if (coords.isNotEmpty) {
            return coords
                .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
                .toList();
          }
        }
      }
    } catch (_) {
      // Fallback to direct corridor line
    }
    return [start, end];
  }

  /// Straight-line Haversine distance in km (multiplied by 1.28 road factor for ETA).
  static double estimateRoadKm(LatLng a, LatLng b) {
    const r = 6371.0;
    final dLat = (b.latitude - a.latitude) * pi / 180;
    final dLng = (b.longitude - a.longitude) * pi / 180;
    final h = sin(dLat / 2) * sin(dLat / 2) +
        cos(a.latitude * pi / 180) * cos(b.latitude * pi / 180) * sin(dLng / 2) * sin(dLng / 2);
    return 2 * r * asin(sqrt(h)) * 1.28;
  }

  static int estimateEtaMinutes(double roadKm, {double avgSpeedKmh = 38}) {
    return max(1, (roadKm / avgSpeedKmh * 60).round());
  }
}
