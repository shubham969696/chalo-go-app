'use strict';

const crypto = require('node:crypto');
const config = require('../config');
const { runTransaction, writeAudit } = require('../db');
const {
  estimateRoadDistanceKm,
  estimateDurationMin,
  evaluateRouteMatch,
} = require('../utils/geo');
const { calculateRideFare } = require('../utils/fare');
const { HttpError, requireAuth, generateOtp, publicUserSnippet } = require('../utils/http');
const { createNotification } = require('./notifications');
const { addSystemWelcomeMessage } = require('./chat');

function loadRideWithExtras(db, rideRow) {
  if (!rideRow) return null;
  const driver = db.prepare('SELECT * FROM users WHERE id = ?').get(rideRow.driver_id);
  const vehicle = rideRow.vehicle_id
    ? db.prepare('SELECT * FROM vehicles WHERE id = ?').get(rideRow.vehicle_id)
    : null;
  const stops = db.prepare('SELECT * FROM ride_stops WHERE ride_id = ? ORDER BY stop_order ASC').all(rideRow.id);
  const driverVerified = db.prepare(`
    SELECT COUNT(*) AS c FROM documents
    WHERE user_id = ? AND doc_type IN ('identity', 'driving_license') AND status = 'verified'
  `).get(rideRow.driver_id).c > 0;

  return {
    id: rideRow.id,
    driver: { ...publicUserSnippet(driver), isVerified: driverVerified },
    vehicle: vehicle
      ? {
          id: vehicle.id,
          vehicleType: vehicle.vehicle_type,
          brandModel: vehicle.brand_model,
          registrationNumber: vehicle.registration_number,
          color: vehicle.color,
          docStatus: vehicle.doc_status,
        }
      : { vehicleType: rideRow.vehicle_type, brandModel: rideRow.vehicle_type.toUpperCase() },
    originName: rideRow.origin_name,
    originLat: rideRow.origin_lat,
    originLng: rideRow.origin_lng,
    destName: rideRow.dest_name,
    destLat: rideRow.dest_lat,
    destLng: rideRow.dest_lng,
    stops: stops.map((s) => ({
      order: s.stop_order,
      name: s.stop_name,
      lat: s.lat,
      lng: s.lng,
      estimatedTime: s.estimated_time,
    })),
    departureTime: rideRow.departure_time,
    returnTime: rideRow.return_time,
    expiresAt: rideRow.expires_at,
    totalSeats: rideRow.total_seats,
    availableSeats: rideRow.available_seats,
    luggageCapacity: rideRow.luggage_capacity,
    acceptsParcel: Boolean(rideRow.accepts_parcel),
    parcelCapacityKg: rideRow.parcel_capacity_kg,
    distanceKm: rideRow.distance_km,
    estimatedDurationMin: rideRow.estimated_duration_min,
    suggestedFare: rideRow.suggested_fare,
    commissionRate: rideRow.commission_rate,
    fareVersion: rideRow.fare_version,
    notes: rideRow.notes,
    status: rideRow.status,
    createdAt: rideRow.created_at,
  };
}

function hydrateBooking(db, row, includeOtp = false) {
  const ride = db.prepare('SELECT * FROM rides WHERE id = ?').get(row.ride_id);
  const rider = db.prepare('SELECT * FROM users WHERE id = ?').get(row.rider_id);
  const driver = db.prepare('SELECT * FROM users WHERE id = ?').get(row.driver_id);
  return {
    id: row.id,
    rideId: row.ride_id,
    rider: publicUserSnippet(rider, { includePhone: true }),
    driver: publicUserSnippet(driver, { includePhone: true }),
    vehicleType: ride ? ride.vehicle_type : null,
    departureTime: ride ? ride.departure_time : null,
    pickupName: row.pickup_name,
    pickupLat: row.pickup_lat,
    pickupLng: row.pickup_lng,
    dropName: row.drop_name,
    dropLat: row.drop_lat,
    dropLng: row.drop_lng,
    seatsRequested: row.seats_requested,
    routeDistanceKm: row.route_distance_km,
    detourKm: row.detour_km,
    detourMin: row.detour_min,
    matchScore: row.match_score,
    fareBreakdown: JSON.parse(row.fare_breakdown_json),
    fareVersion: row.fare_version,
    totalAmount: row.total_amount,
    commissionAmount: row.commission_amount,
    providerEarning: row.provider_earning,
    taxAmount: row.tax_amount,
    gatewayFee: row.gateway_fee,
    status: row.status,
    paymentStatus: row.payment_status,
    startOtp: includeOtp ? row.start_otp : undefined,
    cancelledBy: row.cancelled_by,
    cancelReason: row.cancel_reason,
    startedAt: row.started_at,
    completedAt: row.completed_at,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

async function handleRideRoutes({ db, method, pathname, req, body, url }) {
  // ---------- OPEN PASSENGER RIDE REQUESTS (Broadcast to ALL users — NO auto-assign!) ----------
  // POST /api/ride-requests
  if (method === 'POST' && pathname === '/api/ride-requests') {
    const user = requireAuth(db, req);
    const pickupLat = Number(body.pickupLat);
    const pickupLng = Number(body.pickupLng);
    const dropLat = Number(body.dropLat);
    const dropLng = Number(body.dropLng);
    const pickupName = String(body.pickupName || '').trim();
    const dropName = String(body.dropName || '').trim();
    const vehicleType = String(body.vehicleType || 'car').trim();
    const seats = Math.max(1, Math.min(8, Number(body.seats || 1)));
    const paymentMethod = ['cash', 'upi', 'qr', 'wallet', 'razorpay'].includes(body.paymentMethod)
      ? body.paymentMethod
      : 'cash';

    if (!pickupName || !dropName || !Number.isFinite(pickupLat) || !Number.isFinite(dropLat)) {
      throw new HttpError(400, 'कृपया सही पिकअप और गंतव्य स्थान चुनें।', 'invalid_locations');
    }

    const distanceKm = Number.isFinite(Number(body.distanceKm)) && Number(body.distanceKm) > 0
      ? Number(body.distanceKm)
      : estimateRoadDistanceKm(pickupLat, pickupLng, dropLat, dropLng);

    const fare = calculateRideFare({
      distanceKm,
      detourKm: 0,
      vehicleType,
      seats,
    });

    const id = crypto.randomUUID();
    const now = new Date().toISOString();
    const riderName = user.name || 'ChaloGo यात्री';

    runTransaction(db, () => {
      db.prepare(`
        INSERT INTO ride_requests (
          id, rider_id, pickup_name, pickup_lat, pickup_lng,
          drop_name, drop_lat, drop_lng,
          vehicle_type, seats, distance_km, total_amount,
          fare_breakdown_json, payment_method, status, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'open', ?, ?)
      `).run(
        id, user.id, pickupName, pickupLat, pickupLng,
        dropName, dropLat, dropLng,
        vehicleType, seats, distanceKm, fare.totalAmount,
        JSON.stringify(fare), paymentMethod, now, now
      );

      // Broadcast to EVERY ChaloGo user so anyone who can drop them can accept!
      createNotification(db, {
        userId: '*',
        type: 'open_ride_request',
        title: `🚕 ${riderName} को राइड चाहिए!`,
        body: `${pickupName} → ${dropName} · ${vehicleType.toUpperCase()} · ₹${Math.round(fare.totalAmount)} — क्या आप छोड़ सकते हैं?`,
        data: {
          rideRequestId: id,
          riderId: user.id,
          riderName,
          pickupName,
          dropName,
          vehicleType,
          seats,
          distanceKm,
          totalAmount: fare.totalAmount,
        },
      });
    });

    return {
      status: 201,
      payload: {
        ok: true,
        request: {
          id,
          riderId: user.id,
          riderName,
          pickupName,
          pickupLat,
          pickupLng,
          dropName,
          dropLat,
          dropLng,
          vehicleType,
          seats,
          distanceKm,
          totalAmount: fare.totalAmount,
          fareBreakdown: fare,
          paymentMethod,
          status: 'open',
          createdAt: now,
        },
      },
    };
  }

  // GET /api/ride-requests/open — List all open passenger ride requests
  if (method === 'GET' && pathname === '/api/ride-requests/open') {
    requireAuth(db, req);
    const rows = db.prepare(`
      SELECT rr.*, u.name AS rider_name, u.phone AS rider_phone
      FROM ride_requests rr
      JOIN users u ON u.id = rr.rider_id
      WHERE rr.status = 'open'
      ORDER BY rr.created_at DESC
      LIMIT 40
    `).all();
    return {
      status: 200,
      payload: {
        ok: true,
        requests: rows.map((r) => ({
          id: r.id,
          riderId: r.rider_id,
          riderName: r.rider_name || 'ChaloGo यात्री',
          pickupName: r.pickup_name,
          pickupLat: r.pickup_lat,
          pickupLng: r.pickup_lng,
          dropName: r.drop_name,
          dropLat: r.drop_lat,
          dropLng: r.drop_lng,
          vehicleType: r.vehicle_type,
          seats: r.seats,
          distanceKm: r.distance_km,
          totalAmount: r.total_amount,
          paymentMethod: r.payment_method,
          status: r.status,
          createdAt: r.created_at,
        })),
      },
    };
  }

  // GET /api/ride-requests/:id
  const rrDetailMatch = pathname.match(/^\/api\/ride-requests\/([^/]+)$/);
  if (method === 'GET' && rrDetailMatch && rrDetailMatch[1] !== 'open') {
    requireAuth(db, req);
    const r = db.prepare(`
      SELECT rr.*, u.name AS rider_name
      FROM ride_requests rr
      JOIN users u ON u.id = rr.rider_id
      WHERE rr.id = ?
    `).get(rrDetailMatch[1]);
    if (!r) throw new HttpError(404, 'राइड अनुरोध नहीं मिला।', 'request_not_found');
    return {
      status: 200,
      payload: {
        ok: true,
        request: {
          id: r.id,
          riderId: r.rider_id,
          riderName: r.rider_name || 'ChaloGo यात्री',
          pickupName: r.pickup_name,
          pickupLat: r.pickup_lat,
          pickupLng: r.pickup_lng,
          dropName: r.drop_name,
          dropLat: r.drop_lat,
          dropLng: r.drop_lng,
          vehicleType: r.vehicle_type,
          seats: r.seats,
          distanceKm: r.distance_km,
          totalAmount: r.total_amount,
          paymentMethod: r.payment_method,
          status: r.status,
          createdBookingId: r.created_booking_id,
          createdAt: r.created_at,
        },
      },
    };
  }

  // POST /api/ride-requests/:id/accept — ANY user accepts & claims the ride atomically!
  const rrAcceptMatch = pathname.match(/^\/api\/ride-requests\/([^/]+)\/accept$/);
  if (method === 'POST' && rrAcceptMatch) {
    const user = requireAuth(db, req);
    const reqId = rrAcceptMatch[1];

    const result = runTransaction(db, () => {
      const rr = db.prepare('SELECT * FROM ride_requests WHERE id = ?').get(reqId);
      if (!rr) throw new HttpError(404, 'राइड अनुरोध नहीं मिला।', 'request_not_found');
      if (rr.rider_id === user.id) {
        throw new HttpError(400, 'आप अपना ही राइड अनुरोध स्वीकार नहीं कर सकते।', 'cannot_accept_own');
      }
      if (rr.status !== 'open') {
        throw new HttpError(409, 'यह राइड किसी अन्य साथी ने पहले ही स्वीकार कर ली है।', 'already_accepted');
      }

      const now = new Date().toISOString();
      const rideId = crypto.randomUUID();
      const bookingId = crypto.randomUUID();
      const startOtp = generateOtp(4);
      const fare = JSON.parse(rr.fare_breakdown_json);
      const riderRow = db.prepare('SELECT name FROM users WHERE id = ?').get(rr.rider_id);
      const driverName = user.name || 'ChaloGo साथी';
      const riderName = riderRow?.name || 'यात्री';

      // Create matching ride row owned by the acceptor
      db.prepare(`
        INSERT INTO rides (
          id, driver_id, vehicle_type, origin_name, origin_lat, origin_lng,
          dest_name, dest_lat, dest_lng, departure_time, expires_at,
          total_seats, available_seats, distance_km, estimated_duration_min,
          suggested_fare, commission_rate, fare_version, status, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?, ?, ?, 'in_progress', ?, ?)
      `).run(
        rideId, user.id, rr.vehicle_type, rr.pickup_name, rr.pickup_lat, rr.pickup_lng,
        rr.drop_name, rr.drop_lat, rr.drop_lng, now, new Date(Date.now() + 6 * 3600 * 1000).toISOString(),
        rr.seats, rr.distance_km, estimateDurationMin(rr.distance_km),
        rr.total_amount, fare.commissionRate ?? config.fare.commissionRate, fare.fareVersion || config.fare.version,
        now, now
      );

      // Create accepted booking between customer (Anu) and acceptor
      db.prepare(`
        INSERT INTO ride_bookings (
          id, ride_id, rider_id, driver_id,
          pickup_name, pickup_lat, pickup_lng,
          drop_name, drop_lat, drop_lng,
          seats_requested, route_distance_km, detour_km, detour_min, match_score,
          fare_breakdown_json, fare_version,
          total_amount, commission_amount, provider_earning, tax_amount, gateway_fee,
          start_otp, status, payment_status, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, 0, 100, ?, ?, ?, ?, ?, ?, ?, ?, 'accepted', 'unpaid', ?, ?)
      `).run(
        bookingId, rideId, rr.rider_id, user.id,
        rr.pickup_name, rr.pickup_lat, rr.pickup_lng,
        rr.drop_name, rr.drop_lat, rr.drop_lng,
        rr.seats, rr.distance_km,
        rr.fare_breakdown_json, fare.fareVersion || config.fare.version,
        fare.totalAmount, fare.commissionAmount, fare.providerEarning, fare.taxAmount || 0, fare.gatewayFee || 0,
        startOtp, now, now
      );

      db.prepare(`
        UPDATE ride_requests
        SET status = 'accepted', accepted_by = ?, created_ride_id = ?, created_booking_id = ?, updated_at = ?
        WHERE id = ?
      `).run(user.id, rideId, bookingId, now, reqId);

      // Welcome chat message so both can chat & call immediately
      addSystemWelcomeMessage(db, {
        bookingType: 'ride',
        bookingId,
        message: `नमस्ते ${riderName} जी! 🎉 आपकी राइड (${rr.pickup_name} → ${rr.drop_name}) ${driverName} ने स्वीकार कर ली है। आप दोनों यहाँ सीधे चैट या कॉल कर सकते हैं। सुरक्षित यात्रा! 🚗`,
      });

      // Horn notification back to customer (Anu)!
      createNotification(db, {
        userId: rr.rider_id,
        type: 'ride_accepted',
        title: `आपकी राइड स्वीकार हो गई! 🎉`,
        body: `${driverName} आपको लेने आ रहे हैं · Start OTP: ${startOtp}`,
        data: { bookingId, rideId, driverName, startOtp },
      });

      return hydrateBooking(db, db.prepare('SELECT * FROM ride_bookings WHERE id = ?').get(bookingId), true);
    });

    return { status: 200, payload: { ok: true, booking: result } };
  }

  // POST /api/ride-requests/:id/cancel
  const rrCancelMatch = pathname.match(/^\/api\/ride-requests\/([^/]+)\/cancel$/);
  if (method === 'POST' && rrCancelMatch) {
    const user = requireAuth(db, req);
    const reqId = rrCancelMatch[1];
    const rr = db.prepare('SELECT * FROM ride_requests WHERE id = ?').get(reqId);
    if (!rr) throw new HttpError(404, 'राइड अनुरोध नहीं मिला।', 'request_not_found');
    if (rr.rider_id !== user.id) throw new HttpError(403, 'केवल यात्री ही रद्द कर सकता है।', 'forbidden');
    db.prepare("UPDATE ride_requests SET status = 'cancelled', updated_at = ? WHERE id = ?").run(new Date().toISOString(), reqId);
    return { status: 200, payload: { ok: true, status: 'cancelled' } };
  }

  // POST /api/rides — Offer Ride (Driver posts journey)
  if (method === 'POST' && pathname === '/api/rides') {
    const user = requireAuth(db, req);

    // Rule: A user cannot post a second ride until their active offered ride is completed or cancelled
    const existingActive = db.prepare(`
      SELECT id, origin_name, dest_name, status
      FROM rides
      WHERE driver_id = ? AND status IN ('open', 'full', 'in_progress')
      LIMIT 1
    `).get(user.id);
    if (existingActive) {
      throw new HttpError(
        409,
        `आपकी एक राइड (${existingActive.origin_name} → ${existingActive.dest_name}) पहले से सक्रिय है। नई राइड पोस्ट करने से पहले पुरानी राइड पूरी या रद्द करें।`,
        'active_ride_exists'
      );
    }

    const originLat = Number(body.originLat);
    const originLng = Number(body.originLng);
    const destLat = Number(body.destLat);
    const destLng = Number(body.destLng);
    if (![originLat, originLng, destLat, destLng].every(Number.isFinite)) {
      throw new HttpError(400, 'सही पिकअप और गंतव्य लोकेशन चुनें।', 'invalid_coordinates');
    }
    const originName = String(body.originName || '').trim();
    const destName = String(body.destName || '').trim();
    if (!originName || !destName) {
      throw new HttpError(400, 'प्रस्थान और गंतव्य का नाम आवश्यक है।', 'missing_locations');
    }

    const departureTime = body.departureTime || new Date(Date.now() + 3600 * 1000).toISOString();
    const depMs = Date.parse(departureTime);
    if (Number.isNaN(depMs)) {
      throw new HttpError(400, 'सही प्रस्थान समय दर्ज करें।', 'invalid_departure_time');
    }

    const totalSeats = Math.max(1, Math.min(8, Number(body.totalSeats || 3)));
    const vehicleType = ['bike', 'auto', 'car', 'suv', 'van'].includes(body.vehicleType)
      ? body.vehicleType
      : 'car';
    const distanceKm = estimateRoadDistanceKm(originLat, originLng, destLat, destLng);
    const durationMin = estimateDurationMin(distanceKm);
    const fareCalc = calculateRideFare({ distanceKm, vehicleType, seats: 1 });
    const expiresAt = body.expiresAt || new Date(depMs + 2 * 3600 * 1000).toISOString();
    const now = new Date().toISOString();
    const rideId = crypto.randomUUID();

    runTransaction(db, () => {
      db.prepare(`
        INSERT INTO rides (
          id, driver_id, vehicle_id, vehicle_type,
          origin_name, origin_lat, origin_lng,
          dest_name, dest_lat, dest_lng,
          departure_time, return_time, expires_at,
          total_seats, available_seats, luggage_capacity,
          accepts_parcel, parcel_capacity_kg,
          distance_km, estimated_duration_min, suggested_fare,
          commission_rate, fare_version, notes, status, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'open', ?, ?)
      `).run(
        rideId,
        user.id,
        body.vehicleId || null,
        vehicleType,
        originName,
        originLat,
        originLng,
        destName,
        destLat,
        destLng,
        new Date(depMs).toISOString(),
        body.returnTime || null,
        expiresAt,
        totalSeats,
        totalSeats,
        body.luggageCapacity || 'medium',
        body.acceptsParcel === false ? 0 : 1,
        Number(body.parcelCapacityKg || 10),
        distanceKm,
        durationMin,
        fareCalc.totalAmount,
        fareCalc.commissionRate,
        fareCalc.fareVersion,
        body.notes || null,
        now,
        now
      );

      if (Array.isArray(body.stops)) {
        const insertStop = db.prepare(`
          INSERT INTO ride_stops (id, ride_id, stop_order, stop_name, lat, lng, estimated_time)
          VALUES (?, ?, ?, ?, ?, ?, ?)
        `);
        body.stops.forEach((s, idx) => {
          const lat = Number(s.lat);
          const lng = Number(s.lng);
          if (s.name && Number.isFinite(lat) && Number.isFinite(lng)) {
            insertStop.run(crypto.randomUUID(), rideId, idx + 1, String(s.name).trim(), lat, lng, s.estimatedTime || null);
          }
        });
      }

      writeAudit(db, {
        actorId: user.id,
        action: 'ride.created',
        entityType: 'ride',
        entityId: rideId,
        newValue: { originName, destName, totalSeats, suggestedFare: fareCalc.totalAmount },
      });

      // Starting/pilot broadcast: notify ALL phones with the app when a new ride is posted!
      if (config.broadcastNewRides) {
        createNotification(db, {
          userId: '*',
          type: 'new_ride',
          title: 'नई राइड उपलब्ध है! 🚗',
          body: `${originName} → ${destName} · ${user.name || 'Chalo Go Driver'} · ₹${Math.round(fareCalc.totalAmount)}`,
          data: { rideId, originName, destName, fare: fareCalc.totalAmount, driverName: user.name || 'Driver' },
        });
      }
    });

    const rideRow = db.prepare('SELECT * FROM rides WHERE id = ?').get(rideId);
    return {
      status: 201,
      payload: {
        ok: true,
        ride: loadRideWithExtras(db, rideRow),
        fareEstimate: fareCalc,
      },
    };
  }

  // POST /api/rides/search — Route Matching search (PDF Section 5)
  if (method === 'POST' && pathname === '/api/rides/search') {
    const pickupLat = Number(body.pickupLat);
    const pickupLng = Number(body.pickupLng);
    const dropLat = Number(body.dropLat);
    const dropLng = Number(body.dropLng);
    const seats = Math.max(1, Math.min(8, Number(body.seats || 1)));
    const desiredTime = body.departureTime || null;
    const maxDetourKm = body.maxDetourKm ? Number(body.maxDetourKm) : config.matching.maxTotalDetourKm;

    if (![pickupLat, pickupLng, dropLat, dropLng].every(Number.isFinite)) {
      throw new HttpError(400, 'सही पिकअप और ड्रॉप निर्देशांक भेजें।', 'invalid_coordinates');
    }

    const nowIso = new Date().toISOString();
    const openRides = db.prepare(`
      SELECT * FROM rides
      WHERE status = 'open'
        AND available_seats >= ?
        AND expires_at > ?
      ORDER BY departure_time ASC
    `).all(seats, nowIso);

    const limits = {
      ...config.matching,
      maxTotalDetourKm: Math.max(1, Math.min(30, maxDetourKm)),
    };

    const matches = [];
    for (const r of openRides) {
      const stops = db.prepare('SELECT * FROM ride_stops WHERE ride_id = ? ORDER BY stop_order ASC').all(r.id);
      const driver = db.prepare('SELECT rating_avg FROM users WHERE id = ?').get(r.driver_id);
      const evalResult = evaluateRouteMatch({
        ride: r,
        stops,
        pickupLat,
        pickupLng,
        dropLat,
        dropLng,
        desiredTime,
        driverRating: driver ? Number(driver.rating_avg) : 5.0,
        limits,
      });

      if (evalResult.matched) {
        const fareBreakdown = calculateRideFare({
          distanceKm: evalResult.segmentDistanceKm,
          detourKm: evalResult.totalDetourKm,
          vehicleType: r.vehicle_type,
          seats,
        });
        matches.push({
          ride: loadRideWithExtras(db, r),
          match: evalResult,
          fareBreakdown,
        });
      }
    }

    matches.sort((a, b) => b.match.matchScore - a.match.matchScore);
    return {
      status: 200,
      payload: {
        ok: true,
        count: matches.length,
        matches,
        limitsUsed: limits,
      },
    };
  }

  // GET /api/rides — list open rides (or mine)
  if (method === 'GET' && pathname === '/api/rides') {
    const mine = url.searchParams.get('mine') === 'true';
    if (mine) {
      const user = requireAuth(db, req);
      const rows = db.prepare('SELECT * FROM rides WHERE driver_id = ? ORDER BY departure_time DESC').all(user.id);
      return { status: 200, payload: { ok: true, rides: rows.map((r) => loadRideWithExtras(db, r)) } };
    }
    const rows = db.prepare(`
      SELECT * FROM rides WHERE status = 'open' AND expires_at > ? ORDER BY departure_time ASC LIMIT 50
    `).all(new Date().toISOString());
    return { status: 200, payload: { ok: true, rides: rows.map((r) => loadRideWithExtras(db, r)) } };
  }

  // GET /api/rides/:id
  const rideDetailMatch = pathname.match(/^\/api\/rides\/([^/]+)$/);
  if (method === 'GET' && rideDetailMatch && rideDetailMatch[1] !== 'bookings') {
    const ride = db.prepare('SELECT * FROM rides WHERE id = ?').get(rideDetailMatch[1]);
    if (!ride) throw new HttpError(404, 'राइड नहीं मिली।', 'ride_not_found');
    return { status: 200, payload: { ok: true, ride: loadRideWithExtras(db, ride) } };
  }

  // POST /api/rides/:id/book — Request ride booking (checks route + seats)
  const bookMatch = pathname.match(/^\/api\/rides\/([^/]+)\/book$/);
  if (method === 'POST' && bookMatch) {
    const user = requireAuth(db, req);
    const rideId = bookMatch[1];
    const seats = Math.max(1, Math.min(8, Number(body.seats || 1)));

    const booking = runTransaction(db, () => {
      const ride = db.prepare('SELECT * FROM rides WHERE id = ?').get(rideId);
      if (!ride) throw new HttpError(404, 'राइड नहीं मिली।', 'ride_not_found');
      if (ride.driver_id === user.id) {
        throw new HttpError(400, 'आप अपनी ही राइड बुक नहीं कर सकते।', 'cannot_book_own_ride');
      }
      if (ride.status !== 'open') {
        throw new HttpError(409, 'यह राइड अब बुकिंग के लिए उपलब्ध नहीं है।', 'ride_not_open');
      }
      if (ride.available_seats < seats) {
        throw new HttpError(409, `केवल ${ride.available_seats} सीटें उपलब्ध हैं।`, 'insufficient_seats');
      }

      const pickupLat = Number(body.pickupLat ?? ride.origin_lat);
      const pickupLng = Number(body.pickupLng ?? ride.origin_lng);
      const dropLat = Number(body.dropLat ?? ride.dest_lat);
      const dropLng = Number(body.dropLng ?? ride.dest_lng);
      const pickupName = String(body.pickupName || ride.origin_name).trim();
      const dropName = String(body.dropName || ride.dest_name).trim();

      const stops = db.prepare('SELECT * FROM ride_stops WHERE ride_id = ? ORDER BY stop_order ASC').all(rideId);
      const evalResult = evaluateRouteMatch({
        ride,
        stops,
        pickupLat,
        pickupLng,
        dropLat,
        dropLng,
        limits: { ...config.matching, maxPickupRadiusKm: 15, maxDropRadiusKm: 15, maxTotalDetourKm: 20 },
      });

      const segmentDistanceKm = evalResult.matched
        ? evalResult.segmentDistanceKm
        : estimateRoadDistanceKm(pickupLat, pickupLng, dropLat, dropLng);
      const detourKm = evalResult.matched ? evalResult.totalDetourKm : 0;
      const detourMin = evalResult.matched ? evalResult.detourMin : 0;
      const matchScore = evalResult.matched ? evalResult.matchScore : 60;

      const fare = calculateRideFare({
        distanceKm: segmentDistanceKm,
        detourKm,
        vehicleType: ride.vehicle_type,
        seats,
      });

      const bookingId = crypto.randomUUID();
      const startOtp = generateOtp(4);
      const now = new Date().toISOString();

      db.prepare(`
        INSERT INTO ride_bookings (
          id, ride_id, rider_id, driver_id,
          pickup_name, pickup_lat, pickup_lng,
          drop_name, drop_lat, drop_lng,
          seats_requested, route_distance_km, detour_km, detour_min, match_score,
          fare_breakdown_json, fare_version,
          total_amount, commission_amount, provider_earning, tax_amount, gateway_fee,
          start_otp, status, payment_status, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'requested', 'unpaid', ?, ?)
      `).run(
        bookingId, rideId, user.id, ride.driver_id,
        pickupName, pickupLat, pickupLng,
        dropName, dropLat, dropLng,
        seats, segmentDistanceKm, detourKm, detourMin, matchScore,
        JSON.stringify(fare), fare.fareVersion,
        fare.totalAmount, fare.commissionAmount, fare.providerEarning, fare.taxAmount, fare.gatewayFee,
        startOtp, now, now
      );

      writeAudit(db, {
        actorId: user.id,
        action: 'ride_booking.requested',
        entityType: 'ride_booking',
        entityId: bookingId,
        newValue: { rideId, seats, totalAmount: fare.totalAmount },
      });

      createNotification(db, {
        userId: ride.driver_id,
        type: 'ride_request',
        title: 'नया राइड अनुरोध आया! 🔔',
        body: `${user.name || 'यात्री'}: ${pickupName} → ${dropName} (${seats} सीट · ₹${Math.round(fare.totalAmount)})`,
        data: { bookingType: 'ride', bookingId },
      });

      return db.prepare('SELECT * FROM ride_bookings WHERE id = ?').get(bookingId);
    });

    return {
      status: 201,
      payload: { ok: true, booking: hydrateBooking(db, booking, true) },
    };
  }

  // GET /api/ride-bookings — my bookings (as rider OR driver)
  if (method === 'GET' && pathname === '/api/ride-bookings') {
    const user = requireAuth(db, req);
    const rows = db.prepare(`
      SELECT * FROM ride_bookings
      WHERE rider_id = ? OR driver_id = ?
      ORDER BY created_at DESC
    `).all(user.id, user.id);
    return {
      status: 200,
      payload: {
        ok: true,
        bookings: rows.map((r) => hydrateBooking(db, r, r.rider_id === user.id)),
      },
    };
  }

  // POST /api/ride-bookings/:id/accept — Driver accepts & atomically locks seats (prevents double-booking!)
  const acceptMatch = pathname.match(/^\/api\/ride-bookings\/([^/]+)\/accept$/);
  if (method === 'POST' && acceptMatch) {
    const user = requireAuth(db, req);
    const bookingId = acceptMatch[1];

    const updated = runTransaction(db, () => {
      const booking = db.prepare('SELECT * FROM ride_bookings WHERE id = ?').get(bookingId);
      if (!booking) throw new HttpError(404, 'बुकिंग नहीं मिली।', 'booking_not_found');
      if (booking.driver_id !== user.id) {
        throw new HttpError(403, 'केवल ड्राइवर इस बुकिंग को स्वीकार कर सकता है।', 'forbidden');
      }
      if (booking.status !== 'requested') {
        throw new HttpError(409, `स्थिति "${booking.status}" में बुकिंग स्वीकार नहीं की जा सकती।`, 'invalid_status');
      }

      const ride = db.prepare('SELECT * FROM rides WHERE id = ?').get(booking.ride_id);
      if (!ride || ride.available_seats < booking.seats_requested) {
        throw new HttpError(409, 'सीटें पहले ही बुक हो चुकी हैं।', 'seat_conflict');
      }

      const now = new Date().toISOString();
      const newSeats = ride.available_seats - booking.seats_requested;
      const newRideStatus = newSeats === 0 ? 'full' : ride.status;

      db.prepare('UPDATE rides SET available_seats = ?, status = ?, updated_at = ? WHERE id = ?')
        .run(newSeats, newRideStatus, now, ride.id);

      db.prepare('UPDATE ride_bookings SET status = ?, updated_at = ? WHERE id = ?')
        .run('payment_pending', now, bookingId);

      writeAudit(db, {
        actorId: user.id,
        action: 'ride_booking.accepted',
        entityType: 'ride_booking',
        entityId: bookingId,
        oldValue: { status: booking.status, availableSeats: ride.available_seats },
        newValue: { status: 'payment_pending', availableSeats: newSeats },
      });

      // Auto-send a friendly welcome message into the booking chat + notify rider!
      const riderRow = db.prepare('SELECT name FROM users WHERE id = ?').get(booking.rider_id);
      const driverName = user.name || 'ड्राइवर';
      const riderName = riderRow?.name || 'यात्री';
      addSystemWelcomeMessage(db, {
        bookingType: 'ride',
        bookingId,
        message: `नमस्ते ${riderName} जी! 🎉 आपकी राइड (${booking.pickup_name} → ${booking.drop_name}) ${driverName} ने स्वीकार कर ली है। आप दोनों यहाँ सीधे चैट कर सकते हैं या ऊपर कॉल बटन से बात कर सकते हैं। सुरक्षित यात्रा! 🚗`,
      });
      createNotification(db, {
        userId: booking.rider_id,
        type: 'ride_accepted',
        title: 'आपकी राइड स्वीकार हो गई! 🎉',
        body: `${driverName}: ${booking.pickup_name} → ${booking.drop_name} · चैट व कॉल अब चालू हैं।`,
        data: { bookingType: 'ride', bookingId },
      });

      return db.prepare('SELECT * FROM ride_bookings WHERE id = ?').get(bookingId);
    });

    return { status: 200, payload: { ok: true, booking: hydrateBooking(db, updated, false) } };
  }

  // POST /api/ride-bookings/:id/start — Driver starts trip using rider's OTP
  const startMatch = pathname.match(/^\/api\/ride-bookings\/([^/]+)\/start$/);
  if (method === 'POST' && startMatch) {
    const user = requireAuth(db, req);
    const bookingId = startMatch[1];
    const otp = String(body.otp || '').trim();

    const updated = runTransaction(db, () => {
      const booking = db.prepare('SELECT * FROM ride_bookings WHERE id = ?').get(bookingId);
      if (!booking) throw new HttpError(404, 'बुकिंग नहीं मिली।', 'booking_not_found');
      if (booking.driver_id !== user.id) {
        throw new HttpError(403, 'केवल ड्राइवर यात्रा शुरू कर सकता है।', 'forbidden');
      }
      if (!['confirmed', 'accepted', 'payment_pending'].includes(booking.status)) {
        throw new HttpError(409, 'यात्रा शुरू करने से पहले बुकिंग स्वीकार होना आवश्यक है।', 'not_confirmed');
      }
      if (booking.start_otp !== otp) {
        throw new HttpError(400, 'गलत स्टार्ट OTP। कृपया यात्री से सही 4-अंकों का OTP पूछें।', 'invalid_start_otp');
      }
      const now = new Date().toISOString();
      db.prepare('UPDATE ride_bookings SET status = ?, started_at = ?, updated_at = ? WHERE id = ?')
        .run('in_progress', now, now, bookingId);
      db.prepare('UPDATE rides SET status = ?, updated_at = ? WHERE id = ? AND status IN (?, ?)')
        .run('in_progress', now, booking.ride_id, 'open', 'full');

      createNotification(db, {
        userId: booking.rider_id,
        type: 'ride_started',
        title: 'आपकी यात्रा शुरू हो गई! 🚗',
        body: `${booking.pickup_name} → ${booking.drop_name} · सुरक्षित यात्रा की शुभकामनाएँ!`,
        data: { bookingType: 'ride', bookingId },
      });

      writeAudit(db, {
        actorId: user.id,
        action: 'ride_booking.started',
        entityType: 'ride_booking',
        entityId: bookingId,
        newValue: { status: 'in_progress' },
      });
      return db.prepare('SELECT * FROM ride_bookings WHERE id = ?').get(bookingId);
    });

    return { status: 200, payload: { ok: true, booking: hydrateBooking(db, updated, false) } };
  }

  // POST /api/ride-bookings/:id/complete — Driver completes trip & settles provider earning
  const completeMatch = pathname.match(/^\/api\/ride-bookings\/([^/]+)\/complete$/);
  if (method === 'POST' && completeMatch) {
    const user = requireAuth(db, req);
    const bookingId = completeMatch[1];
    const { settleCompletedBooking } = require('./payments');

    const updated = runTransaction(db, () => {
      const booking = db.prepare('SELECT * FROM ride_bookings WHERE id = ?').get(bookingId);
      if (!booking) throw new HttpError(404, 'बुकिंग नहीं मिली।', 'booking_not_found');
      if (booking.driver_id !== user.id) {
        throw new HttpError(403, 'केवल ड्राइवर यात्रा पूरी कर सकता है।', 'forbidden');
      }
      if (booking.status !== 'in_progress') {
        throw new HttpError(409, 'यात्रा अभी सक्रिय (in_progress) नहीं है।', 'invalid_status');
      }
      const now = new Date().toISOString();
      db.prepare('UPDATE ride_bookings SET status = ?, completed_at = ?, updated_at = ? WHERE id = ?')
        .run('completed', now, now, bookingId);

      // Settle driver wallet earning if payment was captured
      settleCompletedBooking(db, {
        bookingType: 'ride',
        bookingId,
        payeeId: booking.driver_id,
        providerEarning: booking.provider_earning,
        description: `राइड कमाई (${booking.pickup_name} → ${booking.drop_name})`,
      });

      createNotification(db, {
        userId: booking.rider_id,
        type: 'ride_completed',
        title: `यात्रा पूरी हुई! कुल किराया: ₹${Math.round(booking.total_amount)}`,
        body: booking.payment_status === 'paid'
          ? `${booking.pickup_name} → ${booking.drop_name} · ऑनलाइन भुगतान पूरा ✓`
          : `${booking.pickup_name} → ${booking.drop_name} · कृपया ₹${Math.round(booking.total_amount)} का भुगतान करें।`,
        data: { bookingType: 'ride', bookingId, totalAmount: booking.total_amount, paymentStatus: booking.payment_status },
      });

      writeAudit(db, {
        actorId: user.id,
        action: 'ride_booking.completed',
        entityType: 'ride_booking',
        entityId: bookingId,
        newValue: { status: 'completed', providerEarning: booking.provider_earning },
      });

      return db.prepare('SELECT * FROM ride_bookings WHERE id = ?').get(bookingId);
    });

    return {
      status: 200,
      payload: {
        ok: true,
        booking: hydrateBooking(db, updated, false),
        paymentSummary: {
          totalAmount: updated.total_amount,
          commissionAmount: updated.commission_amount,
          providerEarning: updated.provider_earning,
          paymentStatus: updated.payment_status,
          pickupName: updated.pickup_name,
          dropName: updated.drop_name,
        },
      },
    };
  }

  // POST /api/ride-bookings/:id/cancel — Cancel booking & restore seat + trigger refund if paid
  const cancelMatch = pathname.match(/^\/api\/ride-bookings\/([^/]+)\/cancel$/);
  if (method === 'POST' && cancelMatch) {
    const user = requireAuth(db, req);
    const bookingId = cancelMatch[1];
    const { refundBookingPayment } = require('./payments');

    const updated = runTransaction(db, () => {
      const booking = db.prepare('SELECT * FROM ride_bookings WHERE id = ?').get(bookingId);
      if (!booking) throw new HttpError(404, 'बुकिंग नहीं मिली।', 'booking_not_found');
      if (booking.rider_id !== user.id && booking.driver_id !== user.id && !user.is_admin) {
        throw new HttpError(403, 'इस बुकिंग को रद्द करने की अनुमति नहीं है।', 'forbidden');
      }
      if (['completed', 'cancelled', 'in_progress'].includes(booking.status)) {
        throw new HttpError(409, `स्थिति "${booking.status}" में रद्दीकरण संभव नहीं है।`, 'cannot_cancel');
      }

      const now = new Date().toISOString();
      const seatsLocked = ['payment_pending', 'confirmed', 'accepted'].includes(booking.status);
      if (seatsLocked) {
        db.prepare(`
          UPDATE rides
          SET available_seats = MIN(total_seats, available_seats + ?),
              status = CASE WHEN status = 'full' THEN 'open' ELSE status END,
              updated_at = ?
          WHERE id = ?
        `).run(booking.seats_requested, now, booking.ride_id);
      }

      db.prepare(`
        UPDATE ride_bookings SET status = 'cancelled', cancelled_by = ?, cancel_reason = ?, updated_at = ?
        WHERE id = ?
      `).run(user.id, body.reason || 'user_cancelled', now, bookingId);

      if (booking.payment_status === 'paid') {
        refundBookingPayment(db, {
          bookingType: 'ride',
          bookingId,
          payerId: booking.rider_id,
          amount: booking.total_amount,
          reason: body.reason || 'booking_cancelled',
        });
        db.prepare("UPDATE ride_bookings SET payment_status = 'refunded' WHERE id = ?").run(bookingId);
      }

      writeAudit(db, {
        actorId: user.id,
        action: 'ride_booking.cancelled',
        entityType: 'ride_booking',
        entityId: bookingId,
        oldValue: { status: booking.status },
        newValue: { status: 'cancelled', reason: body.reason || 'user_cancelled' },
      });

      return db.prepare('SELECT * FROM ride_bookings WHERE id = ?').get(bookingId);
    });

    return { status: 200, payload: { ok: true, booking: hydrateBooking(db, updated, false) } };
  }

  return null;
}

module.exports = { handleRideRoutes, loadRideWithExtras, hydrateBooking };
