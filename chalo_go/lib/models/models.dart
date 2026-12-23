class UserProfile {
  final String id;
  final String phone;
  final String? name;
  final String? email;
  final String? gender;
  final String? photoUrl;
  final String authProvider;
  final String language;
  final bool termsAccepted;
  final double ratingAvg;
  final int ratingCount;
  final double walletBalance;
  final List<String> roleFlags;

  const UserProfile({
    required this.id,
    required this.phone,
    this.name,
    this.email,
    this.gender,
    this.photoUrl,
    this.authProvider = 'phone',
    this.language = 'hi',
    this.termsAccepted = false,
    this.ratingAvg = 5.0,
    this.ratingCount = 0,
    this.walletBalance = 0.0,
    this.roleFlags = const ['rider', 'sender'],
  });

  factory UserProfile.fromJson(Map<String, dynamic> j) => UserProfile(
        id: j['id']?.toString() ?? '',
        phone: j['phone']?.toString() ?? '',
        name: j['name']?.toString(),
        email: j['email']?.toString(),
        gender: j['gender']?.toString(),
        photoUrl: j['photoUrl']?.toString(),
        authProvider: j['authProvider']?.toString() ?? 'phone',
        language: j['language']?.toString() ?? 'hi',
        termsAccepted: j['termsAccepted'] == true,
        ratingAvg: (j['ratingAvg'] as num?)?.toDouble() ?? 5.0,
        ratingCount: (j['ratingCount'] as num?)?.toInt() ?? 0,
        walletBalance: (j['walletBalance'] as num?)?.toDouble() ?? 0.0,
        roleFlags: (j['roleFlags'] as List?)?.map((e) => e.toString()).toList() ??
            ['rider', 'sender'],
      );
}

class FareBreakdown {
  final String serviceType;
  final double distanceKm;
  final double detourKm;
  final double baseFare;
  final double distanceCharge;
  final double detourCharge;
  final double sizeCharge;
  final double weightCharge;
  final double fragileCharge;
  final double commissionRate;
  final double commissionAmount;
  final double taxAmount;
  final double gatewayFee;
  final double totalAmount;
  final double providerEarning;

  const FareBreakdown({
    required this.serviceType,
    required this.distanceKm,
    this.detourKm = 0,
    required this.baseFare,
    required this.distanceCharge,
    this.detourCharge = 0,
    this.sizeCharge = 0,
    this.weightCharge = 0,
    this.fragileCharge = 0,
    required this.commissionRate,
    required this.commissionAmount,
    this.taxAmount = 0,
    this.gatewayFee = 0,
    required this.totalAmount,
    required this.providerEarning,
  });

  factory FareBreakdown.fromJson(Map<String, dynamic> j) => FareBreakdown(
        serviceType: j['serviceType']?.toString() ?? 'ride',
        distanceKm: (j['distanceKm'] as num?)?.toDouble() ?? 0,
        detourKm: (j['detourKm'] as num?)?.toDouble() ?? 0,
        baseFare: (j['baseFare'] as num?)?.toDouble() ?? 0,
        distanceCharge: (j['distanceCharge'] as num?)?.toDouble() ?? 0,
        detourCharge: (j['detourCharge'] as num?)?.toDouble() ?? 0,
        sizeCharge: (j['sizeCharge'] as num?)?.toDouble() ?? 0,
        weightCharge: (j['weightCharge'] as num?)?.toDouble() ?? 0,
        fragileCharge: (j['fragileCharge'] as num?)?.toDouble() ?? 0,
        commissionRate: (j['commissionRate'] as num?)?.toDouble() ?? 0.1,
        commissionAmount: (j['commissionAmount'] as num?)?.toDouble() ?? 0,
        taxAmount: (j['taxAmount'] as num?)?.toDouble() ?? 0,
        gatewayFee: (j['gatewayFee'] as num?)?.toDouble() ?? 0,
        totalAmount: (j['totalAmount'] as num?)?.toDouble() ?? 0,
        providerEarning: (j['providerEarning'] as num?)?.toDouble() ?? 0,
      );
}

class RideModel {
  final String id;
  final String driverId;
  final String driverName;
  final double driverRating;
  final bool driverVerified;
  final String vehicleType;
  final String vehicleModel;
  final String originName;
  final double? originLat;
  final double? originLng;
  final String destName;
  final double? destLat;
  final double? destLng;
  final String departureTime;
  final int availableSeats;
  final int totalSeats;
  final double distanceKm;
  final double suggestedFare;
  final bool acceptsParcel;
  final List<String> stops;
  final String status;

  const RideModel({
    required this.id,
    this.driverId = '',
    required this.driverName,
    required this.driverRating,
    required this.driverVerified,
    required this.vehicleType,
    required this.vehicleModel,
    required this.originName,
    this.originLat,
    this.originLng,
    required this.destName,
    this.destLat,
    this.destLng,
    required this.departureTime,
    required this.availableSeats,
    required this.totalSeats,
    required this.distanceKm,
    required this.suggestedFare,
    this.acceptsParcel = true,
    this.stops = const [],
    this.status = 'open',
  });

  factory RideModel.fromJson(Map<String, dynamic> j) {
    final driver = (j['driver'] as Map?)?.cast<String, dynamic>() ?? {};
    final vehicle = (j['vehicle'] as Map?)?.cast<String, dynamic>() ?? {};
    final stopsList = (j['stops'] as List?) ?? [];
    return RideModel(
      id: j['id']?.toString() ?? '',
      driverId: driver['id']?.toString() ?? '',
      driverName: driver['name']?.toString() ?? 'Driver',
      driverRating: (driver['ratingAvg'] as num?)?.toDouble() ?? 4.8,
      driverVerified: driver['isVerified'] == true,
      vehicleType: vehicle['vehicleType']?.toString() ?? 'car',
      vehicleModel: vehicle['brandModel']?.toString() ?? 'Car',
      originName: j['originName']?.toString() ?? '',
      originLat: (j['originLat'] as num?)?.toDouble(),
      originLng: (j['originLng'] as num?)?.toDouble(),
      destName: j['destName']?.toString() ?? '',
      destLat: (j['destLat'] as num?)?.toDouble(),
      destLng: (j['destLng'] as num?)?.toDouble(),
      departureTime: j['departureTime']?.toString() ?? '',
      availableSeats: (j['availableSeats'] as num?)?.toInt() ?? 0,
      totalSeats: (j['totalSeats'] as num?)?.toInt() ?? 0,
      distanceKm: (j['distanceKm'] as num?)?.toDouble() ?? 0,
      suggestedFare: (j['suggestedFare'] as num?)?.toDouble() ?? 0,
      acceptsParcel: j['acceptsParcel'] != false,
      stops: stopsList.map((s) => (s as Map)['name']?.toString() ?? '').toList(),
      status: j['status']?.toString() ?? 'open',
    );
  }
}

class RideMatch {
  final RideModel ride;
  final double matchScore;
  final double totalDetourKm;
  final int detourMin;
  final FareBreakdown fare;

  const RideMatch({
    required this.ride,
    required this.matchScore,
    required this.totalDetourKm,
    required this.detourMin,
    required this.fare,
  });

  factory RideMatch.fromJson(Map<String, dynamic> j) {
    final m = (j['match'] as Map).cast<String, dynamic>();
    return RideMatch(
      ride: RideModel.fromJson((j['ride'] as Map).cast<String, dynamic>()),
      matchScore: (m['matchScore'] as num?)?.toDouble() ?? 0,
      totalDetourKm: (m['totalDetourKm'] as num?)?.toDouble() ?? 0,
      detourMin: (m['detourMin'] as num?)?.toInt() ?? 0,
      fare: FareBreakdown.fromJson((j['fareBreakdown'] as Map).cast<String, dynamic>()),
    );
  }
}

class RideBookingModel {
  final String id;
  final String rideId;
  final String pickupName;
  final double? pickupLat;
  final double? pickupLng;
  final String dropName;
  final double? dropLat;
  final double? dropLng;
  final int seatsRequested;
  final double totalAmount;
  final double commissionAmount;
  final double providerEarning;
  final String status;
  final String paymentStatus;
  final String? startOtp;
  final String driverName;
  final String? driverPhone;
  final String riderName;
  final String? riderPhone;
  final String driverId;
  final String riderId;

  const RideBookingModel({
    required this.id,
    required this.rideId,
    required this.pickupName,
    this.pickupLat,
    this.pickupLng,
    required this.dropName,
    this.dropLat,
    this.dropLng,
    required this.seatsRequested,
    required this.totalAmount,
    required this.commissionAmount,
    required this.providerEarning,
    required this.status,
    required this.paymentStatus,
    this.startOtp,
    required this.driverName,
    this.driverPhone,
    required this.riderName,
    this.riderPhone,
    required this.driverId,
    required this.riderId,
  });

  factory RideBookingModel.fromJson(Map<String, dynamic> j) {
    final d = (j['driver'] as Map?)?.cast<String, dynamic>() ?? {};
    final r = (j['rider'] as Map?)?.cast<String, dynamic>() ?? {};
    return RideBookingModel(
      id: j['id']?.toString() ?? '',
      rideId: j['rideId']?.toString() ?? '',
      pickupName: j['pickupName']?.toString() ?? '',
      pickupLat: (j['pickupLat'] as num?)?.toDouble(),
      pickupLng: (j['pickupLng'] as num?)?.toDouble(),
      dropName: j['dropName']?.toString() ?? '',
      dropLat: (j['dropLat'] as num?)?.toDouble(),
      dropLng: (j['dropLng'] as num?)?.toDouble(),
      seatsRequested: (j['seatsRequested'] as num?)?.toInt() ?? 1,
      totalAmount: (j['totalAmount'] as num?)?.toDouble() ?? 0,
      commissionAmount: (j['commissionAmount'] as num?)?.toDouble() ?? 0,
      providerEarning: (j['providerEarning'] as num?)?.toDouble() ?? 0,
      status: j['status']?.toString() ?? 'requested',
      paymentStatus: j['paymentStatus']?.toString() ?? 'unpaid',
      startOtp: j['startOtp']?.toString(),
      driverName: d['name']?.toString() ?? 'Driver',
      driverPhone: d['phone']?.toString(),
      riderName: r['name']?.toString() ?? 'Rider',
      riderPhone: r['phone']?.toString(),
      driverId: d['id']?.toString() ?? '',
      riderId: r['id']?.toString() ?? '',
    );
  }
}

class ParcelModel {
  final String id;
  final String pickupName;
  final double? pickupLat;
  final double? pickupLng;
  final String dropName;
  final double? dropLat;
  final double? dropLng;
  final String parcelType;
  final String size;
  final double weightKg;
  final bool isFragile;
  final String? description;
  final double totalAmount;
  final double commissionAmount;
  final double providerEarning;
  final String status;
  final String paymentStatus;
  final String? pickupOtp;
  final String? deliveryOtp;
  final String senderId;
  final String? senderName;
  final String? senderPhone;
  final String? carrierId;
  final String? carrierName;
  final String? carrierPhone;

  const ParcelModel({
    required this.id,
    required this.pickupName,
    this.pickupLat,
    this.pickupLng,
    required this.dropName,
    this.dropLat,
    this.dropLng,
    required this.parcelType,
    required this.size,
    required this.weightKg,
    required this.isFragile,
    this.description,
    required this.totalAmount,
    required this.commissionAmount,
    required this.providerEarning,
    required this.status,
    required this.paymentStatus,
    this.pickupOtp,
    this.deliveryOtp,
    required this.senderId,
    this.senderName,
    this.senderPhone,
    this.carrierId,
    this.carrierName,
    this.carrierPhone,
  });

  factory ParcelModel.fromJson(Map<String, dynamic> j) {
    final sender = (j['sender'] as Map?)?.cast<String, dynamic>() ?? {};
    final carrier = (j['carrier'] as Map?)?.cast<String, dynamic>() ?? {};
    return ParcelModel(
      id: j['id']?.toString() ?? '',
      pickupName: j['pickupName']?.toString() ?? '',
      pickupLat: (j['pickupLat'] as num?)?.toDouble(),
      pickupLng: (j['pickupLng'] as num?)?.toDouble(),
      dropName: j['dropName']?.toString() ?? '',
      dropLat: (j['dropLat'] as num?)?.toDouble(),
      dropLng: (j['dropLng'] as num?)?.toDouble(),
      parcelType: j['parcelType']?.toString() ?? 'other',
      size: j['size']?.toString() ?? 'small',
      weightKg: (j['weightKg'] as num?)?.toDouble() ?? 1.0,
      isFragile: j['isFragile'] == true,
      description: j['description']?.toString(),
      totalAmount: (j['totalAmount'] as num?)?.toDouble() ?? 0,
      commissionAmount: (j['commissionAmount'] as num?)?.toDouble() ?? 0,
      providerEarning: (j['providerEarning'] as num?)?.toDouble() ?? 0,
      status: j['status']?.toString() ?? 'open',
      paymentStatus: j['paymentStatus']?.toString() ?? 'unpaid',
      pickupOtp: j['pickupOtp']?.toString(),
      deliveryOtp: j['deliveryOtp']?.toString(),
      senderId: sender['id']?.toString() ?? '',
      senderName: sender['name']?.toString(),
      senderPhone: sender['phone']?.toString(),
      carrierId: carrier['id']?.toString(),
      carrierName: carrier['name']?.toString(),
      carrierPhone: carrier['phone']?.toString(),
    );
  }
}

class LedgerEntry {
  final String id;
  final String entryType;
  final String category;
  final double amount;
  final double balanceAfter;
  final String description;
  final String createdAt;

  const LedgerEntry({
    required this.id,
    required this.entryType,
    required this.category,
    required this.amount,
    required this.balanceAfter,
    required this.description,
    required this.createdAt,
  });

  factory LedgerEntry.fromJson(Map<String, dynamic> j) => LedgerEntry(
        id: j['id']?.toString() ?? '',
        entryType: j['entry_type']?.toString() ?? j['entryType']?.toString() ?? 'credit',
        category: j['category']?.toString() ?? '',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        balanceAfter: (j['balance_after'] as num?)?.toDouble() ?? (j['balanceAfter'] as num?)?.toDouble() ?? 0,
        description: j['description']?.toString() ?? '',
        createdAt: j['created_at']?.toString() ?? j['createdAt']?.toString() ?? '',
      );
}
