import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'api_service.dart';
import 'location_service.dart';

class SelectedPlace {
  final String name;
  final String address;
  final double lat;
  final double lng;

  const SelectedPlace({
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
  });

  LatLng get latLng => LatLng(lat, lng);
}

class PlaceSuggestion {
  final String placeId;
  final String name;
  final String address;
  final double? lat;
  final double? lng;
  final String provider; // google | osm

  const PlaceSuggestion({
    required this.placeId,
    required this.name,
    required this.address,
    this.lat,
    this.lng,
    this.provider = 'osm',
  });
}

class RoadDistanceResult {
  final double distanceKm;
  final int durationMin;
  final String provider; // google | osrm | estimate
  final List<LatLng> polyline;

  const RoadDistanceResult({
    required this.distanceKm,
    required this.durationMin,
    required this.provider,
    this.polyline = const [],
  });
}

/// Unified Google Maps Places / Geocoding / Distance client.
/// - Calls our secure Render server proxy (`/api/maps/*`) so GOOGLE_MAPS_API_KEY
///   stays strictly on the server (never inside the APK!).
/// - Falls back directly to free OpenStreetMap Nominatim + OSRM so live search,
///   GPS auto-detect, and real road distance work immediately even before billing.
class PlacesService {
  /// Autocomplete search for any city, village, street, station or landmark in India.
  static Future<List<PlaceSuggestion>> searchPlaces(
    ApiService api,
    String query, {
    double? biasLat,
    double? biasLng,
  }) async {
    final q = query.trim();
    if (q.length < 2) return [];

    // 1. Try secure backend proxy (uses Google Places API when GOOGLE_MAPS_API_KEY is set on Render)
    if (!api.demoMode) {
      try {
        final params = <String, String>{
          'q': q,
          if (biasLat != null && biasLng != null) 'lat': biasLat.toString(),
          if (biasLat != null && biasLng != null) 'lng': biasLng.toString(),
        };
        final uri = Uri.parse('${api.baseUrl}/api/maps/autocomplete').replace(queryParameters: params);
        final res = await http.get(uri).timeout(const Duration(seconds: 6));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body) as Map<String, dynamic>;
          final list = (data['predictions'] as List?) ?? [];
          return list.map((item) {
            final m = (item as Map).cast<String, dynamic>();
            return PlaceSuggestion(
              placeId: m['placeId']?.toString() ?? '',
              name: m['name']?.toString() ?? q,
              address: m['address']?.toString() ?? m['name']?.toString() ?? q,
              lat: (m['lat'] as num?)?.toDouble(),
              lng: (m['lng'] as num?)?.toDouble(),
              provider: m['provider']?.toString() ?? 'google',
            );
          }).toList();
        }
      } catch (_) {}
    }

    // 2. Direct OpenStreetMap Nominatim fallback (India scoped)
    try {
      final uri = Uri.parse('https://nominatim.openstreetmap.org/search').replace(
        queryParameters: {
          'q': q,
          'format': 'jsonv2',
          'countrycodes': 'in',
          'limit': '8',
          'addressdetails': '1',
        },
      );
      final res = await http
          .get(uri, headers: {'User-Agent': 'ChaloGoApp/1.0 (https://chalo-go-api.onrender.com)'})
          .timeout(const Duration(seconds: 7));
      if (res.statusCode == 200) {
        final list = (jsonDecode(res.body) as List?) ?? [];
        return list.map((item) {
          final m = (item as Map).cast<String, dynamic>();
          final display = m['display_name']?.toString() ?? q;
          return PlaceSuggestion(
            placeId: 'osm:${m['place_id']}',
            name: (m['name']?.toString().isNotEmpty == true)
                ? m['name'].toString()
                : display.split(',').first.trim(),
            address: display,
            lat: double.tryParse(m['lat']?.toString() ?? ''),
            lng: double.tryParse(m['lon']?.toString() ?? ''),
            provider: 'osm',
          );
        }).toList();
      }
    } catch (_) {}
    return [];
  }

  /// Resolves a suggestion into exact coordinates (`lat`, `lng`).
  static Future<SelectedPlace?> resolveSuggestion(ApiService api, PlaceSuggestion s) async {
    if (s.lat != null && s.lng != null) {
      return SelectedPlace(name: s.name, address: s.address, lat: s.lat!, lng: s.lng!);
    }
    try {
      final uri = Uri.parse('${api.baseUrl}/api/maps/place')
          .replace(queryParameters: {'placeId': s.placeId});
      final res = await http.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final p = (data['place'] as Map).cast<String, dynamic>();
        return SelectedPlace(
          name: p['name']?.toString() ?? s.name,
          address: p['address']?.toString() ?? s.address,
          lat: (p['lat'] as num).toDouble(),
          lng: (p['lng'] as num).toDouble(),
        );
      }
    } catch (_) {}
    return null;
  }

  /// Converts phone GPS coordinates into a real readable place name & address.
  static Future<SelectedPlace> reverseGeocode(ApiService api, double lat, double lng) async {
    if (!api.demoMode) {
      try {
        final uri = Uri.parse('${api.baseUrl}/api/maps/reverse')
            .replace(queryParameters: {'lat': lat.toString(), 'lng': lng.toString()});
        final res = await http.get(uri).timeout(const Duration(seconds: 6));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body) as Map<String, dynamic>;
          final p = (data['place'] as Map).cast<String, dynamic>();
          return SelectedPlace(
            name: p['name']?.toString() ?? 'वर्तमान लोकेशन',
            address: p['address']?.toString() ?? 'वर्तमान लोकेशन',
            lat: lat,
            lng: lng,
          );
        }
      } catch (_) {}
    }

    try {
      final uri = Uri.parse('https://nominatim.openstreetmap.org/reverse').replace(
        queryParameters: {'lat': lat.toString(), 'lon': lng.toString(), 'format': 'jsonv2'},
      );
      final res = await http
          .get(uri, headers: {'User-Agent': 'ChaloGoApp/1.0 (https://chalo-go-api.onrender.com)'})
          .timeout(const Duration(seconds: 7));
      if (res.statusCode == 200) {
        final item = jsonDecode(res.body) as Map<String, dynamic>;
        final addr = (item['address'] as Map?)?.cast<String, dynamic>() ?? {};
        final name = addr['suburb'] ??
            addr['village'] ??
            addr['town'] ??
            addr['city_district'] ??
            addr['city'] ??
            addr['county'] ??
            'वर्तमान लोकेशन';
        return SelectedPlace(
          name: name.toString(),
          address: item['display_name']?.toString() ?? name.toString(),
          lat: lat,
          lng: lng,
        );
      }
    } catch (_) {}

    return SelectedPlace(
      name: 'वर्तमान लोकेशन',
      address: '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
      lat: lat,
      lng: lng,
    );
  }

  /// Auto-detects the user's current live GPS position and resolves its address.
  static Future<SelectedPlace?> detectCurrentPlace(ApiService api) async {
    final pos = await LocationService.getCurrentPosition();
    if (pos == null) return null;
    return reverseGeocode(api, pos.latitude, pos.longitude);
  }

  /// Fetches real driving distance (km), duration (min), and polyline between two places.
  static Future<RoadDistanceResult> fetchRoadDistance(
    ApiService api,
    SelectedPlace from,
    SelectedPlace to,
  ) async {
    if (!api.demoMode) {
      try {
        final uri = Uri.parse('${api.baseUrl}/api/maps/distance').replace(
          queryParameters: {
            'fromLat': from.lat.toString(),
            'fromLng': from.lng.toString(),
            'toLat': to.lat.toString(),
            'toLng': to.lng.toString(),
          },
        );
        final res = await http.get(uri).timeout(const Duration(seconds: 7));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body) as Map<String, dynamic>;
          final pts = ((data['polyline'] as List?) ?? [])
              .map((p) => LatLng((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble()))
              .toList();
          return RoadDistanceResult(
            distanceKm: (data['distanceKm'] as num).toDouble(),
            durationMin: (data['durationMin'] as num).toInt(),
            provider: data['provider']?.toString() ?? 'google',
            polyline: pts,
          );
        }
      } catch (_) {}
    }

    // Direct OSRM real highway distance fallback
    try {
      final uri = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/'
        '${from.lng},${from.lat};${to.lng},${to.lat}?overview=full&geometries=geojson',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 7));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final routes = (data['routes'] as List?) ?? [];
        if (routes.isNotEmpty) {
          final r = routes.first as Map;
          final km = (r['distance'] as num).toDouble() / 1000.0;
          final mins = max(1, ((r['duration'] as num).toDouble() / 60.0).round());
          return RoadDistanceResult(
            distanceKm: double.parse(km.toStringAsFixed(2)),
            durationMin: mins,
            provider: 'osrm',
          );
        }
      }
    } catch (_) {}

    final est = LocationService.estimateRoadKm(from.latLng, to.latLng);
    return RoadDistanceResult(
      distanceKm: double.parse(est.toStringAsFixed(2)),
      durationMin: LocationService.estimateEtaMinutes(est),
      provider: 'estimate',
    );
  }
}
