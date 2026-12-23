'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const { createDatabase } = require('../src/db');
const { dispatchRequest } = require('../src/server');
const config = require('../src/config');
const { verifyFirebaseIdToken } = require('../src/utils/firebase');
const {
  verifyRazorpayPaymentSignature,
  verifyRazorpayWebhookSignature,
} = require('../src/utils/razorpay');

function base64Url(input) {
  return Buffer.from(input)
    .toString('base64')
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');
}

function makeSignedJwt(payload, privateKey, kid = 'test-kid-1') {
  const header = { alg: 'RS256', typ: 'JWT', kid };
  const body = `${base64Url(JSON.stringify(header))}.${base64Url(JSON.stringify(payload))}`;
  const sig = crypto.sign('RSA-SHA256', Buffer.from(body, 'utf8'), privateKey);
  return `${body}.${base64Url(sig)}`;
}

test('Firebase Phone Auth RS256 ID token verification checks signature, aud, iss, exp, phone', async () => {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
  const pubPem = publicKey.export({ type: 'spki', format: 'pem' });
  const nowSec = Math.floor(Date.now() / 1000);
  const projectId = 'chalo-go-test';

  const validToken = makeSignedJwt(
    {
      aud: projectId,
      iss: `https://securetoken.google.com/${projectId}`,
      sub: 'uid-abc-123',
      iat: nowSec - 10,
      exp: nowSec + 3600,
      phone_number: '+919876543210',
    },
    privateKey
  );

  const verified = await verifyFirebaseIdToken(validToken, projectId, {
    certsOverride: { 'test-kid-1': pubPem },
    nowSec,
  });
  assert.equal(verified.uid, 'uid-abc-123');
  assert.equal(verified.phoneNumber, '+919876543210');

  // Wrong audience rejected
  await assert.rejects(
    () =>
      verifyFirebaseIdToken(validToken, 'other-project', {
        certsOverride: { 'test-kid-1': pubPem },
        nowSec,
      }),
    (err) => err.code === 'invalid_token_aud'
  );

  // Expired token rejected
  const expiredToken = makeSignedJwt(
    {
      aud: projectId,
      iss: `https://securetoken.google.com/${projectId}`,
      sub: 'uid-abc-123',
      iat: nowSec - 7200,
      exp: nowSec - 60,
      phone_number: '+919876543210',
    },
    privateKey
  );
  await assert.rejects(
    () =>
      verifyFirebaseIdToken(expiredToken, projectId, {
        certsOverride: { 'test-kid-1': pubPem },
        nowSec,
      }),
    (err) => err.code === 'token_expired'
  );

  // Tampered payload rejected
  const parts = validToken.split('.');
  const tampered = `${parts[0]}.${base64Url(JSON.stringify({ aud: projectId, phone_number: '+910000000000' }))}.${parts[2]}`;
  await assert.rejects(
    () =>
      verifyFirebaseIdToken(tampered, projectId, {
        certsOverride: { 'test-kid-1': pubPem },
        nowSec,
      }),
    (err) => err.code === 'invalid_token_signature'
  );
});

test('Firebase Google ID token works with requirePhone=false (no phone_number claim)', async () => {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
  const certPem = publicKey.export({ type: 'spki', format: 'pem' });
  const header = Buffer.from(JSON.stringify({ alg: 'RS256', kid: 'kid-google' })).toString('base64url');
  const nowSec = Math.floor(Date.now() / 1000);
  const body = Buffer.from(JSON.stringify({
    aud: 'chalo-go-test',
    iss: 'https://securetoken.google.com/chalo-go-test',
    sub: 'google-uid-123',
    email: 'rider@gmail.com',
    name: 'Test Rider',
    iat: nowSec - 10,
    exp: nowSec + 3600,
  })).toString('base64url');
  const sig = crypto.sign('RSA-SHA256', Buffer.from(`${header}.${body}`), privateKey).toString('base64url');
  const token = `${header}.${body}.${sig}`;

  // Should fail when phone is required (Phone Auth route)
  await assert.rejects(
    () => verifyFirebaseIdToken(token, 'chalo-go-test', { certsOverride: { 'kid-google': certPem }, nowSec }),
    (err) => err && err.code === 'phone_not_verified',
  );
  // Should SUCCEED when requirePhone is false (Google Sign-In route!)
  const verified = await verifyFirebaseIdToken(token, 'chalo-go-test', {
    certsOverride: { 'kid-google': certPem },
    nowSec,
    requirePhone: false,
  });
  assert.equal(verified.uid, 'google-uid-123');
  assert.equal(verified.email, 'rider@gmail.com');
  assert.equal(verified.phoneNumber, null);
});

test('Razorpay payment & webhook HMAC-SHA256 verification and idempotent webhook capture', async () => {
  const keySecret = 'test_rzp_key_secret';
  const webhookSecret = 'test_rzp_webhook_secret';
  const orderId = 'order_test_123';
  const paymentId = 'pay_test_456';

  const validPaySig = crypto
    .createHmac('sha256', keySecret)
    .update(`${orderId}|${paymentId}`)
    .digest('hex');

  assert.equal(
    verifyRazorpayPaymentSignature({ orderId, paymentId, signature: validPaySig, keySecret }),
    true
  );
  assert.equal(
    verifyRazorpayPaymentSignature({ orderId, paymentId, signature: '0'.repeat(64), keySecret }),
    false
  );

  // Test end-to-end webhook handler on fresh in-memory DB
  const prevSecret = config.razorpay.webhookSecret;
  config.razorpay.webhookSecret = webhookSecret;
  const db = createDatabase(':memory:');
  try {
    const now = new Date().toISOString();
    db.prepare(`INSERT INTO users (id, phone, name, status, created_at, updated_at) VALUES (?, ?, ?, 'active', ?, ?)`)
      .run('u-driver', '+919111111111', 'Driver', now, now);
    db.prepare(`INSERT INTO users (id, phone, name, status, created_at, updated_at) VALUES (?, ?, ?, 'active', ?, ?)`)
      .run('u-rider', '+919222222222', 'Rider', now, now);
    db.prepare(`
      INSERT INTO vehicles (id, owner_id, vehicle_type, brand_model, registration_number, seat_capacity, parcel_capacity_kg, created_at)
      VALUES ('v-1', 'u-driver', 'car', 'Swift', 'UP32AB1234', 3, 15, ?)
    `).run(now);
    db.prepare(`
      INSERT INTO rides (
        id, driver_id, vehicle_id, vehicle_type, origin_name, origin_lat, origin_lng,
        dest_name, dest_lat, dest_lng, departure_time, expires_at, total_seats, available_seats,
        distance_km, estimated_duration_min, suggested_fare, commission_rate, fare_version,
        status, created_at, updated_at
      ) VALUES (
        'r-1', 'u-driver', 'v-1', 'car', 'Lucknow', 26.83, 80.92,
        'Barabanki', 26.92, 81.19, ?, ?, 3, 2, 34, 55, 200, 0.10, 'pilot-v1.0',
        'open', ?, ?
      )
    `).run(now, now, now, now);
    db.prepare(`
      INSERT INTO ride_bookings (
        id, ride_id, rider_id, driver_id, pickup_name, pickup_lat, pickup_lng,
        drop_name, drop_lat, drop_lng, seats_requested, route_distance_km, detour_km, detour_min,
        match_score, fare_breakdown_json, fare_version, total_amount, commission_amount,
        provider_earning, tax_amount, gateway_fee, start_otp, status, payment_status, created_at, updated_at
      ) VALUES (
        'b-1', 'r-1', 'u-rider', 'u-driver', 'Lucknow', 26.83, 80.92,
        'Barabanki', 26.92, 81.19, 1, 34, 0, 0,
        0.98, '{}', 'pilot-v1.0', 200, 20,
        180, 0, 0, '1234', 'payment_pending', 'unpaid', ?, ?
      )
    `).run(now, now);

    const payload = {
      event: 'payment.captured',
      payload: {
        payment: {
          entity: {
            id: paymentId,
            order_id: orderId,
            method: 'upi',
            notes: { bookingType: 'ride', bookingId: 'b-1' },
          },
        },
      },
    };
    const rawBody = JSON.stringify(payload);
    const validHookSig = crypto.createHmac('sha256', webhookSecret).update(rawBody).digest('hex');
    assert.equal(verifyRazorpayWebhookSignature({ rawBody, signature: validHookSig, webhookSecret }), true);

    // Forged signature rejected
    await assert.rejects(
      () =>
        dispatchRequest(db, {
          method: 'POST',
          urlPath: '/api/payments/razorpay/webhook',
          headers: { 'x-razorpay-signature': 'deadbeef' },
          body: payload,
          rawBody,
        }),
      (err) => err.status === 401
    );

    // Valid webhook captures payment and confirms booking
    const r1 = await dispatchRequest(db, {
      method: 'POST',
      urlPath: '/api/payments/razorpay/webhook',
      headers: { 'x-razorpay-signature': validHookSig },
      body: payload,
      rawBody,
    });
    assert.equal(r1.status, 200);
    const booking = db.prepare('SELECT status, payment_status FROM ride_bookings WHERE id = ?').get('b-1');
    assert.equal(booking.payment_status, 'paid');
    assert.equal(booking.status, 'confirmed');

    // Replay is idempotent (only 1 payment row)
    const r2 = await dispatchRequest(db, {
      method: 'POST',
      urlPath: '/api/payments/razorpay/webhook',
      headers: { 'x-razorpay-signature': validHookSig },
      body: payload,
      rawBody,
    });
    assert.equal(r2.status, 200);
    assert.equal(db.prepare('SELECT COUNT(*) AS c FROM payments').get().c, 1);

    // Health endpoint reports readiness flags cleanly without secrets
    const health = await dispatchRequest(db, { method: 'GET', urlPath: '/api/health' });
    assert.equal(health.status, 200);
    assert.equal(health.payload.ok, true);
    assert.equal('keySecret' in health.payload, false);
    assert.equal('webhookSecret' in health.payload, false);
  } finally {
    config.razorpay.webhookSecret = prevSecret;
    db.close();
  }
});
