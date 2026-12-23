'use strict';

const crypto = require('node:crypto');
const config = require('../config');
const { runTransaction, writeAudit } = require('../db');
const { estimateRoadDistanceKm, evaluateRouteMatch } = require('../utils/geo');
const { calculateParcelFare } = require('../utils/fare');
const { HttpError, requireAuth, generateOtp, publicUserSnippet } = require('../utils/http');
const { createNotification } = require('./notifications');
const { addSystemWelcomeMessage } = require('./chat');

function hydrateParcel(db, row, roleView = 'public') {
  const sender = db.prepare('SELECT * FROM users WHERE id = ?').get(row.sender_id);
  const carrier = row.carrier_id ? db.prepare('SELECT * FROM users WHERE id = ?').get(row.carrier_id) : null;
  const proofs = db.prepare(`
    SELECT id, stage, photo_url, condition_note, verified_by_otp, lat, lng, created_at
    FROM parcel_proofs WHERE parcel_id = ? ORDER BY created_at ASC
  `).all(row.id);

  return {
    id: row.id,
    sender: publicUserSnippet(sender, { includePhone: roleView !== 'public' }),
    carrier: carrier ? publicUserSnippet(carrier, { includePhone: roleView !== 'public' }) : null,
    matchedRideId: row.matched_ride_id,
    pickupName: row.pickup_name,
    pickupLat: row.pickup_lat,
    pickupLng: row.pickup_lng,
    dropName: row.drop_name,
    dropLat: row.drop_lat,
    dropLng: row.drop_lng,
    receiverName: roleView === 'public' ? undefined : row.receiver_name,
    receiverPhone: roleView === 'public' ? undefined : row.receiver_phone,
    parcelType: row.parcel_type,
    description: row.description,
    photoUrl: row.photo_url,
    size: row.size,
    weightKg: row.weight_kg,
    isFragile: Boolean(row.is_fragile),
    handlingNotes: row.handling_notes,
    prohibitedConfirmed: Boolean(row.prohibited_confirmed),
    expectedBy: row.expected_by,
    routeDistanceKm: row.route_distance_km,
    detourKm: row.detour_km,
    fareBreakdown: JSON.parse(row.fare_breakdown_json),
    fareVersion: row.fare_version,
    totalAmount: row.total_amount,
    commissionAmount: row.commission_amount,
    providerEarning: row.provider_earning,
    taxAmount: row.tax_amount,
    gatewayFee: row.gateway_fee,
    // Pickup OTP visible only to sender; Delivery OTP visible only to sender (who shares with receiver)
    pickupOtp: roleView === 'sender' ? row.pickup_otp : undefined,
    deliveryOtp: roleView === 'sender' ? row.delivery_otp : undefined,
    status: row.status,
    paymentStatus: row.payment_status,
    cancelReason: row.cancel_reason,
    proofs,
    pickedUpAt: row.picked_up_at,
    deliveredAt: row.delivered_at,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

async function handleParcelRoutes({ db, method, pathname, req, body, url }) {
  // GET /api/parcels/prohibited-items
  if (method === 'GET' && pathname === '/api/parcels/prohibited-items') {
    return {
      status: 200,
      payload: {
        ok: true,
        items: config.prohibitedItems,
        hindiLabels: {
          weapons_explosives: 'हथियार, गोला-बारूद या विस्फोटक',
          illegal_drugs: 'अवैध नशीले पदार्थ',
          flammable_chemicals: 'ज्वलनशील रसायन या गैस',
          live_animals: 'जीवित पशु/पक्षी',
          cash_jewelry_uninsured: 'असुरक्षित नकदी या कीमती गहने',
          hazardous_bio_waste: 'खतरनाक जैविक/चिकित्सीय अपशिष्ट',
        },
      },
    };
  }

  // POST /api/parcels — Send Parcel request
  if (method === 'POST' && pathname === '/api/parcels') {
    const user = requireAuth(db, req);
    if (!body.prohibitedConfirmed) {
      throw new HttpError(
        400,
        'कृपया पुष्टि करें कि पार्सल में कोई प्रतिबंधित/खतरनाक सामान नहीं है।',
        'prohibited_declaration_required'
      );
    }

    const pickupLat = Number(body.pickupLat);
    const pickupLng = Number(body.pickupLng);
    const dropLat = Number(body.dropLat);
    const dropLng = Number(body.dropLng);
    if (![pickupLat, pickupLng, dropLat, dropLng].every(Number.isFinite)) {
      throw new HttpError(400, 'सही पिकअप और डिलीवरी लोकेशन चुनें।', 'invalid_coordinates');
    }

    const pickupName = String(body.pickupName || '').trim();
    const dropName = String(body.dropName || '').trim();
    const receiverName = String(body.receiverName || '').trim();
    const receiverPhone = String(body.receiverPhone || '').trim();
    if (!pickupName || !dropName || !receiverName || !receiverPhone) {
      throw new HttpError(400, 'पिकअप, ड्रॉप और प्राप्तकर्ता का नाम/मोबाइल आवश्यक है।', 'missing_parcel_fields');
    }

    const size = ['small', 'medium', 'large', 'extra_large'].includes(body.size) ? body.size : 'small';
    const weightKg = Math.max(0.1, Math.min(50, Number(body.weightKg || 1)));
    const parcelType = ['document', 'food', 'clothes', 'electronics', 'medicine', 'household', 'other'].includes(body.parcelType)
      ? body.parcelType
      : 'other';
    const isFragile = Boolean(body.isFragile);

    const distanceKm = estimateRoadDistanceKm(pickupLat, pickupLng, dropLat, dropLng);
    const fare = calculateParcelFare({ distanceKm, size, weightKg, isFragile });

    const parcelId = crypto.randomUUID();
    const pickupOtp = generateOtp(4);
    const deliveryOtp = generateOtp(4);
    const now = new Date().toISOString();

    db.prepare(`
      INSERT INTO parcels (
        id, sender_id, pickup_name, pickup_lat, pickup_lng,
        drop_name, drop_lat, drop_lng,
        receiver_name, receiver_phone,
        parcel_type, description, photo_url,
        size, weight_kg, is_fragile, handling_notes, prohibited_confirmed, expected_by,
        route_distance_km, detour_km, fare_breakdown_json, fare_version,
        total_amount, commission_amount, provider_earning, tax_amount, gateway_fee,
        pickup_otp, delivery_otp, status, payment_status, created_at, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?, ?, 0, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'open', 'unpaid', ?, ?)
    `).run(
      parcelId, user.id,
      pickupName, pickupLat, pickupLng,
      dropName, dropLat, dropLng,
      receiverName, receiverPhone,
      parcelType, body.description || null, body.photoUrl || null,
      size, weightKg, isFragile ? 1 : 0, body.handlingNotes || null, body.expectedBy || null,
      distanceKm, JSON.stringify(fare), fare.fareVersion,
      fare.totalAmount, fare.commissionAmount, fare.providerEarning, fare.taxAmount, fare.gatewayFee,
      pickupOtp, deliveryOtp, now, now
    );

    writeAudit(db, {
      actorId: user.id,
      action: 'parcel.created',
      entityType: 'parcel',
      entityId: parcelId,
      newValue: { pickupName, dropName, size, weightKg, totalAmount: fare.totalAmount },
    });

    const row = db.prepare('SELECT * FROM parcels WHERE id = ?').get(parcelId);
    return { status: 201, payload: { ok: true, parcel: hydrateParcel(db, row, 'sender') } };
  }

  // GET /api/parcels — open parcels (for carriers) or mine=true
  if (method === 'GET' && pathname === '/api/parcels') {
    const mine = url.searchParams.get('mine') === 'true';
    if (mine) {
      const user = requireAuth(db, req);
      const rows = db.prepare(`
        SELECT * FROM parcels WHERE sender_id = ? OR carrier_id = ? ORDER BY created_at DESC
      `).all(user.id, user.id);
      return {
        status: 200,
        payload: {
          ok: true,
          parcels: rows.map((r) => hydrateParcel(db, r, r.sender_id === user.id ? 'sender' : 'carrier')),
        },
      };
    }
    const rows = db.prepare(`
      SELECT * FROM parcels WHERE status IN ('open', 'matched') ORDER BY created_at DESC LIMIT 50
    `).all();
    return {
      status: 200,
      payload: { ok: true, parcels: rows.map((r) => hydrateParcel(db, r, 'public')) },
    };
  }

  // POST /api/parcels/match-route — Deliver Parcel: match open parcels to carrier's route
  if (method === 'POST' && pathname === '/api/parcels/match-route') {
    const originLat = Number(body.originLat);
    const originLng = Number(body.originLng);
    const destLat = Number(body.destLat);
    const destLng = Number(body.destLng);
    const maxWeightKg = Number(body.maxWeightKg || 25);

    if (![originLat, originLng, destLat, destLng].every(Number.isFinite)) {
      throw new HttpError(400, 'सही रूट निर्देशांक भेजें।', 'invalid_coordinates');
    }

    const fakeRide = {
      origin_name: body.originName || 'Start',
      origin_lat: originLat,
      origin_lng: originLng,
      dest_name: body.destName || 'End',
      dest_lat: destLat,
      dest_lng: destLng,
      departure_time: body.departureTime || new Date().toISOString(),
    };

    const openParcels = db.prepare(`
      SELECT * FROM parcels WHERE status IN ('open', 'matched') AND weight_kg <= ? ORDER BY created_at DESC
    `).all(maxWeightKg);

    const matches = [];
    for (const p of openParcels) {
      const ev = evaluateRouteMatch({
        ride: fakeRide,
        stops: Array.isArray(body.stops)
          ? body.stops.map((s, idx) => ({ stop_order: idx + 1, stop_name: s.name || `Stop ${idx + 1}`, lat: Number(s.lat), lng: Number(s.lng) }))
          : [],
        pickupLat: p.pickup_lat,
        pickupLng: p.pickup_lng,
        dropLat: p.drop_lat,
        dropLng: p.drop_lng,
        desiredTime: null,
        driverRating: 5,
      });
      if (ev.matched) {
        matches.push({ parcel: hydrateParcel(db, p, 'public'), match: ev });
      }
    }
    matches.sort((a, b) => b.match.matchScore - a.match.matchScore);
    return { status: 200, payload: { ok: true, count: matches.length, matches } };
  }

  // POST /api/parcels/:id/accept — Carrier accepts parcel (1 parcel = 1 carrier direct)
  const acceptMatch = pathname.match(/^\/api\/parcels\/([^/]+)\/accept$/);
  if (method === 'POST' && acceptMatch) {
    const user = requireAuth(db, req);
    const parcelId = acceptMatch[1];

    if (!body.capacityAndRulesConfirmed) {
      throw new HttpError(
        400,
        'क्षमता और प्रतिबंधित वस्तुओं के नियम की पुष्टि करें।',
        'carrier_confirmation_required'
      );
    }

    const updated = runTransaction(db, () => {
      const parcel = db.prepare('SELECT * FROM parcels WHERE id = ?').get(parcelId);
      if (!parcel) throw new HttpError(404, 'पार्सल अनुरोध नहीं मिला।', 'parcel_not_found');
      if (parcel.sender_id === user.id) {
        throw new HttpError(400, 'आप अपना ही पार्सल डिलीवर करने के लिए स्वीकार नहीं कर सकते।', 'own_parcel');
      }
      if (!['open', 'matched'].includes(parcel.status)) {
        throw new HttpError(409, 'यह पार्सल पहले ही किसी अन्य कैरियर को मिल चुका है।', 'already_taken');
      }

      const now = new Date().toISOString();
      db.prepare(`
        UPDATE parcels SET carrier_id = ?, matched_ride_id = ?, status = 'pickup_pending', updated_at = ?
        WHERE id = ?
      `).run(user.id, body.rideId || null, now, parcelId);

      writeAudit(db, {
        actorId: user.id,
        action: 'parcel.accepted',
        entityType: 'parcel',
        entityId: parcelId,
        oldValue: { status: parcel.status },
        newValue: { status: 'pickup_pending', carrierId: user.id },
      });

      // Auto-send warm welcome message into parcel chat + notify sender
      const carrierName = user.name || 'कैरियर';
      addSystemWelcomeMessage(db, {
        bookingType: 'parcel',
        bookingId: parcelId,
        message: `नमस्ते! 📦 आपका पार्सल (${parcel.pickup_name} → ${parcel.drop_name}) ${carrierName} ने स्वीकार कर लिया है। पिकअप और समय के बारे में आप यहाँ सीधे चैट या कॉल कर सकते हैं।`,
      });
      createNotification(db, {
        userId: parcel.sender_id,
        type: 'parcel_accepted',
        title: 'पार्सल स्वीकार हो गया! 📦',
        body: `${carrierName}: ${parcel.pickup_name} → ${parcel.drop_name} · चैट व कॉल अब चालू हैं।`,
        data: { bookingType: 'parcel', bookingId: parcelId },
      });

      return db.prepare('SELECT * FROM parcels WHERE id = ?').get(parcelId);
    });

    return { status: 200, payload: { ok: true, parcel: hydrateParcel(db, updated, 'carrier') } };
  }

  // POST /api/parcels/:id/pickup — Verify pickup OTP + record photo/condition proof
  const pickupMatch = pathname.match(/^\/api\/parcels\/([^/]+)\/pickup$/);
  if (method === 'POST' && pickupMatch) {
    const user = requireAuth(db, req);
    const parcelId = pickupMatch[1];
    const otp = String(body.otp || '').trim();

    const updated = runTransaction(db, () => {
      const parcel = db.prepare('SELECT * FROM parcels WHERE id = ?').get(parcelId);
      if (!parcel) throw new HttpError(404, 'पार्सल नहीं मिला।', 'parcel_not_found');
      if (parcel.carrier_id !== user.id) {
        throw new HttpError(403, 'केवल नियुक्त कैरियर पिकअप सत्यापित कर सकता है।', 'forbidden');
      }
      if (parcel.status !== 'pickup_pending') {
        throw new HttpError(409, `स्थिति "${parcel.status}" में पिकअप संभव नहीं।`, 'invalid_status');
      }
      if (parcel.pickup_otp !== otp) {
        throw new HttpError(400, 'गलत पिकअप OTP।', 'invalid_pickup_otp');
      }

      const now = new Date().toISOString();
      db.prepare(`
        UPDATE parcels SET status = 'in_transit', picked_up_at = ?, updated_at = ? WHERE id = ?
      `).run(now, now, parcelId);

      db.prepare(`
        INSERT INTO parcel_proofs (id, parcel_id, stage, photo_url, condition_note, verified_by_otp, recorded_by, lat, lng, created_at)
        VALUES (?, ?, 'pickup', ?, ?, 1, ?, ?, ?, ?)
      `).run(
        crypto.randomUUID(),
        parcelId,
        body.photoUrl || null,
        body.conditionNote || 'पार्सल सही हालत में प्राप्त।',
        user.id,
        Number.isFinite(Number(body.lat)) ? Number(body.lat) : null,
        Number.isFinite(Number(body.lng)) ? Number(body.lng) : null,
        now
      );

      writeAudit(db, {
        actorId: user.id,
        action: 'parcel.picked_up',
        entityType: 'parcel',
        entityId: parcelId,
        newValue: { status: 'in_transit' },
      });

      return db.prepare('SELECT * FROM parcels WHERE id = ?').get(parcelId);
    });

    return { status: 200, payload: { ok: true, parcel: hydrateParcel(db, updated, 'carrier') } };
  }

  // POST /api/parcels/:id/deliver — Verify delivery OTP + record proof + settle earning
  const deliverMatch = pathname.match(/^\/api\/parcels\/([^/]+)\/deliver$/);
  if (method === 'POST' && deliverMatch) {
    const user = requireAuth(db, req);
    const parcelId = deliverMatch[1];
    const otp = String(body.otp || '').trim();
    const { settleCompletedBooking } = require('./payments');

    const updated = runTransaction(db, () => {
      const parcel = db.prepare('SELECT * FROM parcels WHERE id = ?').get(parcelId);
      if (!parcel) throw new HttpError(404, 'पार्सल नहीं मिला।', 'parcel_not_found');
      if (parcel.carrier_id !== user.id) {
        throw new HttpError(403, 'केवल नियुक्त कैरियर डिलीवरी पूरी कर सकता है।', 'forbidden');
      }
      if (!['picked_up', 'in_transit'].includes(parcel.status)) {
        throw new HttpError(409, 'डिलीवरी से पहले पिकअप सत्यापन आवश्यक है।', 'not_in_transit');
      }
      if (parcel.delivery_otp !== otp) {
        throw new HttpError(400, 'गलत डिलीवरी OTP।', 'invalid_delivery_otp');
      }

      const now = new Date().toISOString();
      db.prepare(`
        UPDATE parcels SET status = 'delivered', delivered_at = ?, updated_at = ? WHERE id = ?
      `).run(now, now, parcelId);

      db.prepare(`
        INSERT INTO parcel_proofs (id, parcel_id, stage, photo_url, condition_note, verified_by_otp, recorded_by, lat, lng, created_at)
        VALUES (?, ?, 'delivery', ?, ?, 1, ?, ?, ?, ?)
      `).run(
        crypto.randomUUID(),
        parcelId,
        body.photoUrl || null,
        body.conditionNote || 'पार्सल प्राप्तकर्ता को सुरक्षित सौंपा गया।',
        user.id,
        Number.isFinite(Number(body.lat)) ? Number(body.lat) : null,
        Number.isFinite(Number(body.lng)) ? Number(body.lng) : null,
        now
      );

      settleCompletedBooking(db, {
        bookingType: 'parcel',
        bookingId: parcelId,
        payeeId: parcel.carrier_id,
        providerEarning: parcel.provider_earning,
        description: `पार्सल डिलीवरी कमाई (${parcel.pickup_name} → ${parcel.drop_name})`,
      });

      writeAudit(db, {
        actorId: user.id,
        action: 'parcel.delivered',
        entityType: 'parcel',
        entityId: parcelId,
        newValue: { status: 'delivered', providerEarning: parcel.provider_earning },
      });

      return db.prepare('SELECT * FROM parcels WHERE id = ?').get(parcelId);
    });

    return { status: 200, payload: { ok: true, parcel: hydrateParcel(db, updated, 'carrier') } };
  }

  return null;
}

module.exports = { handleParcelRoutes, hydrateParcel };
