'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { createDatabase, seedInitialConfig } = require('../src/db');
const { dispatchRequest } = require('../src/server');
const { HttpError } = require('../src/utils/http');

async function call(db, method, urlPath, { token, body } = {}) {
  try {
    const res = await dispatchRequest(db, {
      method,
      urlPath,
      headers: token ? { authorization: `Bearer ${token}` } : {},
      body: body || {},
    });
    return { status: res.status, json: res.payload };
  } catch (err) {
    if (err instanceof HttpError) return { status: err.status, json: { ok: false, error: err.code } };
    throw err;
  }
}

async function login(db, phone, name) {
  const r1 = await call(db, 'POST', '/api/auth/request-otp', { body: { phone } });
  const r2 = await call(db, 'POST', '/api/auth/verify-otp', { body: { phone, otp: r1.json.devOtp, name } });
  return { token: r2.json.token, id: r2.json.user.id };
}

test('Live location sharing enforces participant access, calculates ETA, and stops when completed', async () => {
  const db = createDatabase(':memory:');
  seedInitialConfig(db);
  try {
    const driver = await login(db, '9876511111', 'Driver');
    const rider = await login(db, '9876522222', 'Rider');
    const stranger = await login(db, '9876533333', 'Stranger');

    const rideRes = await call(db, 'POST', '/api/rides', {
      token: driver.token,
      body: {
        originName: 'लखनऊ (चारबाग)', originLat: 26.8318, originLng: 80.9191,
        destName: 'बाराबंकी', destLat: 26.9277, destLng: 81.1835,
        vehicleType: 'car', totalSeats: 3,
      },
    });
    const bookRes = await call(db, 'POST', `/api/rides/${rideRes.json.ride.id}/book`, {
      token: rider.token,
      body: { pickupName: 'चिनहट', pickupLat: 26.8780, pickupLng: 81.0315, dropName: 'बाराबंकी', dropLat: 26.9277, dropLng: 81.1835, seats: 1 },
    });
    const bookingId = bookRes.json.booking.id;

    // Driver pushes live GPS
    const upd = await call(db, 'POST', '/api/location/update', {
      token: driver.token,
      body: { bookingType: 'ride', bookingId, lat: 26.8550, lng: 80.9800, heading: 65, speedKmh: 42 },
    });
    assert.equal(upd.status, 200);
    assert.equal(upd.json.role, 'driver');

    // Rider fetches live location + ETA
    const fetched = await call(db, 'GET', `/api/location/ride/${bookingId}`, { token: rider.token });
    assert.equal(fetched.status, 200);
    assert.equal(fetched.json.providerLocation.lat, 26.8550);
    assert.ok(fetched.json.remainingKm > 0);
    assert.ok(fetched.json.etaMinutes >= 5);

    // Stranger is blocked (403)
    const blocked = await call(db, 'GET', `/api/location/ride/${bookingId}`, { token: stranger.token });
    assert.equal(blocked.status, 403);

    // Once cancelled, live updates stop (409 privacy rule)
    await call(db, 'POST', `/api/ride-bookings/${bookingId}/cancel`, { token: rider.token });
    const afterCancel = await call(db, 'POST', '/api/location/update', {
      token: driver.token,
      body: { bookingType: 'ride', bookingId, lat: 26.8600, lng: 80.9900 },
    });
    assert.equal(afterCancel.status, 409);
  } finally {
    db.close();
  }
});
