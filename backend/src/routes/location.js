'use strict';

const { haversineKm, estimateDurationMin, round2 } = require('../utils/geo');
const { HttpError, requireAuth } = require('../utils/http');

const ACTIVE_RIDE_STATUSES = ['requested', 'accepted', 'payment_pending', 'confirmed', 'in_progress'];
const ACTIVE_PARCEL_STATUSES = ['open', 'matched', 'accepted', 'pickup_pending', 'picked_up', 'in_transit'];

function loadBookingAccess(db, bookingType, bookingId, user) {
  if (bookingType === 'ride') {
    const b = db.prepare('SELECT * FROM ride_bookings WHERE id = ?').get(bookingId);
    if (!b) throw new HttpError(404, 'राइड बुकिंग नहीं मिली।', 'booking_not_found');
    const isDriver = b.driver_id === user.id;
    const isRider = b.rider_id === user.id;
    if (!isDriver && !isRider && !user.is_admin) {
      throw new HttpError(403, 'इस बुकिंग की लाइव लोकेशन देखने की अनुमति नहीं है।', 'forbidden');
    }
    return {
      record: b,
      role: isDriver ? 'driver' : 'rider',
      isActive: ACTIVE_RIDE_STATUSES.includes(b.status),
      pickup: { name: b.pickup_name, lat: b.pickup_lat, lng: b.pickup_lng },
      drop: { name: b.drop_name, lat: b.drop_lat, lng: b.drop_lng },
      providerId: b.driver_id,
    };
  }
  const p = db.prepare('SELECT * FROM parcels WHERE id = ?').get(bookingId);
  if (!p) throw new HttpError(404, 'पार्सल नहीं मिला।', 'parcel_not_found');
  const isCarrier = p.carrier_id === user.id;
  const isSender = p.sender_id === user.id;
  if (!isCarrier && !isSender && !user.is_admin) {
    throw new HttpError(403, 'इस पार्सल की लाइव लोकेशन देखने की अनुमति नहीं है।', 'forbidden');
  }
  return {
    record: p,
    role: isCarrier ? 'carrier' : 'sender',
    isActive: ACTIVE_PARCEL_STATUSES.includes(p.status),
    pickup: { name: p.pickup_name, lat: p.pickup_lat, lng: p.pickup_lng },
    drop: { name: p.drop_name, lat: p.drop_lat, lng: p.drop_lng },
    providerId: p.carrier_id,
  };
}

async function handleLocationRoutes({ db, method, pathname, req, body }) {
  // POST /api/location/update — Push live GPS only during active ride/delivery (Blueprint Section 13)
  if (method === 'POST' && pathname === '/api/location/update') {
    const user = requireAuth(db, req);
    const bookingType = body.bookingType === 'parcel' ? 'parcel' : 'ride';
    const bookingId = String(body.bookingId || '').trim();
    const lat = Number(body.lat);
    const lng = Number(body.lng);
    const heading = Number.isFinite(Number(body.heading)) ? Number(body.heading) : 0;
    const speedKmh = Number.isFinite(Number(body.speedKmh)) ? Math.max(0, Number(body.speedKmh)) : 0;

    if (!bookingId || !Number.isFinite(lat) || !Number.isFinite(lng)) {
      throw new HttpError(400, 'सही bookingId, lat और lng आवश्यक हैं।', 'invalid_location');
    }
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) {
      throw new HttpError(400, 'अमान्य GPS निर्देशांक।', 'invalid_coordinates');
    }

    const access = loadBookingAccess(db, bookingType, bookingId, user);
    if (!access.isActive) {
      throw new HttpError(
        409,
        'यात्रा/डिलीवरी समाप्त हो चुकी है — लोकेशन शेयरिंग स्वतः बंद है।',
        'tracking_inactive'
      );
    }

    const now = new Date().toISOString();
    db.prepare(`
      INSERT INTO live_locations (booking_type, booking_id, user_id, role, lat, lng, heading, speed_kmh, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(booking_type, booking_id, user_id)
      DO UPDATE SET role = excluded.role, lat = excluded.lat, lng = excluded.lng,
        heading = excluded.heading, speed_kmh = excluded.speed_kmh, updated_at = excluded.updated_at
    `).run(bookingType, bookingId, user.id, access.role, lat, lng, heading, speedKmh, now);

    return {
      status: 200,
      payload: {
        ok: true,
        bookingType,
        bookingId,
        role: access.role,
        lat,
        lng,
        heading,
        speedKmh,
        updatedAt: now,
      },
    };
  }

  // GET /api/location/:bookingType/:bookingId — Fetch live positions + ETA
  const getMatch = pathname.match(/^\/api\/location\/(ride|parcel)\/([^/]+)$/);
  if (method === 'GET' && getMatch) {
    const user = requireAuth(db, req);
    const bookingType = getMatch[1];
    const bookingId = getMatch[2];
    const access = loadBookingAccess(db, bookingType, bookingId, user);

    const rows = db.prepare(`
      SELECT user_id, role, lat, lng, heading, speed_kmh, updated_at
      FROM live_locations
      WHERE booking_type = ? AND booking_id = ?
    `).all(bookingType, bookingId);

    const providerLoc = rows.find((r) => r.user_id === access.providerId || r.role === 'driver' || r.role === 'carrier') || null;
    const customerLoc = rows.find((r) => r.role === 'rider' || r.role === 'sender') || null;

    let remainingKm = null;
    let etaMinutes = null;
    if (providerLoc) {
      const target = ['in_progress', 'picked_up', 'in_transit'].includes(access.record.status)
        ? access.drop
        : access.pickup;
      const straightKm = haversineKm(providerLoc.lat, providerLoc.lng, target.lat, target.lng);
      remainingKm = round2(straightKm * 1.28);
      etaMinutes = estimateDurationMin(remainingKm);
    }

    return {
      status: 200,
      payload: {
        ok: true,
        bookingType,
        bookingId,
        status: access.record.status,
        isActive: access.isActive,
        pickup: access.pickup,
        drop: access.drop,
        providerLocation: providerLoc
          ? {
              lat: providerLoc.lat,
              lng: providerLoc.lng,
              heading: providerLoc.heading,
              speedKmh: providerLoc.speed_kmh,
              updatedAt: providerLoc.updated_at,
            }
          : null,
        customerLocation: customerLoc
          ? {
              lat: customerLoc.lat,
              lng: customerLoc.lng,
              heading: customerLoc.heading,
              updatedAt: customerLoc.updated_at,
            }
          : null,
        remainingKm,
        etaMinutes,
      },
    };
  }

  return null;
}

module.exports = { handleLocationRoutes };
