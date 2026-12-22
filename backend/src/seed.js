'use strict';

/**
 * Seeds sample pilot users, verified vehicles, rides (Lucknow ↔ Barabanki / Kanpur),
 * and sample parcel delivery requests for immediate local testing.
 */
const crypto = require('node:crypto');
const { getDb, seedInitialConfig } = require('./db');
const { estimateRoadDistanceKm, estimateDurationMin } = require('./utils/geo');
const { calculateRideFare, calculateParcelFare } = require('./utils/fare');
const { generateOtp } = require('./utils/http');

function seedSampleData(db = getDb()) {
  seedInitialConfig(db);
  const now = new Date().toISOString();
  const in2h = new Date(Date.now() + 2 * 3600 * 1000).toISOString();
  const in4h = new Date(Date.now() + 4 * 3600 * 1000).toISOString();
  const in6h = new Date(Date.now() + 6 * 3600 * 1000).toISOString();

  const existing = db.prepare('SELECT COUNT(*) AS c FROM users').get().c;
  if (existing > 0) {
    console.log('Seed skipped: database already contains users.');
    return;
  }

  // Pilot Admin, Driver/Carrier, Rider/Sender
  db.prepare(`
    INSERT INTO users (id, phone, name, email, language, role_flags, is_admin, status, terms_accepted_at, privacy_accepted_at, rating_avg, rating_count, wallet_balance, created_at, updated_at)
    VALUES
      ('usr-admin', '+919000000001', 'Chalo Go Admin', 'admin@chalogo.in', 'hi', 'rider,driver,sender,carrier', 1, 'active', ?, ?, 5.0, 0, 0, ?, ?),
      ('usr-driver-1', '+919876543210', 'राजेश वर्मा', 'rajesh@example.com', 'hi', 'rider,driver,carrier', 0, 'active', ?, ?, 4.9, 24, 540, ?, ?),
      ('usr-driver-2', '+919876543211', 'अमित मिश्रा', 'amit@example.com', 'hi', 'rider,driver,carrier', 0, 'active', ?, ?, 4.7, 15, 320, ?, ?),
      ('usr-rider-1', '+919876543212', 'प्रिया शर्मा', 'priya@example.com', 'hi', 'rider,sender', 0, 'active', ?, ?, 4.8, 12, 200, ?, ?)
  `).run(now, now, now, now, now, now, now, now, now, now, now, now, now, now, now, now);

  // Verified KYC docs for pilot drivers
  db.prepare(`
    INSERT INTO documents (id, user_id, doc_type, doc_number_masked, status, reviewer_note, created_at)
    VALUES
      ('doc-1', 'usr-driver-1', 'driving_license', 'UP32********4521', 'verified', 'Pilot approved', ?),
      ('doc-2', 'usr-driver-1', 'rc', 'UP32**8842', 'verified', 'Pilot approved', ?),
      ('doc-3', 'usr-driver-2', 'driving_license', 'UP32********7710', 'verified', 'Pilot approved', ?)
  `).run(now, now, now);

  // Vehicles
  db.prepare(`
    INSERT INTO vehicles (id, owner_id, vehicle_type, brand_model, registration_number, color, seat_capacity, parcel_capacity_kg, doc_status, is_active, created_at)
    VALUES
      ('veh-1', 'usr-driver-1', 'car', 'Maruti Suzuki Swift Dzire', 'UP32AB8842', 'White', 4, 25, 'verified', 1, ?),
      ('veh-2', 'usr-driver-2', 'suv', 'Hyundai Creta', 'UP32CD4410', 'Silver', 5, 35, 'verified', 1, ?)
  `).run(now, now);

  // Ride 1: Lucknow (Charbagh) -> Barabanki via Chinhat/Safedabad
  const d1 = estimateRoadDistanceKm(26.8318, 80.9191, 26.9277, 81.1835);
  const f1 = calculateRideFare({ distanceKm: d1, vehicleType: 'car', seats: 1 });
  db.prepare(`
    INSERT INTO rides (
      id, driver_id, vehicle_id, vehicle_type,
      origin_name, origin_lat, origin_lng, dest_name, dest_lat, dest_lng,
      departure_time, expires_at, total_seats, available_seats, luggage_capacity,
      accepts_parcel, parcel_capacity_kg, distance_km, estimated_duration_min,
      suggested_fare, commission_rate, fare_version, notes, status, created_at, updated_at
    ) VALUES (?, 'usr-driver-1', 'veh-1', 'car', 'लखनऊ (चारबाग)', 26.8318, 80.9191, 'बाराबंकी (स्टेशन रोड)', 26.9277, 81.1835, ?, ?, 3, 3, 'medium', 1, 20, ?, ?, ?, ?, ?, 'AC कार, समय पर प्रस्थान।', 'open', ?, ?)
  `).run('ride-lko-bbk', in2h, in4h, d1, estimateDurationMin(d1), f1.totalAmount, f1.commissionRate, f1.fareVersion, now, now);

  db.prepare(`
    INSERT INTO ride_stops (id, ride_id, stop_order, stop_name, lat, lng)
    VALUES
      ('stop-1', 'ride-lko-bbk', 1, 'चिनहट तिराहा', 26.8780, 81.0315),
      ('stop-2', 'ride-lko-bbk', 2, 'सफेदाबाद', 26.9061, 81.1230)
  `).run();

  // Ride 2: Lucknow (Alambagh) -> Kanpur via Unnao
  const d2 = estimateRoadDistanceKm(26.8130, 80.8965, 26.4499, 80.3319);
  const f2 = calculateRideFare({ distanceKm: d2, vehicleType: 'suv', seats: 1 });
  db.prepare(`
    INSERT INTO rides (
      id, driver_id, vehicle_id, vehicle_type,
      origin_name, origin_lat, origin_lng, dest_name, dest_lat, dest_lng,
      departure_time, expires_at, total_seats, available_seats, luggage_capacity,
      accepts_parcel, parcel_capacity_kg, distance_km, estimated_duration_min,
      suggested_fare, commission_rate, fare_version, notes, status, created_at, updated_at
    ) VALUES (?, 'usr-driver-2', 'veh-2', 'suv', 'लखनऊ (आलमबाग)', 26.8130, 80.8965, 'कानपुर (सेंट्रल)', 26.4499, 80.3319, ?, ?, 4, 4, 'large', 1, 30, ?, ?, ?, ?, ?, 'उन्नाव होकर सीधा हाईवे रूट।', 'open', ?, ?)
  `).run('ride-lko-knp', in4h, in6h, d2, estimateDurationMin(d2), f2.totalAmount, f2.commissionRate, f2.fareVersion, now, now);

  db.prepare(`
    INSERT INTO ride_stops (id, ride_id, stop_order, stop_name, lat, lng)
    VALUES
      ('stop-3', 'ride-lko-knp', 1, 'बंथरा', 26.7052, 80.8300),
      ('stop-4', 'ride-lko-knp', 2, 'उन्नाव बाईपास', 26.5393, 80.4878)
  `).run();

  // Sample open Parcel: Chinhat -> Barabanki
  const pd = estimateRoadDistanceKm(26.8780, 81.0315, 26.9277, 81.1835);
  const pf = calculateParcelFare({ distanceKm: pd, size: 'small', weightKg: 1.5, isFragile: false });
  db.prepare(`
    INSERT INTO parcels (
      id, sender_id, pickup_name, pickup_lat, pickup_lng,
      drop_name, drop_lat, drop_lng, receiver_name, receiver_phone,
      parcel_type, description, size, weight_kg, is_fragile, handling_notes,
      prohibited_confirmed, route_distance_km, detour_km, fare_breakdown_json, fare_version,
      total_amount, commission_amount, provider_earning, tax_amount, gateway_fee,
      pickup_otp, delivery_otp, status, payment_status, created_at, updated_at
    ) VALUES (?, 'usr-rider-1', 'चिनहट तिराहा, लखनऊ', 26.8780, 81.0315, 'बाराबंकी मुख्य बाजार', 26.9277, 81.1835, 'सुनील गुप्ता', '+919800001122', 'document', 'जरूरी ऑफिस दस्तावेज़ (सील लिफ़ाफ़ा)', 'small', 1.5, 0, 'सूखे स्थान पर रखें', 1, ?, 0, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'open', 'unpaid', ?, ?)
  `).run(
    'pcl-1',
    pd,
    JSON.stringify(pf),
    pf.fareVersion,
    pf.totalAmount,
    pf.commissionAmount,
    pf.providerEarning,
    pf.taxAmount,
    pf.gatewayFee,
    generateOtp(4),
    generateOtp(4),
    now,
    now
  );

  console.log('✅ Seeded sample users, verified vehicles, 2 rides, and 1 parcel request.');
  console.log('   Demo accounts: +919876543210 (Driver), +919876543212 (Rider/Sender), +919000000001 (Admin)');
}

if (require.main === module) {
  seedSampleData();
}

module.exports = { seedSampleData };
