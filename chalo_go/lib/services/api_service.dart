import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import 'places_service.dart';

/// Unified Chalo Go API client + offline demo prototype fallback.
/// - Connects to real Node.js + SQLite backend at `baseUrl` (default: live Render server https://chalo-go-api.onrender.com).
/// - If backend is unreachable or user enables Demo Mode, seamlessly executes in-memory mock workflow
///   (matching blueprint Section 14 & 16 clickable prototype recommendation).
class ApiService extends ChangeNotifier {
  static const String _tokenKey = 'cg_auth_token';
  static const String _langKey = 'cg_lang';
  static const String _urlKey = 'cg_base_url';

  static const String _envBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://chalo-go-api.onrender.com',
  );

  String baseUrl = _envBaseUrl;
  String? token;
  String language = 'hi';
  bool demoMode = false;
  bool firebaseReady = false;
  UserProfile? user;

  // In-memory demo store for instant clickable prototype offline
  final List<RideModel> _demoRides = [
    const RideModel(
      id: 'demo-ride-1',
      driverName: 'राजेश वर्मा',
      driverRating: 4.9,
      driverVerified: true,
      vehicleType: 'car',
      vehicleModel: 'Maruti Swift Dzire',
      originName: 'लखनऊ (चारबाग)',
      destName: 'बाराबंकी (स्टेशन रोड)',
      departureTime: 'आज, शाम 4:30 बजे',
      availableSeats: 3,
      totalSeats: 3,
      distanceKm: 34.2,
      suggestedFare: 200,
      stops: ['चिनहट तिराहा', 'सफेदाबाद'],
    ),
    const RideModel(
      id: 'demo-ride-2',
      driverName: 'अमित मिश्रा',
      driverRating: 4.7,
      driverVerified: true,
      vehicleType: 'suv',
      vehicleModel: 'Hyundai Creta',
      originName: 'लखनऊ (आलमबाग)',
      destName: 'कानपुर (सेंट्रल)',
      departureTime: 'आज, शाम 6:00 बजे',
      availableSeats: 4,
      totalSeats: 4,
      distanceKm: 82.0,
      suggestedFare: 520,
      stops: ['बंथरा', 'उन्नाव बाईपास'],
    ),
  ];

  final List<RideBookingModel> _demoRideBookings = [];
  final List<ParcelModel> _demoParcels = [
    const ParcelModel(
      id: 'demo-pcl-1',
      pickupName: 'चिनहट तिराहा',
      dropName: 'बाराबंकी (स्टेशन रोड)',
      parcelType: 'document',
      size: 'small',
      weightKg: 1.5,
      isFragile: false,
      description: 'जरूरी ऑफिस दस्तावेज़ (सील लिफ़ाफ़ा)',
      totalAmount: 140,
      commissionAmount: 14,
      providerEarning: 126,
      status: 'open',
      paymentStatus: 'paid',
      senderId: 'other-user',
    ),
  ];
  final List<LedgerEntry> _demoLedger = [
    const LedgerEntry(
      id: 'led-1',
      entryType: 'credit',
      category: 'ride_earning',
      amount: 180,
      balanceAfter: 180,
      description: 'राइड कमाई (लखनऊ → बाराबंकी)',
      createdAt: '2026-12-22',
    ),
  ];
  double _demoWallet = 180;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    token = prefs.getString(_tokenKey);
    language = prefs.getString(_langKey) ?? 'hi';
    baseUrl = prefs.getString(_urlKey) ?? baseUrl;
    if (token != null && !demoMode) {
      try {
        await fetchMe();
      } catch (_) {
        // Keep user logged out cleanly if unreachable/expired
      }
    }
    fetchLiveFareConfig();
    notifyListeners();
  }

  Future<void> setLanguage(String lang) async {
    language = lang;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_langKey, lang);
    notifyListeners();
  }

  Future<void> setServerUrl(String url) async {
    baseUrl = url.trim().replaceAll(RegExp(r'/$'), '');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_urlKey, baseUrl);
    notifyListeners();
  }

  void setDemoMode(bool value) {
    demoMode = value;
    notifyListeners();
  }

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  /// Clears a dead session token (e.g. after server restart or admin block)
  /// so users cleanly log back in instead of failing silently on 401.
  Future<void> handleSessionExpired() async {
    if (token == null && user == null) return;
    token = null;
    user = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    notifyListeners();
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    final res = await http
        .post(Uri.parse('$baseUrl$path'), headers: _headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 60));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode == 401 && token != null && !path.startsWith('/api/auth/')) {
      await handleSessionExpired();
    }
    if (res.statusCode >= 400 || data['ok'] == false) {
      throw Exception((data['error'] as Map?)?['message'] ?? 'Request failed');
    }
    return data;
  }

  Future<Map<String, dynamic>> _put(String path, Map<String, dynamic> body) async {
    final res = await http
        .put(Uri.parse('$baseUrl$path'), headers: _headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 60));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode == 401 && token != null) {
      await handleSessionExpired();
    }
    if (res.statusCode >= 400 || data['ok'] == false) {
      throw Exception((data['error'] as Map?)?['message'] ?? 'Request failed');
    }
    return data;
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final res = await http
        .get(Uri.parse('$baseUrl$path'), headers: _headers)
        .timeout(const Duration(seconds: 60));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode == 401 && token != null) {
      await handleSessionExpired();
    }
    if (res.statusCode >= 400 || data['ok'] == false) {
      throw Exception((data['error'] as Map?)?['message'] ?? 'Request failed');
    }
    return data;
  }

  Future<Map<String, dynamic>> checkServerHealth() async {
    final uri = Uri.parse('$baseUrl/api/health');
    final res = await http.get(uri).timeout(const Duration(seconds: 60));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode < 200 || res.statusCode >= 300 || data['ok'] != true) {
      throw Exception('Health check failed');
    }
    return data;
  }

  // ---------- AUTH ----------
  Future<bool> firebaseLogin({required String idToken, String? name}) async {
    final data = await _post('/api/auth/firebase-login', {
      'idToken': idToken,
      'name': name,
      'language': language,
    });
    token = data['token']?.toString();
    user = UserProfile.fromJson((data['user'] as Map).cast<String, dynamic>());
    final prefs = await SharedPreferences.getInstance();
    if (token != null) await prefs.setString(_tokenKey, token!);
    demoMode = false;
    notifyListeners();
    return data['isNewUser'] == true;
  }

  Future<String?> requestOtp(String phone) async {
    final data = await _post('/api/auth/request-otp', {'phone': phone});
    return data['devOtp']?.toString();
  }

  Future<bool> verifyOtp(String phone, String otp) async {
    if (demoMode) {
      token = 'demo-token';
      user = UserProfile(
        id: 'demo-me',
        phone: '+91$phone',
        name: null,
        language: language,
        termsAccepted: false,
        walletBalance: _demoWallet,
      );
      notifyListeners();
      return true; // isNewUser
    }
    final data = await _post('/api/auth/verify-otp', {'phone': phone, 'otp': otp});
    token = data['token']?.toString();
    user = UserProfile.fromJson((data['user'] as Map).cast<String, dynamic>());
    final prefs = await SharedPreferences.getInstance();
    if (token != null) await prefs.setString(_tokenKey, token!);
    notifyListeners();
    return data['isNewUser'] == true;
  }

  Future<bool> googleLogin({
    required String idToken,
    String? name,
    String? email,
    String? photoUrl,
  }) async {
    final data = await _post('/api/auth/google-login', {
      'idToken': idToken,
      'name': name,
      'email': email,
      'photoUrl': photoUrl,
      'language': language,
    });
    token = data['token']?.toString();
    user = UserProfile.fromJson((data['user'] as Map).cast<String, dynamic>());
    final prefs = await SharedPreferences.getInstance();
    if (token != null) await prefs.setString(_tokenKey, token!);
    demoMode = false;
    notifyListeners();
    return data['needsProfile'] == true || data['isNewUser'] == true;
  }

  Future<Map<String, dynamic>> forgotPasswordStart({required String identifier}) async {
    return _post('/api/auth/forgot-password/start', {'identifier': identifier});
  }

  Future<void> forgotPasswordReset({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    final data = await _post('/api/auth/forgot-password/reset', {
      'email': email,
      'otp': otp,
      'newPassword': newPassword,
    });
    token = data['token']?.toString();
    user = UserProfile.fromJson((data['user'] as Map).cast<String, dynamic>());
    final prefs = await SharedPreferences.getInstance();
    if (token != null) await prefs.setString(_tokenKey, token!);
    demoMode = false;
    notifyListeners();
  }

  // ---------- SEPARATE SIGN UP & 2-STEP LOGIN (Email/Phone + Password -> Mandatory Gmail OTP) ----------
  Future<Map<String, dynamic>> signupStart({
    required String name,
    required String email,
    required String phone,
    required String gender,
    required String password,
  }) async {
    if (demoMode) {
      return {
        'ok': true,
        'email': email,
        'maskedEmail': email,
        'emailSent': false,
        'devOtp': '123456',
        'message': 'डेमो साइनअप OTP: 123456',
      };
    }
    return _post('/api/auth/signup/start', {
      'name': name,
      'email': email,
      'phone': phone,
      'gender': gender,
      'password': password,
      'language': language,
    });
  }

  Future<void> signupVerify({
    required String name,
    required String email,
    required String phone,
    required String gender,
    required String password,
    required String otp,
  }) async {
    if (demoMode) {
      token = 'demo-token';
      user = UserProfile(
        id: 'demo-me',
        phone: '+91$phone',
        name: name,
        email: email,
        gender: gender,
        authProvider: 'email_password',
        language: language,
        termsAccepted: true,
        walletBalance: _demoWallet,
      );
      notifyListeners();
      return;
    }
    final data = await _post('/api/auth/signup/verify', {
      'name': name,
      'email': email,
      'phone': phone,
      'gender': gender,
      'password': password,
      'otp': otp,
      'language': language,
    });
    token = data['token']?.toString();
    user = UserProfile.fromJson((data['user'] as Map).cast<String, dynamic>());
    final prefs = await SharedPreferences.getInstance();
    if (token != null) await prefs.setString(_tokenKey, token!);
    demoMode = false;
    notifyListeners();
  }

  Future<Map<String, dynamic>> loginStart({
    required String identifier,
    required String password,
  }) async {
    if (demoMode) {
      return {
        'ok': true,
        'email': identifier.contains('@') ? identifier : 'demo@gmail.com',
        'maskedEmail': identifier.contains('@') ? identifier : 'de***@gmail.com',
        'emailSent': false,
        'devOtp': '123456',
        'message': 'डेमो लॉगिन OTP: 123456',
      };
    }
    return _post('/api/auth/login/start', {
      'identifier': identifier,
      'password': password,
    });
  }

  Future<void> loginVerify({
    required String email,
    required String otp,
  }) async {
    if (demoMode) {
      token = 'demo-token';
      user = UserProfile(
        id: 'demo-me',
        phone: '+919876543210',
        name: 'डेमो यूज़र',
        email: email,
        gender: 'male',
        authProvider: 'email_password',
        language: language,
        termsAccepted: true,
        walletBalance: _demoWallet,
      );
      notifyListeners();
      return;
    }
    final data = await _post('/api/auth/login/verify', {
      'email': email,
      'otp': otp,
    });
    token = data['token']?.toString();
    user = UserProfile.fromJson((data['user'] as Map).cast<String, dynamic>());
    final prefs = await SharedPreferences.getInstance();
    if (token != null) await prefs.setString(_tokenKey, token!);
    demoMode = false;
    notifyListeners();
  }

  Future<Map<String, dynamic>> sendEmailOtp(String email) async {
    if (demoMode) {
      return {'ok': true, 'emailSent': false, 'devOtp': '123456', 'message': 'डेमो OTP: 123456'};
    }
    return _post('/api/auth/email-otp/send', {'email': email});
  }

  Future<bool> verifyEmailOtp({
    required String email,
    required String otp,
    required String phone,
    required String name,
    required String gender,
  }) async {
    if (demoMode) {
      token = 'demo-token';
      user = UserProfile(
        id: 'demo-me',
        phone: '+91$phone',
        name: name,
        email: email,
        gender: gender,
        authProvider: 'email',
        language: language,
        termsAccepted: true,
        walletBalance: _demoWallet,
      );
      notifyListeners();
      return false;
    }
    final data = await _post('/api/auth/email-otp/verify', {
      'email': email,
      'otp': otp,
      'phone': phone,
      'name': name,
      'gender': gender,
      'language': language,
    });
    token = data['token']?.toString();
    user = UserProfile.fromJson((data['user'] as Map).cast<String, dynamic>());
    final prefs = await SharedPreferences.getInstance();
    if (token != null) await prefs.setString(_tokenKey, token!);
    demoMode = false;
    notifyListeners();
    return data['needsProfile'] == true;
  }

  Future<void> updateProfile({
    required String name,
    String? email,
    String? phone,
    String? gender,
    String? photoUrl,
    required bool acceptTerms,
  }) async {
    final data = await _put('/api/users/me', {
      'name': name,
      'email': email,
      if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
      if (gender != null) 'gender': gender,
      if (photoUrl != null) 'photoUrl': photoUrl,
      'language': language,
      'acceptTerms': acceptTerms,
    });
    user = UserProfile.fromJson((data['user'] as Map).cast<String, dynamic>());
    notifyListeners();
  }

  Future<void> fetchMe() async {
    if (demoMode) return;
    final data = await _get('/api/users/me');
    user = UserProfile.fromJson((data['user'] as Map).cast<String, dynamic>());
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      if (!demoMode && token != null) await _post('/api/auth/logout', {});
    } catch (_) {}
    token = null;
    user = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    notifyListeners();
  }

  // ---------- LIVE ADMIN FARE CONFIG ----------
  static double liveCommissionRate = 0.10;
  static double liveRideBaseFare = 20.0;
  static double liveRideMinFare = 30.0;
  static Map<String, double> liveRidePerKm = {
    'bike': 3.5,
    'bike_plus': 4.5,
    'auto': 5.5,
    'mini': 6.5,
    'car': 6.5,
    'sedan': 7.5,
    'suv': 7.5,
    'xl': 9.5,
    'van': 8.0,
    'premium': 12.5,
  };
  static double liveParcelBaseFare = 30.0;
  static double liveParcelPerKm = 4.0;
  static double liveParcelFragileAddon = 20.0;
  static Map<String, double> liveParcelSizeAddon = {
    'small': 0.0,
    'medium': 25.0,
    'large': 60.0,
    'extra_large': 100.0,
  };

  /// Syncs live Admin Panel fare rates into the app so every screen matches Admin immediately.
  Future<void> fetchLiveFareConfig() async {
    if (demoMode) return;
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/api/fares/config'))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final fare = (data['fare'] as Map?)?.cast<String, dynamic>();
        if (fare == null) return;
        if (fare['commissionRate'] is num) {
          liveCommissionRate = (fare['commissionRate'] as num).toDouble();
        }
        final ride = (fare['ride'] as Map?)?.cast<String, dynamic>();
        if (ride != null) {
          if (ride['baseFare'] is num) liveRideBaseFare = (ride['baseFare'] as num).toDouble();
          if (ride['minFare'] is num) liveRideMinFare = (ride['minFare'] as num).toDouble();
          final pk = (ride['perKmByVehicle'] as Map?)?.cast<String, dynamic>();
          if (pk != null) {
            final updated = <String, double>{...liveRidePerKm};
            for (final entry in pk.entries) {
              if (entry.value is num) updated[entry.key] = (entry.value as num).toDouble();
            }
            liveRidePerKm = updated;
          }
        }
        final parcel = (fare['parcel'] as Map?)?.cast<String, dynamic>();
        if (parcel != null) {
          if (parcel['baseFare'] is num) liveParcelBaseFare = (parcel['baseFare'] as num).toDouble();
          if (parcel['perKm'] is num) liveParcelPerKm = (parcel['perKm'] as num).toDouble();
          if (parcel['fragileAddon'] is num) liveParcelFragileAddon = (parcel['fragileAddon'] as num).toDouble();
          final sa = (parcel['sizeAddon'] as Map?)?.cast<String, dynamic>();
          if (sa != null) {
            final updated = <String, double>{...liveParcelSizeAddon};
            for (final entry in sa.entries) {
              if (entry.value is num) updated[entry.key] = (entry.value as num).toDouble();
            }
            liveParcelSizeAddon = updated;
          }
        }
        notifyListeners();
      }
    } catch (_) {}
  }

  // ---------- FARE CALCULATOR ----------
  static FareBreakdown localEstimateRide({
    required double distanceKm,
    double detourKm = 0,
    String vehicleType = 'car',
    int seats = 1,
  }) {
    final perKm = liveRidePerKm[vehicleType] ?? liveRidePerKm['car'] ?? 6.5;
    final base = liveRideBaseFare;
    final distC = (distanceKm * perKm);
    final detC = detourKm * 4.0;
    final perSeat = max(liveRideMinFare, min(2500.0, base + distC + detC));
    final subtotal = seats == 1 ? perSeat : perSeat * (1 + (seats - 1) * 0.85);
    final comm = double.parse((subtotal * liveCommissionRate).toStringAsFixed(2));
    final earn = double.parse((subtotal - comm).toStringAsFixed(2));
    return FareBreakdown(
      serviceType: 'ride',
      distanceKm: double.parse(distanceKm.toStringAsFixed(1)),
      detourKm: double.parse(detourKm.toStringAsFixed(1)),
      baseFare: base,
      distanceCharge: double.parse(distC.toStringAsFixed(2)),
      detourCharge: double.parse(detC.toStringAsFixed(2)),
      commissionRate: liveCommissionRate,
      commissionAmount: comm,
      totalAmount: double.parse(subtotal.toStringAsFixed(2)),
      providerEarning: earn,
    );
  }

  static FareBreakdown localEstimateParcel({
    required double distanceKm,
    String size = 'small',
    double weightKg = 1,
    bool isFragile = false,
  }) {
    final base = liveParcelBaseFare;
    final distC = distanceKm * liveParcelPerKm;
    final sizeC = liveParcelSizeAddon[size] ?? 0.0;
    final weightC = max(0.0, weightKg - 1) * 6.0;
    final fragileC = isFragile ? liveParcelFragileAddon : 0.0;
    final subtotal = max(40.0, min(3000.0, base + distC + sizeC + weightC + fragileC));
    final comm = double.parse((subtotal * liveCommissionRate).toStringAsFixed(2));
    final earn = double.parse((subtotal - comm).toStringAsFixed(2));
    return FareBreakdown(
      serviceType: 'parcel',
      distanceKm: double.parse(distanceKm.toStringAsFixed(1)),
      baseFare: base,
      distanceCharge: double.parse(distC.toStringAsFixed(2)),
      sizeCharge: sizeC,
      weightCharge: double.parse(weightC.toStringAsFixed(2)),
      fragileCharge: fragileC,
      commissionRate: liveCommissionRate,
      commissionAmount: comm,
      totalAmount: double.parse(subtotal.toStringAsFixed(2)),
      providerEarning: earn,
    );
  }

  static double estimateDistanceKm(SelectedPlace a, SelectedPlace b) {
    const r = 6371.0;
    final dLat = (b.lat - a.lat) * pi / 180;
    final dLng = (b.lng - a.lng) * pi / 180;
    final h = sin(dLat / 2) * sin(dLat / 2) +
        cos(a.lat * pi / 180) * cos(b.lat * pi / 180) * sin(dLng / 2) * sin(dLng / 2);
    return max(2.0, 2 * r * asin(sqrt(h)) * 1.28);
  }

  /// Dynamic itemized fare quote from live backend `POST /api/fares/quote`.
  Future<FareBreakdown> fetchFareQuote({
    required String serviceType, // 'ride' | 'parcel'
    required double distanceKm,
    String vehicleType = 'car',
    int seats = 1,
    double detourKm = 0,
    String size = 'small',
    double weightKg = 1.0,
    bool isFragile = false,
  }) async {
    final data = await _post('/api/fares/quote', {
      'serviceType': serviceType,
      'distanceKm': max(1.0, distanceKm),
      'detourKm': detourKm,
      'vehicleType': vehicleType,
      'seats': seats,
      'size': size,
      'weightKg': weightKg,
      'isFragile': isFragile,
    });
    return FareBreakdown.fromJson((data['quote'] as Map).cast<String, dynamic>());
  }

  /// Lists all currently open rides for availability display.
  Future<List<RideModel>> fetchOpenRides() async {
    final data = await _get('/api/rides');
    return ((data['rides'] as List?) ?? [])
        .map((e) => RideModel.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  // ---------- RIDES ----------
  Future<List<RideMatch>> searchRides({
    required SelectedPlace pickup,
    required SelectedPlace drop,
    required int seats,
    required double maxDetourKm,
  }) async {
    if (demoMode) {
      final dist = estimateDistanceKm(pickup, drop);
      return _demoRides
          .where((r) => r.availableSeats >= seats)
          .map((r) => RideMatch(
                ride: r,
                matchScore: r.originName.contains('चारबाग') && pickup.address.toLowerCase().contains('lucknow') ? 91.5 : 78.0,
                totalDetourKm: 2.1,
                detourMin: 5,
                fare: localEstimateRide(distanceKm: dist, detourKm: 2.1, vehicleType: r.vehicleType, seats: seats),
              ))
          .toList();
    }
    final data = await _post('/api/rides/search', {
      'pickupLat': pickup.lat,
      'pickupLng': pickup.lng,
      'dropLat': drop.lat,
      'dropLng': drop.lng,
      'seats': seats,
      'maxDetourKm': maxDetourKm,
    });
    return (data['matches'] as List)
        .map((e) => RideMatch.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<void> offerRide({
    required SelectedPlace origin,
    required SelectedPlace dest,
    required String vehicleType,
    required int totalSeats,
    required bool acceptsParcel,
    String? notes,
  }) async {
    if (demoMode) {
      final d = estimateDistanceKm(origin, dest);
      final f = localEstimateRide(distanceKm: d, vehicleType: vehicleType);
      _demoRides.insert(
        0,
        RideModel(
          id: 'demo-ride-${DateTime.now().millisecondsSinceEpoch}',
          driverName: user?.name ?? 'आप (Driver)',
          driverRating: 5.0,
          driverVerified: true,
          vehicleType: vehicleType,
          vehicleModel: vehicleType.toUpperCase(),
          originName: origin.name,
          destName: dest.name,
          departureTime: 'आज, अगले 2 घंटे में',
          availableSeats: totalSeats,
          totalSeats: totalSeats,
          distanceKm: double.parse(d.toStringAsFixed(1)),
          suggestedFare: f.totalAmount,
          acceptsParcel: acceptsParcel,
        ),
      );
      notifyListeners();
      return;
    }
    await _post('/api/rides', {
      'originName': origin.name,
      'originLat': origin.lat,
      'originLng': origin.lng,
      'destName': dest.name,
      'destLat': dest.lat,
      'destLng': dest.lng,
      'vehicleType': vehicleType,
      'totalSeats': totalSeats,
      'acceptsParcel': acceptsParcel,
      'notes': notes,
      'departureTime': DateTime.now().add(const Duration(hours: 2)).toIso8601String(),
    });
  }

  Future<RideBookingModel> bookRide({
    required RideMatch match,
    required SelectedPlace pickup,
    required SelectedPlace drop,
    required int seats,
  }) async {
    if (demoMode) {
      final b = RideBookingModel(
        id: 'demo-bk-${DateTime.now().millisecondsSinceEpoch}',
        rideId: match.ride.id,
        pickupName: pickup.name,
        pickupLat: pickup.lat,
        pickupLng: pickup.lng,
        dropName: drop.name,
        dropLat: drop.lat,
        dropLng: drop.lng,
        seatsRequested: seats,
        totalAmount: match.fare.totalAmount,
        commissionAmount: match.fare.commissionAmount,
        providerEarning: match.fare.providerEarning,
        status: 'confirmed',
        paymentStatus: 'paid',
        startOtp: '${1000 + Random().nextInt(9000)}',
        driverName: match.ride.driverName,
        riderName: user?.name ?? 'आप',
        driverId: 'demo-driver',
        riderId: user?.id ?? 'demo-me',
      );
      _demoRideBookings.insert(0, b);
      notifyListeners();
      return b;
    }
    final data = await _post('/api/rides/${match.ride.id}/book', {
      'pickupName': pickup.name,
      'pickupLat': pickup.lat,
      'pickupLng': pickup.lng,
      'dropName': drop.name,
      'dropLat': drop.lat,
      'dropLng': drop.lng,
      'seats': seats,
    });
    return RideBookingModel.fromJson((data['booking'] as Map).cast<String, dynamic>());
  }

  Future<List<RideBookingModel>> fetchRideBookings() async {
    if (demoMode) return _demoRideBookings;
    final data = await _get('/api/ride-bookings');
    return (data['bookings'] as List)
        .map((e) => RideBookingModel.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<void> rideBookingAction(String id, String action, {Map<String, dynamic>? body}) async {
    if (demoMode) {
      final idx = _demoRideBookings.indexWhere((b) => b.id == id);
      if (idx >= 0) {
        final old = _demoRideBookings[idx];
        final nextStatus = action == 'accept'
            ? 'payment_pending'
            : action == 'start'
                ? 'in_progress'
                : action == 'complete'
                    ? 'completed'
                    : 'cancelled';
        _demoRideBookings[idx] = RideBookingModel(
          id: old.id,
          rideId: old.rideId,
          pickupName: old.pickupName,
          dropName: old.dropName,
          seatsRequested: old.seatsRequested,
          totalAmount: old.totalAmount,
          commissionAmount: old.commissionAmount,
          providerEarning: old.providerEarning,
          status: nextStatus,
          paymentStatus: old.paymentStatus,
          startOtp: old.startOtp,
          driverName: old.driverName,
          riderName: old.riderName,
          driverId: old.driverId,
          riderId: old.riderId,
        );
      }
      notifyListeners();
      return;
    }
    await _post('/api/ride-bookings/$id/$action', body ?? {});
  }

  Future<Map<String, dynamic>> completeRideBooking(String id) async {
    return _post('/api/ride-bookings/$id/complete', {});
  }

  Future<Map<String, dynamic>> confirmCashReceived(String bookingType, String bookingId) async {
    return _post('/api/payments/cash-confirm', {
      'bookingType': bookingType,
      'bookingId': bookingId,
    });
  }

  // ---------- NATIVE IN-APP WEBRTC VOICE CALLING ----------
  Future<Map<String, dynamic>> startVoiceCall({
    required String bookingType,
    required String bookingId,
    required String offerSdp,
  }) async {
    return _post('/api/calls/start', {
      'bookingType': bookingType,
      'bookingId': bookingId,
      'offerSdp': offerSdp,
    });
  }

  Future<Map<String, dynamic>?> fetchIncomingCall() async {
    if (token == null || demoMode) return null;
    final data = await _get('/api/calls/incoming');
    final c = data['call'];
    return c is Map ? c.cast<String, dynamic>() : null;
  }

  Future<Map<String, dynamic>> fetchCallState(String callId, {int since = 0}) async {
    return _get('/api/calls/$callId/state?since=$since');
  }

  Future<Map<String, dynamic>> answerVoiceCall(String callId, String answerSdp) async {
    return _post('/api/calls/$callId/answer', {'answerSdp': answerSdp});
  }

  Future<void> sendCallIce(String callId, List<Map<String, dynamic>> candidates) async {
    if (candidates.isEmpty) return;
    await _post('/api/calls/$callId/ice', {'candidates': candidates});
  }

  Future<void> endVoiceCall(String callId) async {
    await _post('/api/calls/$callId/end', {});
  }

  // ---------- PARCELS ----------
  Future<ParcelModel> createParcel({
    required SelectedPlace pickup,
    required SelectedPlace drop,
    required String receiverName,
    required String receiverPhone,
    required String parcelType,
    required String size,
    required double weightKg,
    required bool isFragile,
    required String description,
    required bool prohibitedConfirmed,
  }) async {
    if (demoMode) {
      final d = estimateDistanceKm(pickup, drop);
      final f = localEstimateParcel(distanceKm: d, size: size, weightKg: weightKg, isFragile: isFragile);
      final p = ParcelModel(
        id: 'demo-pcl-${DateTime.now().millisecondsSinceEpoch}',
        pickupName: pickup.name,
        pickupLat: pickup.lat,
        pickupLng: pickup.lng,
        dropName: drop.name,
        dropLat: drop.lat,
        dropLng: drop.lng,
        parcelType: parcelType,
        size: size,
        weightKg: weightKg,
        isFragile: isFragile,
        description: description,
        totalAmount: f.totalAmount,
        commissionAmount: f.commissionAmount,
        providerEarning: f.providerEarning,
        status: 'open',
        paymentStatus: 'unpaid',
        pickupOtp: '${1000 + Random().nextInt(9000)}',
        deliveryOtp: '${1000 + Random().nextInt(9000)}',
        senderId: user?.id ?? 'demo-me',
      );
      _demoParcels.insert(0, p);
      notifyListeners();
      return p;
    }
    final data = await _post('/api/parcels', {
      'pickupName': pickup.name,
      'pickupLat': pickup.lat,
      'pickupLng': pickup.lng,
      'dropName': drop.name,
      'dropLat': drop.lat,
      'dropLng': drop.lng,
      'receiverName': receiverName,
      'receiverPhone': receiverPhone,
      'parcelType': parcelType,
      'size': size,
      'weightKg': weightKg,
      'isFragile': isFragile,
      'description': description,
      'prohibitedConfirmed': prohibitedConfirmed,
    });
    return ParcelModel.fromJson((data['parcel'] as Map).cast<String, dynamic>());
  }

  Future<List<ParcelModel>> fetchParcels({bool mine = false}) async {
    if (demoMode) {
      if (mine) return _demoParcels;
      return _demoParcels.where((p) => p.status == 'open' || p.status == 'pickup_pending' || p.status == 'in_transit').toList();
    }
    final data = await _get(mine ? '/api/parcels?mine=true' : '/api/parcels');
    return (data['parcels'] as List)
        .map((e) => ParcelModel.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<void> parcelAction(String id, String action, {Map<String, dynamic>? body}) async {
    if (demoMode) {
      final idx = _demoParcels.indexWhere((p) => p.id == id);
      if (idx >= 0) {
        final o = _demoParcels[idx];
        final next = action == 'accept'
            ? 'pickup_pending'
            : action == 'pickup'
                ? 'in_transit'
                : 'delivered';
        _demoParcels[idx] = ParcelModel(
          id: o.id,
          pickupName: o.pickupName,
          dropName: o.dropName,
          parcelType: o.parcelType,
          size: o.size,
          weightKg: o.weightKg,
          isFragile: o.isFragile,
          description: o.description,
          totalAmount: o.totalAmount,
          commissionAmount: o.commissionAmount,
          providerEarning: o.providerEarning,
          status: next,
          paymentStatus: o.paymentStatus,
          pickupOtp: o.pickupOtp,
          deliveryOtp: o.deliveryOtp,
          senderId: o.senderId,
          carrierId: action == 'accept' ? (user?.id ?? 'demo-me') : o.carrierId,
        );
        if (next == 'delivered') {
          _demoWallet += o.providerEarning;
          _demoLedger.insert(
            0,
            LedgerEntry(
              id: 'led-${DateTime.now().millisecondsSinceEpoch}',
              entryType: 'credit',
              category: 'parcel_earning',
              amount: o.providerEarning,
              balanceAfter: _demoWallet,
              description: 'पार्सल कमाई (${o.pickupName} → ${o.dropName})',
              createdAt: '2026-12-22',
            ),
          );
        }
      }
      notifyListeners();
      return;
    }
    await _post('/api/parcels/$id/$action', body ?? {});
  }

  // ---------- PAYMENTS & WALLET ----------
  Future<void> payBooking({
    required String bookingType,
    required String bookingId,
    String method = 'upi',
  }) async {
    if (demoMode) {
      if (bookingType == 'ride') {
        final i = _demoRideBookings.indexWhere((b) => b.id == bookingId);
        if (i >= 0) {
          final b = _demoRideBookings[i];
          _demoRideBookings[i] = RideBookingModel(
            id: b.id,
            rideId: b.rideId,
            pickupName: b.pickupName,
            dropName: b.dropName,
            seatsRequested: b.seatsRequested,
            totalAmount: b.totalAmount,
            commissionAmount: b.commissionAmount,
            providerEarning: b.providerEarning,
            status: 'confirmed',
            paymentStatus: 'paid',
            startOtp: b.startOtp,
            driverName: b.driverName,
            riderName: b.riderName,
            driverId: b.driverId,
            riderId: b.riderId,
          );
        }
      }
      notifyListeners();
      return;
    }
    await _post('/api/payments/pay', {
      'bookingType': bookingType,
      'bookingId': bookingId,
      'method': method,
    });
  }

  Future<Map<String, dynamic>> createRazorpayOrder({
    required String bookingType,
    required String bookingId,
  }) async {
    return _post('/api/payments/razorpay/order', {
      'bookingType': bookingType,
      'bookingId': bookingId,
    });
  }

  Future<Map<String, dynamic>> verifyRazorpayPayment({
    required String bookingType,
    required String bookingId,
    required String razorpayOrderId,
    required String razorpayPaymentId,
    required String razorpaySignature,
    String method = 'upi',
  }) async {
    return _post('/api/payments/razorpay/verify', {
      'bookingType': bookingType,
      'bookingId': bookingId,
      'razorpayOrderId': razorpayOrderId,
      'razorpayPaymentId': razorpayPaymentId,
      'razorpaySignature': razorpaySignature,
      'method': method,
    });
  }

  Future<Map<String, dynamic>> fetchWallet() async {
    if (demoMode) {
      return {
        'balance': _demoWallet,
        'summary': {
          'totalEarnings': _demoLedger
              .where((e) => e.entryType == 'credit')
              .fold<double>(0, (s, e) => s + e.amount),
          'totalPayouts': 0.0,
          'totalRefunds': 0.0,
        },
        'ledger': _demoLedger,
      };
    }
    final data = await _get('/api/wallet');
    return {
      'balance': (data['balance'] as num?)?.toDouble() ?? 0.0,
      'summary': (data['summary'] as Map?)?.cast<String, dynamic>() ?? {},
      'ledger': (data['ledger'] as List)
          .map((e) => LedgerEntry.fromJson((e as Map).cast<String, dynamic>()))
          .toList(),
    };
  }

  Future<void> requestPayout(double amount, String upiId) async {
    if (demoMode) {
      if (amount > _demoWallet) throw Exception('वॉलेट में पर्याप्त राशि नहीं है।');
      _demoWallet -= amount;
      _demoLedger.insert(
        0,
        LedgerEntry(
          id: 'led-${DateTime.now().millisecondsSinceEpoch}',
          entryType: 'debit',
          category: 'payout',
          amount: amount,
          balanceAfter: _demoWallet,
          description: 'UPI निकासी ($upiId)',
          createdAt: '2026-12-22',
        ),
      );
      notifyListeners();
      return;
    }
    await _post('/api/wallet/payout', {'amount': amount, 'upiId': upiId});
  }

  Future<RideModel> fetchRideById(String rideId) async {
    final data = await _get('/api/rides/$rideId');
    return RideModel.fromJson((data['ride'] as Map).cast<String, dynamic>());
  }

  Future<RideBookingModel> bookRideById({
    required String rideId,
    required String pickupName,
    double? pickupLat,
    double? pickupLng,
    required String dropName,
    double? dropLat,
    double? dropLng,
    int seats = 1,
  }) async {
    final data = await _post('/api/rides/$rideId/book', {
      'pickupName': pickupName,
      if (pickupLat != null) 'pickupLat': pickupLat,
      if (pickupLng != null) 'pickupLng': pickupLng,
      'dropName': dropName,
      if (dropLat != null) 'dropLat': dropLat,
      if (dropLng != null) 'dropLng': dropLng,
      'seats': seats,
    });
    return RideBookingModel.fromJson((data['booking'] as Map).cast<String, dynamic>());
  }

  Future<Map<String, dynamic>?> fetchBankAccount() async {
    final data = await _get('/api/wallet/bank');
    final b = data['bank'];
    return b is Map ? b.cast<String, dynamic>() : null;
  }

  Future<Map<String, dynamic>> saveBankAccount({
    String? bankName,
    String? accountHolder,
    String? accountNumber,
    String? ifscCode,
    String? upiId,
    String? qrImage,
    bool includeQr = false,
  }) async {
    final body = <String, dynamic>{
      'bankName': bankName ?? '',
      'accountHolder': accountHolder ?? '',
      'accountNumber': accountNumber ?? '',
      'ifscCode': ifscCode ?? '',
      'upiId': upiId ?? '',
      if (includeQr) 'qrImage': qrImage,
    };
    final data = await _post('/api/wallet/bank', body);
    return (data['bank'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  Future<Map<String, dynamic>> fetchPayeeInfo(String bookingType, String bookingId) async {
    return _get('/api/payments/payee-info/$bookingType/$bookingId');
  }

  Future<Map<String, dynamic>> selectCashPayment(String bookingType, String bookingId) async {
    return _post('/api/payments/cash', {
      'bookingType': bookingType,
      'bookingId': bookingId,
    });
  }

  Future<List<Map<String, dynamic>>> fetchVehicles() async {
    final data = await _get('/api/vehicles');
    return ((data['vehicles'] as List?) ?? [])
        .map((e) => (e as Map).cast<String, dynamic>())
        .toList();
  }

  Future<void> submitDispute({
    String bookingType = 'ride',
    String bookingId = 'general',
    required String category,
    required String description,
  }) async {
    await _post('/api/disputes', {
      'bookingType': bookingType,
      'bookingId': bookingId,
      'category': category,
      'description': description,
    });
  }

  Future<void> registerVehicle(String type, String model, String regNo, int seats) async {
    if (demoMode) return;
    await _post('/api/vehicles', {
      'vehicleType': type,
      'brandModel': model,
      'registrationNumber': regNo,
      'seatCapacity': seats,
    });
  }

  Future<List<Map<String, dynamic>>> fetchKycDocs() async {
    final data = await _get('/api/users/documents');
    return ((data['documents'] as List?) ?? [])
        .map((e) => (e as Map).cast<String, dynamic>())
        .toList();
  }

  Future<Map<String, dynamic>> submitKycDoc(
    String docType,
    String docNumber, {
    String? fileRef,
  }) async {
    final res = await _post('/api/users/documents', {
      'docType': docType,
      'docNumber': docNumber,
      if (fileRef != null) 'fileRef': fileRef,
    });
    return (res['document'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  // ---------- OPEN PASSENGER RIDE REQUESTS (Broadcast to ALL users) ----------
  Future<Map<String, dynamic>> createRideRequest({
    required SelectedPlace pickup,
    required SelectedPlace drop,
    required String vehicleType,
    int seats = 1,
    double? distanceKm,
    String paymentMethod = 'cash',
  }) async {
    final data = await _post('/api/ride-requests', {
      'pickupName': pickup.name,
      'pickupLat': pickup.lat,
      'pickupLng': pickup.lng,
      'dropName': drop.name,
      'dropLat': drop.lat,
      'dropLng': drop.lng,
      'vehicleType': vehicleType,
      'seats': seats,
      if (distanceKm != null) 'distanceKm': distanceKm,
      'paymentMethod': paymentMethod,
    });
    return (data['request'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  Future<Map<String, dynamic>> fetchRideRequestById(String requestId) async {
    final data = await _get('/api/ride-requests/$requestId');
    return (data['request'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  Future<RideBookingModel> acceptRideRequest(String requestId) async {
    final data = await _post('/api/ride-requests/$requestId/accept', {});
    return RideBookingModel.fromJson((data['booking'] as Map).cast<String, dynamic>());
  }

  // ---------- SERVICES, REFERRALS, DRIVER PARTNER & CUSTOMER SETUP ----------
  Future<List<Map<String, dynamic>>> fetchServices() async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/api/services'))
          .timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        return ((data['services'] as List?) ?? [])
            .map((e) => (e as Map).cast<String, dynamic>())
            .toList();
      }
    } catch (_) {}
    return [];
  }

  Future<Map<String, dynamic>> validateReferralCode(String code) async {
    return _post('/api/referrals/validate', {'code': code});
  }

  Future<Map<String, dynamic>> saveCustomerSetup({
    required String name,
    String? dob,
    required String gender,
    bool receiveUpdates = false,
    String? referralCode,
  }) async {
    final data = await _post('/api/customer/profile', {
      'name': name,
      if (dob != null) 'dob': dob,
      'gender': gender,
      'receiveUpdates': receiveUpdates,
      if (referralCode != null && referralCode.isNotEmpty) 'referralCode': referralCode,
    });
    await fetchMe();
    return data;
  }

  Future<Map<String, dynamic>> fetchDriverProfile() async {
    final data = await _get('/api/driver/profile');
    return (data['profile'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  Future<Map<String, dynamic>> saveDriverProfile({
    required String name,
    required String dob,
    required String gender,
    required String city,
    String? photoUrl,
    String? referralCode,
  }) async {
    final data = await _post('/api/driver/profile', {
      'name': name,
      'dob': dob,
      'gender': gender,
      'city': city,
      if (photoUrl != null) 'photoUrl': photoUrl,
      if (referralCode != null && referralCode.isNotEmpty) 'referralCode': referralCode,
    });
    await fetchMe();
    return (data['profile'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  Future<Map<String, dynamic>> submitDriverVehicle({
    required String serviceType,
    required String vehicleTier,
    required String numberPlate,
    required String vehicleName,
    String? vehicleImage,
  }) async {
    final data = await _post('/api/driver/vehicle', {
      'serviceType': serviceType,
      'vehicleTier': vehicleTier,
      'numberPlate': numberPlate,
      'vehicleName': vehicleName,
      if (vehicleImage != null) 'vehicleImage': vehicleImage,
    });
    return (data['profile'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  Future<void> setDriverOnline({required bool isOnline, double? lat, double? lng}) async {
    await _post('/api/driver/online', {
      'isOnline': isOnline,
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
    });
  }

  Future<Map<String, dynamic>> fetchDriverDashboard() async {
    return _get('/api/driver/dashboard');
  }

  Future<List<Map<String, dynamic>>> fetchNearbyDrivers() async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/api/drivers/nearby'))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        return ((data['drivers'] as List?) ?? [])
            .map((e) => (e as Map).cast<String, dynamic>())
            .toList();
      }
    } catch (_) {}
    return [];
  }

  Future<Map<String, dynamic>> fetchDriverEarnings() async {
    final data = await _get('/api/driver/earnings');
    return (data['earnings'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  Future<List<Map<String, dynamic>>> fetchDriverPaymentHistory() async {
    final data = await _get('/api/driver/payment-history');
    return ((data['history'] as List?) ?? [])
        .map((e) => (e as Map).cast<String, dynamic>())
        .toList();
  }

  Future<void> requestProfileChange({String? name, String? phone, String? city, String? photoUrl}) async {
    await _post('/api/profile/request-change', {
      if (name != null) 'name': name,
      if (phone != null) 'phone': phone,
      if (city != null) 'city': city,
      if (photoUrl != null) 'photoUrl': photoUrl,
    });
  }

  Future<List<Map<String, dynamic>>> fetchWithdrawals() async {
    final data = await _get('/api/driver/withdrawals');
    return ((data['withdrawals'] as List?) ?? [])
        .map((e) => (e as Map).cast<String, dynamic>())
        .toList();
  }

  Future<void> requestWithdrawal(double amount, {String? note}) async {
    await _post('/api/driver/withdrawals', {'amount': amount, if (note != null) 'note': note});
  }

  // ---------- HOME BANNERS & POPUP ADS (Admin Managed) ----------
  Future<Map<String, dynamic>?> fetchActivePopup(String role) async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/api/app/popup?role=$role'))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final p = data['popup'];
        return p is Map ? p.cast<String, dynamic>() : null;
      }
    } catch (_) {}
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchHomeBanners() async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/api/home/banners'))
          .timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        return ((data['banners'] as List?) ?? [])
            .map((e) => (e as Map).cast<String, dynamic>())
            .toList();
      }
    } catch (_) {}
    return [];
  }

  // ---------- LIVE LOCATION TRACKING ----------
  Future<void> updateLiveLocation({
    required String bookingType,
    required String bookingId,
    required double lat,
    required double lng,
    double heading = 0,
    double speedKmh = 0,
  }) async {
    if (demoMode) return;
    await _post('/api/location/update', {
      'bookingType': bookingType,
      'bookingId': bookingId,
      'lat': lat,
      'lng': lng,
      'heading': heading,
      'speedKmh': speedKmh,
    });
  }

  Future<Map<String, dynamic>> fetchLiveLocation({
    required String bookingType,
    required String bookingId,
  }) async {
    if (demoMode) {
      return {'ok': true, 'isActive': true, 'providerLocation': null};
    }
    return _get('/api/location/$bookingType/$bookingId');
  }
}
