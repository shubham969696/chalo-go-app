'use strict';

const crypto = require('node:crypto');
const { requireAuth, HttpError } = require('../utils/http');

function generatePartnerId() {
  const num = Math.floor(1000 + Math.random() * 9000);
  return `CG-DRV-${num}`;
}

function generateReferralCode(name, userId) {
  const prefix = String(name || 'CG')
    .replace(/[^a-zA-Z]/g, '')
    .slice(0, 4)
    .toUpperCase() || 'CHAL';
  const suffix = String(userId || crypto.randomUUID()).replace(/-/g, '').slice(0, 4).toUpperCase();
  return `${prefix}${suffix}`;
}

function ensureDriverProfile(db, user) {
  let row = db.prepare('SELECT * FROM driver_profiles WHERE user_id = ?').get(user.id);
  if (!row) {
    const now = new Date().toISOString();
    const partnerId = generatePartnerId();
    const refCode = generateReferralCode(user.name, user.id);
    db.prepare(`
      INSERT INTO driver_profiles (
        user_id, partner_id, dob, gender, city, referral_code,
        is_online, verification_status, joined_at, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, 0, 'pending', ?, ?)
    `).run(user.id, partnerId, user.dob || null, user.gender || null, user.city || null, refCode, now, now);
    row = db.prepare('SELECT * FROM driver_profiles WHERE user_id = ?').get(user.id);
  }
  return row;
}

function serializeService(s) {
  let tiers = [];
  try { tiers = JSON.parse(s.tier_options_json || '[]'); } catch (_) {}
  return {
    id: s.id,
    name: s.name,
    subtitle: s.subtitle || '',
    icon: s.icon || 'car',
    tiers: Array.isArray(tiers) ? tiers : [],
    isActive: Boolean(s.is_active),
    sortOrder: s.sort_order || 0,
  };
}

function serializeDriverProfile(p, user) {
  return {
    userId: p.user_id,
    partnerId: p.partner_id,
    name: user?.name || '',
    phone: user?.phone || '',
    photoUrl: user?.photo_url || null,
    ratingAvg: user?.rating_avg ?? 5.0,
    ratingCount: user?.rating_count ?? 0,
    dob: p.dob || '',
    gender: p.gender || '',
    city: p.city || '',
    referralCode: p.referral_code || '',
    referredBy: p.referred_by || '',
    isOnline: Boolean(p.is_online),
    verificationStatus: p.verification_status || 'pending',
    reviewerNote: p.reviewer_note || '',
    serviceType: p.service_type || '',
    vehicleTier: p.vehicle_tier || '',
    numberPlate: p.number_plate || '',
    vehicleName: p.vehicle_name || '',
    vehicleImage: p.vehicle_image || null,
    lastLat: p.last_lat,
    lastLng: p.last_lng,
    joinedAt: p.joined_at,
    updatedAt: p.updated_at,
  };
}

async function handlePartnerRoutes({ db, method, pathname, req, body, url }) {
  // GET /api/services — Public list of Admin-managed services (Bike, Car, Auto, E-Rickshaw, Women Bike, Parcel)
  if (method === 'GET' && pathname === '/api/services') {
    const rows = db.prepare('SELECT * FROM services WHERE is_active = 1 ORDER BY sort_order ASC, name ASC').all();
    return { status: 200, payload: { ok: true, services: rows.map(serializeService) } };
  }

  // GET /api/zones — Public list of active operational zones / service areas
  if (method === 'GET' && pathname === '/api/zones') {
    const zones = db.prepare('SELECT * FROM service_areas WHERE is_active = 1 ORDER BY name ASC').all();
    return { status: 200, payload: { ok: true, zones } };
  }

  // POST /api/coupons/apply — Real backend coupon validation & discount calculation
  if (method === 'POST' && pathname === '/api/coupons/apply') {
    const code = String(body.code || '').trim().toUpperCase();
    const fareAmount = Number(body.fareAmount || 0);
    if (!code) throw new HttpError(400, 'कृपया कूपन कोड डालें।', 'missing_code');
    const c = db.prepare('SELECT * FROM coupons WHERE UPPER(code) = ? AND is_active = 1').get(code);
    if (!c) throw new HttpError(404, 'यह कूपन कोड अमान्य है या बंद हो चुका है।', 'invalid_coupon');
    if (c.expires_at && new Date(c.expires_at).getTime() < Date.now()) {
      throw new HttpError(410, 'इस कूपन की समय सीमा समाप्त हो चुकी है।', 'coupon_expired');
    }
    if (fareAmount < Number(c.min_fare || 0)) {
      throw new HttpError(400, `यह कूपन ₹${c.min_fare} या उससे अधिक किराये पर लागू होगा।`, 'min_fare_not_met');
    }
    const rawDiscount = c.discount_type === 'flat'
      ? Number(c.discount_value)
      : (fareAmount * Number(c.discount_value)) / 100;
    const discount = Math.min(fareAmount, Math.min(Number(c.max_discount || 100), Math.round(rawDiscount)));
    return {
      status: 200,
      payload: {
        ok: true,
        code: c.code,
        title: c.title || '',
        discount,
        finalAmount: Math.max(0, Math.round(fareAmount - discount)),
      },
    };
  }

  // POST /api/referrals/validate — Validate a referral code
  if (method === 'POST' && pathname === '/api/referrals/validate') {
    const code = String(body.code || '').trim().toUpperCase();
    if (!code || code.length < 4) {
      return { status: 200, payload: { ok: true, valid: false, message: 'अमान्य रेफरल कोड।' } };
    }
    const owner = db.prepare(`
      SELECT name FROM users WHERE UPPER(referral_code) = ?
      UNION
      SELECT u.name FROM driver_profiles dp JOIN users u ON u.id = dp.user_id WHERE UPPER(dp.referral_code) = ?
      LIMIT 1
    `).get(code, code);
    if (!owner) {
      return { status: 200, payload: { ok: true, valid: false, message: 'यह रेफरल कोड मौजूद नहीं है।' } };
    }
    return { status: 200, payload: { ok: true, valid: true, referrerName: owner.name || 'ChaloGo साथी' } };
  }

  // POST /api/customer/profile — Save Customer Profile Setup (Name, DOB, Gender, Receive Updates, Referral Code)
  if (method === 'POST' && pathname === '/api/customer/profile') {
    const user = requireAuth(db, req);
    const now = new Date().toISOString();
    const name = String(body.name || user.name || '').trim();
    const dob = String(body.dob || '').trim();
    const gender = String(body.gender || '').trim();
    const receiveUpdates = body.receiveUpdates ? 1 : 0;
    const referredBy = String(body.referralCode || '').trim().toUpperCase() || null;
    const myRef = user.referral_code || generateReferralCode(name, user.id);

    db.prepare(`
      UPDATE users
      SET name = ?, dob = ?, gender = ?, receive_updates = ?, referral_code = ?, referred_by = ?, updated_at = ?
      WHERE id = ?
    `).run(name || null, dob || null, gender || null, receiveUpdates, myRef, referredBy, now, user.id);

    const updated = db.prepare('SELECT * FROM users WHERE id = ?').get(user.id);
    return {
      status: 200,
      payload: {
        ok: true,
        user: {
          id: updated.id,
          phone: updated.phone,
          name: updated.name,
          email: updated.email,
          dob: updated.dob,
          gender: updated.gender,
          photoUrl: updated.photo_url,
          referralCode: updated.referral_code,
          receiveUpdates: Boolean(updated.receive_updates),
        },
      },
    };
  }

  // GET /api/driver/profile
  if (method === 'GET' && pathname === '/api/driver/profile') {
    const user = requireAuth(db, req);
    const profile = ensureDriverProfile(db, user);
    return { status: 200, payload: { ok: true, profile: serializeDriverProfile(profile, user) } };
  }

  // POST /api/driver/profile — Driver Profile Setup (Name, DOB, Phone, Gender, City, Selfie, Referral Code)
  if (method === 'POST' && pathname === '/api/driver/profile') {
    const user = requireAuth(db, req);
    const profile = ensureDriverProfile(db, user);
    const now = new Date().toISOString();

    const name = String(body.name || user.name || '').trim();
    const dob = String(body.dob || profile.dob || '').trim();
    const gender = String(body.gender || profile.gender || '').trim();
    const city = String(body.city || profile.city || '').trim();
    const referredBy = String(body.referralCode || profile.referred_by || '').trim().toUpperCase() || null;
    const photoUrl = body.photoUrl ? String(body.photoUrl).trim() : user.photo_url;

    db.prepare(`
      UPDATE users SET name = ?, dob = ?, gender = ?, city = ?, photo_url = ?, updated_at = ?
      WHERE id = ?
    `).run(name || null, dob || null, gender || null, city || null, photoUrl || null, now, user.id);

    db.prepare(`
      UPDATE driver_profiles SET dob = ?, gender = ?, city = ?, referred_by = ?, updated_at = ?
      WHERE user_id = ?
    `).run(dob || null, gender || null, city || null, referredBy, now, user.id);

    // Ensure role flags include driver
    const roles = new Set(String(user.role_flags || 'rider,sender').split(',').filter(Boolean));
    roles.add('driver');
    db.prepare('UPDATE users SET role_flags = ? WHERE id = ?').run([...roles].join(','), user.id);

    const updatedUser = db.prepare('SELECT * FROM users WHERE id = ?').get(user.id);
    const updatedProfile = db.prepare('SELECT * FROM driver_profiles WHERE user_id = ?').get(user.id);
    return { status: 200, payload: { ok: true, profile: serializeDriverProfile(updatedProfile, updatedUser) } };
  }

  // POST /api/driver/vehicle — Driver Vehicle Setup & Submit for Admin Review
  if (method === 'POST' && pathname === '/api/driver/vehicle') {
    const user = requireAuth(db, req);
    ensureDriverProfile(db, user);
    const now = new Date().toISOString();
    const serviceType = String(body.serviceType || '').trim();
    const vehicleTier = String(body.vehicleTier || '').trim();
    const numberPlate = String(body.numberPlate || '').trim().toUpperCase();
    const vehicleName = String(body.vehicleName || '').trim();
    const vehicleImage = body.vehicleImage ? String(body.vehicleImage).trim() : null;

    if (!serviceType || !numberPlate || !vehicleName) {
      throw new HttpError(400, 'कृपया सर्विस, नंबर प्लेट और गाड़ी का नाम सभी भरें।', 'missing_fields');
    }

    db.prepare(`
      UPDATE driver_profiles
      SET service_type = ?, vehicle_tier = ?, number_plate = ?, vehicle_name = ?,
          vehicle_image = COALESCE(?, vehicle_image),
          verification_status = 'under_review',
          updated_at = ?
      WHERE user_id = ?
    `).run(serviceType, vehicleTier || serviceType, numberPlate, vehicleName, vehicleImage, now, user.id);

    // Also save vehicle document record so Admin Document Review shows it seamlessly
    if (vehicleImage) {
      db.prepare(`
        INSERT INTO documents (id, user_id, doc_type, doc_number_masked, file_ref, status, created_at)
        VALUES (?, ?, 'vehicle_photo', ?, ?, 'pending', ?)
      `).run(crypto.randomUUID(), user.id, numberPlate, vehicleImage, now);
    }

    const updated = db.prepare('SELECT * FROM driver_profiles WHERE user_id = ?').get(user.id);
    return { status: 200, payload: { ok: true, profile: serializeDriverProfile(updated, user) } };
  }

  // POST /api/driver/online — Toggle Online / Offline + live GPS coords
  if (method === 'POST' && pathname === '/api/driver/online') {
    const user = requireAuth(db, req);
    ensureDriverProfile(db, user);
    const isOnline = body.isOnline ? 1 : 0;
    const lat = Number.isFinite(Number(body.lat)) ? Number(body.lat) : null;
    const lng = Number.isFinite(Number(body.lng)) ? Number(body.lng) : null;
    const now = new Date().toISOString();

    db.prepare(`
      UPDATE driver_profiles
      SET is_online = ?, last_lat = COALESCE(?, last_lat), last_lng = COALESCE(?, last_lng), updated_at = ?
      WHERE user_id = ?
    `).run(isOnline, lat, lng, now, user.id);

    return { status: 200, payload: { ok: true, isOnline: Boolean(isOnline) } };
  }

  // GET /api/driver/dashboard — Real earnings, today's rides, cancelled, distance, docs status, active ride, open requests
  if (method === 'GET' && pathname === '/api/driver/dashboard') {
    const user = requireAuth(db, req);
    const profile = ensureDriverProfile(db, user);
    const todayPrefix = new Date().toISOString().slice(0, 10);

    const totalEarnings = db.prepare(`
      SELECT COALESCE(SUM(provider_earning), 0) AS s FROM ride_bookings
      WHERE driver_id = ? AND status = 'completed'
    `).get(user.id).s;

    const todayRides = db.prepare(`
      SELECT COUNT(*) AS c FROM ride_bookings
      WHERE driver_id = ? AND status = 'completed' AND created_at LIKE ?
    `).get(user.id, `${todayPrefix}%`).c;

    const todayCancelled = db.prepare(`
      SELECT COUNT(*) AS c FROM ride_bookings
      WHERE driver_id = ? AND status = 'cancelled' AND created_at LIKE ?
    `).get(user.id, `${todayPrefix}%`).c;

    const todayDistance = db.prepare(`
      SELECT COALESCE(SUM(route_distance_km), 0) AS s FROM ride_bookings
      WHERE driver_id = ? AND status = 'completed' AND created_at LIKE ?
    `).get(user.id, `${todayPrefix}%`).s;

    const totalCompleted = db.prepare(`
      SELECT COUNT(*) AS c FROM ride_bookings WHERE driver_id = ? AND status = 'completed'
    `).get(user.id).c;

    const docs = db.prepare(`
      SELECT id, doc_type AS docType, doc_number_masked AS docNumber, status, reviewer_note AS reviewerNote, created_at AS createdAt
      FROM documents WHERE user_id = ? ORDER BY created_at DESC
    `).all(user.id);

    const docMap = {};
    for (const d of docs) {
      if (!docMap[d.docType]) docMap[d.docType] = d;
    }

    const activeRide = db.prepare(`
      SELECT id, pickup_name AS pickupName, drop_name AS dropName, total_amount AS totalAmount, status, created_at AS createdAt
      FROM ride_bookings
      WHERE driver_id = ? AND status IN ('accepted', 'payment_pending', 'confirmed', 'in_progress')
      ORDER BY updated_at DESC LIMIT 1
    `).get(user.id) || null;

    const openRequests = db.prepare(`
      SELECT rr.id, rr.pickup_name AS pickupName, rr.drop_name AS dropName, rr.vehicle_type AS vehicleType,
             rr.distance_km AS distanceKm, rr.total_amount AS totalAmount, rr.created_at AS createdAt,
             u.name AS riderName
      FROM ride_requests rr
      JOIN users u ON u.id = rr.rider_id
      WHERE rr.status = 'open' AND rr.rider_id != ?
      ORDER BY rr.created_at DESC LIMIT 15
    `).all(user.id);

    return {
      status: 200,
      payload: {
        ok: true,
        profile: serializeDriverProfile(profile, user),
        metrics: {
          totalEarnings: Number(totalEarnings || 0),
          todayRides: Number(todayRides || 0),
          todayCancelled: Number(todayCancelled || 0),
          todayDistanceKm: Number((todayDistance || 0).toFixed(1)),
          totalCompleted: Number(totalCompleted || 0),
          ratingAvg: user.rating_avg ?? 5.0,
          ratingCount: user.rating_count ?? 0,
        },
        documents: docMap,
        activeRide,
        openRequests,
      },
    };
  }

  // GET /api/drivers/nearby — Online verified drivers shown as Car/Bike pins on Customer Home Map!
  if (method === 'GET' && pathname === '/api/drivers/nearby') {
    const rows = db.prepare(`
      SELECT dp.user_id, dp.service_type, dp.vehicle_tier, dp.last_lat, dp.last_lng, u.name
      FROM driver_profiles dp
      JOIN users u ON u.id = dp.user_id
      WHERE dp.is_online = 1 AND dp.last_lat IS NOT NULL AND dp.last_lng IS NOT NULL
      LIMIT 30
    `).all();
    return {
      status: 200,
      payload: {
        ok: true,
        drivers: rows.map((r) => ({
          id: r.user_id,
          name: r.name || 'ChaloGo Partner',
          serviceType: r.service_type || 'car',
          vehicleTier: r.vehicle_tier || 'car',
          lat: r.last_lat,
          lng: r.last_lng,
        })),
      },
    };
  }

  // GET /api/driver/earnings — Detailed breakdown: Online vs Cash vs Commission vs Net
  if (method === 'GET' && pathname === '/api/driver/earnings') {
    const user = requireAuth(db, req);
    const rows = db.prepare(`
      SELECT id, total_amount, commission_amount, provider_earning, payment_status, status, created_at
      FROM ride_bookings
      WHERE driver_id = ? AND status = 'completed'
      ORDER BY created_at DESC
    `).all(user.id);

    let onlineEarned = 0;
    let cashEarned = 0;
    let totalCommission = 0;
    let netEarnings = 0;

    for (const r of rows) {
      const earn = Number(r.provider_earning || 0);
      const comm = Number(r.commission_amount || 0);
      netEarnings += earn;
      totalCommission += comm;
      if (r.payment_status === 'paid') {
        onlineEarned += earn;
      } else {
        cashEarned += earn;
      }
    }

    const referredCount = db.prepare(`
      SELECT COUNT(*) AS c FROM users WHERE UPPER(referred_by) IN (
        SELECT UPPER(referral_code) FROM users WHERE id = ? AND referral_code IS NOT NULL
        UNION
        SELECT UPPER(referral_code) FROM driver_profiles WHERE user_id = ? AND referral_code IS NOT NULL
      )
    `).get(user.id, user.id).c;

    return {
      status: 200,
      payload: {
        ok: true,
        earnings: {
          onlineEarned: Number(onlineEarned.toFixed(2)),
          cashEarned: Number(cashEarned.toFixed(2)),
          totalCommission: Number(totalCommission.toFixed(2)),
          netEarnings: Number(netEarnings.toFixed(2)),
          completedCount: rows.length,
          referredCount: Number(referredCount || 0),
        },
      },
    };
  }

  // GET /api/driver/payment-history — Real ride/parcel payment transactions
  if (method === 'GET' && pathname === '/api/driver/payment-history') {
    const user = requireAuth(db, req);
    const rides = db.prepare(`
      SELECT id, pickup_name AS pickupName, drop_name AS dropName,
             total_amount AS totalAmount, commission_amount AS commissionAmount,
             provider_earning AS providerEarning, payment_status AS paymentStatus,
             status, created_at AS createdAt
      FROM ride_bookings
      WHERE driver_id = ?
      ORDER BY created_at DESC LIMIT 60
    `).all(user.id);
    return { status: 200, payload: { ok: true, history: rides } };
  }

  // POST /api/profile/request-change — Queues profile edit for Admin approval!
  if (method === 'POST' && pathname === '/api/profile/request-change') {
    const user = requireAuth(db, req);
    const id = crypto.randomUUID();
    const now = new Date().toISOString();
    db.prepare(`
      INSERT INTO profile_change_requests (id, user_id, requested_name, requested_phone, requested_city, requested_photo, status, created_at)
      VALUES (?, ?, ?, ?, ?, ?, 'pending', ?)
    `).run(
      id,
      user.id,
      body.name ? String(body.name).trim() : null,
      body.phone ? String(body.phone).trim() : null,
      body.city ? String(body.city).trim() : null,
      body.photoUrl ? String(body.photoUrl).trim() : null,
      now
    );
    return {
      status: 201,
      payload: {
        ok: true,
        id,
        status: 'pending',
        message: 'प्रोफ़ाइल बदलाव अनुरोध Admin स्वीकृति के लिए भेज दिया गया है।',
      },
    };
  }

  // GET /api/driver/withdrawals
  if (method === 'GET' && pathname === '/api/driver/withdrawals') {
    const user = requireAuth(db, req);
    const items = db.prepare(`
      SELECT id, amount, status, note, created_at AS createdAt
      FROM withdrawal_requests WHERE driver_id = ? ORDER BY created_at DESC LIMIT 30
    `).all(user.id);
    return { status: 200, payload: { ok: true, withdrawals: items } };
  }

  // POST /api/driver/withdrawals
  if (method === 'POST' && pathname === '/api/driver/withdrawals') {
    const user = requireAuth(db, req);
    const amount = Number(body.amount);
    if (!Number.isFinite(amount) || amount < 50) {
      throw new HttpError(400, 'न्यूनतम निकासी राशि ₹50 है।', 'invalid_amount');
    }
    const id = crypto.randomUUID();
    const now = new Date().toISOString();
    db.prepare(`
      INSERT INTO withdrawal_requests (id, driver_id, amount, status, note, created_at, updated_at)
      VALUES (?, ?, ?, 'pending', ?, ?, ?)
    `).run(id, user.id, amount, String(body.note || '').trim() || null, now, now);
    return { status: 201, payload: { ok: true, id, amount, status: 'pending' } };
  }

  return null;
}

module.exports = { handlePartnerRoutes };
