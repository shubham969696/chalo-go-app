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
  final double? distanceKm;
  final String provider; // google | osm

  const PlaceSuggestion({
    required this.placeId,
    required this.name,
    required this.address,
    this.lat,
    this.lng,
    this.distanceKm,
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
        final res = await http.get(uri).timeout(const Duration(seconds: 4));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body) as Map<String, dynamic>;
          final list = (data['predictions'] as List?) ?? [];
          // IMPORTANT: Only return if non-empty; if cloud IP got rate-limited/empty,
          // fall through to direct Photon/Nominatim from the user's own phone IP!
          if (list.isNotEmpty) {
            return list.map((item) {
              final m = (item as Map).cast<String, dynamic>();
              return PlaceSuggestion(
                placeId: m['placeId']?.toString() ?? '',
                name: m['name']?.toString() ?? q,
                address: m['address']?.toString() ?? m['name']?.toString() ?? q,
                lat: (m['lat'] as num?)?.toDouble(),
                lng: (m['lng'] as num?)?.toDouble(),
                distanceKm: (m['distanceKm'] as num?)?.toDouble(),
                provider: m['provider']?.toString() ?? 'google',
              );
            }).toList();
          }
        }
      } catch (_) {}
    }

    // 2. Direct free Photon (Komoot) prefix-autocomplete fallback — works on partial names & Hindi!
    final hasBias = biasLat != null && biasLng != null;
    try {
      final pUri = Uri.parse('https://photon.komoot.io/api/').replace(
        queryParameters: {
          'q': q,
          'limit': '18',
          'lang': 'en',
          'lat': (hasBias ? biasLat : 26.8467).toString(),
          'lon': (hasBias ? biasLng : 80.9462).toString(),
        },
      );
      final pRes = await http
          .get(pUri, headers: {'User-Agent': 'ChaloGoApp/1.0 (https://chalo-go-api.onrender.com)'})
          .timeout(const Duration(seconds: 7));
      if (pRes.statusCode == 200) {
        final data = jsonDecode(pRes.body) as Map<String, dynamic>;
        final features = (data['features'] as List?) ?? [];
        final seen = <String>{};
        final items = <PlaceSuggestion>[];
        for (final f in features) {
          final fm = (f as Map).cast<String, dynamic>();
          final props = (fm['properties'] as Map?)?.cast<String, dynamic>() ?? {};
          final cc = props['countrycode']?.toString().toUpperCase();
          if (cc != null && cc.isNotEmpty && cc != 'IN') continue;
          final coords = (fm['geometry'] as Map?)?['coordinates'] as List?;
          if (coords == null || coords.length < 2) continue;
          final lng = (coords[0] as num).toDouble();
          final lat = (coords[1] as num).toDouble();
          final name = (props['name'] ?? props['street'] ?? props['city'] ?? props['county'] ?? q).toString().trim();
          final rawParts = [
            props['name'],
            props['street'],
            props['district'],
            props['city'],
            props['county'] != props['city'] ? props['county'] : null,
            props['state'],
            props['postcode'],
          ];
          final addrParts = <String>[];
          for (final rp in rawParts) {
            final s = rp?.toString().trim() ?? '';
            if (s.isNotEmpty && !addrParts.any((u) => u.toLowerCase() == s.toLowerCase())) {
              addrParts.add(s);
            }
          }
          final key = '${name.toLowerCase()}|${lat.toStringAsFixed(2)}|${lng.toStringAsFixed(2)}';
          if (!seen.add(key)) continue;
          items.add(PlaceSuggestion(
            placeId: 'photon:${props['osm_type'] ?? 'N'}${props['osm_id'] ?? '$lat,$lng'}',
            name: name,
            address: addrParts.isNotEmpty ? addrParts.join(', ') : name,
            lat: lat,
            lng: lng,
            distanceKm: hasBias
                ? double.parse(LocationService.estimateRoadKm(LatLng(biasLat, biasLng), LatLng(lat, lng)).toStringAsFixed(1))
                : null,
            provider: 'photon',
          ));
          if (items.length >= 10) break;
        }
        if (items.isNotEmpty) return items;
      }
    } catch (_) {}

    // 3. Direct OpenStreetMap Nominatim fallback (India scoped, GPS-biased & deduplicated)
    try {
      final qp = <String, String>{
        'q': q,
        'format': 'jsonv2',
        'countrycodes': 'in',
        'limit': '15',
        'addressdetails': '1',
        'accept-language': 'en',
        if (hasBias) 'viewbox': '${biasLng - 1.0},${biasLat + 1.0},${biasLng + 1.0},${biasLat - 1.0}',
        if (hasBias) 'bounded': '0',
      };
      final uri = Uri.parse('https://nominatim.openstreetmap.org/search').replace(queryParameters: qp);
      final res = await http
          .get(uri, headers: {'User-Agent': 'ChaloGoApp/1.0 (https://chalo-go-api.onrender.com)'})
          .timeout(const Duration(seconds: 7));
      if (res.statusCode == 200) {
        final list = (jsonDecode(res.body) as List?) ?? [];
        final seen = <String>{};
        final items = <PlaceSuggestion>[];
        for (final item in list) {
          final m = (item as Map).cast<String, dynamic>();
          final lat = double.tryParse(m['lat']?.toString() ?? '');
          final lng = double.tryParse(m['lon']?.toString() ?? '');
          if (lat == null || lng == null) continue;
          final display = m['display_name']?.toString() ?? q;
          final name = (m['name']?.toString().isNotEmpty == true)
              ? m['name'].toString().trim()
              : display.split(',').first.trim();
          final key = '${name.toLowerCase()}|${lat.toStringAsFixed(2)}|${lng.toStringAsFixed(2)}';
          if (!seen.add(key)) continue;
          items.add(PlaceSuggestion(
            placeId: 'osm:${m['place_id']}',
            name: name,
            address: display,
            lat: lat,
            lng: lng,
            distanceKm: hasBias
                ? double.parse(LocationService.estimateRoadKm(LatLng(biasLat, biasLng), LatLng(lat, lng)).toStringAsFixed(1))
                : null,
            provider: 'osm',
          ));
        }
        if (hasBias) {
          final origin = LatLng(biasLat, biasLng);
          items.sort((a, b) => LocationService.estimateRoadKm(origin, LatLng(a.lat!, a.lng!))
              .compareTo(LocationService.estimateRoadKm(origin, LatLng(b.lat!, b.lng!))));
        }
        return items.take(8).toList();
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
