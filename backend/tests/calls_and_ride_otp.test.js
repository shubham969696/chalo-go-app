'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { createDatabase, seedInitialConfig } = require('../src/db');
const { dispatchRequest } = require('../src/server');

async function callApi(db, { method, urlPath, token, body }) {
  const headers = {};
  if (token) headers.authorization = `Bearer ${token}`;
  return dispatchRequest(db, { method, urlPath, headers, body: body || {} });
}

async function setupUsersAndBooking(db) {
  // Create driver & rider using devOtp returned in test mode
  const d1 = await callApi(db, { method: 'POST', urlPath: '/api/auth/request-otp', body: { phone: '9876543210' } });
  const dRes = await callApi(db, { method: 'POST', urlPath: '/api/auth/verify-otp', body: { phone: '9876543210', otp: d1.payload.devOtp } });
  const driverToken = dRes.payload.token;
  await callApi(db, { method: 'PUT', urlPath: '/api/users/me', token: driverToken, body: { name: 'राजेश ड्राइवर', acceptTerms: true } });

  const r1 = await callApi(db, { method: 'POST', urlPath: '/api/auth/request-otp', body: { phone: '9876543211' } });
  const rRes = await callApi(db, { method: 'POST', urlPath: '/api/auth/verify-otp', body: { phone: '9876543211', otp: r1.payload.devOtp } });
  const riderToken = rRes.payload.token;
  await callApi(db, { method: 'PUT', urlPath: '/api/users/me', token: riderToken, body: { name: 'अमित यात्री', acceptTerms: true } });

  // Create outsider
  const o1 = await callApi(db, { method: 'POST', urlPath: '/api/auth/request-otp', body: { phone: '9876543212' } });
  const oRes = await callApi(db, { method: 'POST', urlPath: '/api/auth/verify-otp', body: { phone: '9876543212', otp: o1.payload.devOtp } });
  const outsiderToken = oRes.payload.token;

  // Driver offers ride & Rider books
  const rideRes = await callApi(db, {
    method: 'POST',
    urlPath: '/api/rides',
    token: driverToken,
    body: {
      originName: 'चारबाग',
      originLat: 26.8318,
      originLng: 80.9191,
      destName: 'बाराबंकी',
      destLat: 26.9277,
      destLng: 81.1835,
      vehicleType: 'car',
      totalSeats: 3,
      departureTime: new Date(Date.now() + 3600 * 1000).toISOString(),
    },
  });
  const rideId = rideRes.payload.ride.id;

  const bookRes = await callApi(db, {
    method: 'POST',
    urlPath: `/api/rides/${rideId}/book`,
    token: riderToken,
    body: { pickupName: 'चारबाग', dropName: 'बाराबंकी', seats: 1 },
  });
  return { driverToken, riderToken, outsiderToken, rideId, booking: bookRes.payload.booking };
}

test('Ride accept -> wrong OTP blocked -> right OTP starts -> complete returns paymentSummary -> cash-confirm', async () => {
  const db = createDatabase(':memory:');
  seedInitialConfig(db);
  const { driverToken, riderToken, booking } = await setupUsersAndBooking(db);

  // Driver accepts
  const acc = await callApi(db, {
    method: 'POST',
    urlPath: `/api/ride-bookings/${booking.id}/accept`,
    token: driverToken,
  });
  assert.equal(acc.status, 200);
  assert.equal(acc.payload.booking.status, 'payment_pending');

  // Wrong OTP must be rejected
  await assert.rejects(
    () => callApi(db, {
      method: 'POST',
      urlPath: `/api/ride-bookings/${booking.id}/start`,
      token: driverToken,
      body: { otp: '0000' },
    }),
    (err) => err.status === 400
  );

  // Rider sees startOtp, tells driver
  const listRider = await callApi(db, { method: 'GET', urlPath: '/api/ride-bookings', token: riderToken });
  const startOtp = listRider.payload.bookings[0].startOtp;
  assert.ok(startOtp && startOtp.length === 4);

  // Driver does NOT see startOtp in their list
  const listDriver = await callApi(db, { method: 'GET', urlPath: '/api/ride-bookings', token: driverToken });
  assert.equal(listDriver.payload.bookings[0].startOtp, undefined);

  // Driver starts ride with exact OTP directly from payment_pending
  const started = await callApi(db, {
    method: 'POST',
    urlPath: `/api/ride-bookings/${booking.id}/start`,
    token: driverToken,
    body: { otp: startOtp },
  });
  assert.equal(started.status, 200);
  assert.equal(started.payload.booking.status, 'in_progress');

  // Driver completes ride -> gets paymentSummary
  const done = await callApi(db, {
    method: 'POST',
    urlPath: `/api/ride-bookings/${booking.id}/complete`,
    token: driverToken,
  });
  assert.equal(done.status, 200);
  assert.equal(done.payload.booking.status, 'completed');
  assert.ok(done.payload.paymentSummary.totalAmount > 0);
  assert.equal(done.payload.paymentSummary.paymentStatus, 'unpaid');

  // Driver confirms cash collected
  const cashOk = await callApi(db, {
    method: 'POST',
    urlPath: '/api/payments/cash-confirm',
    token: driverToken,
    body: { bookingType: 'ride', bookingId: booking.id },
  });
  assert.equal(cashOk.status, 200);
  assert.equal(cashOk.payload.paymentStatus, 'paid');
});

test('WebRTC in-app voice call signaling: start -> incoming -> answer -> ICE -> end + 403 privacy', async () => {
  const db = createDatabase(':memory:');
  seedInitialConfig(db);
  const { driverToken, riderToken, outsiderToken, booking } = await setupUsersAndBooking(db);

  // Rider starts voice call to driver
  const startRes = await callApi(db, {
    method: 'POST',
    urlPath: '/api/calls/start',
    token: riderToken,
    body: { bookingType: 'ride', bookingId: booking.id, offerSdp: 'v=0\r\noffer-sdp' },
  });
  assert.equal(startRes.status, 201);
  const callId = startRes.payload.call.id;

  // Driver polls incoming and sees ringing call
  const incRes = await callApi(db, { method: 'GET', urlPath: '/api/calls/incoming', token: driverToken });
  assert.equal(incRes.status, 200);
  assert.equal(incRes.payload.call.id, callId);
  assert.equal(incRes.payload.call.offerSdp, 'v=0\r\noffer-sdp');

  // Outsider blocked with 403
  await assert.rejects(
    () => callApi(db, { method: 'GET', urlPath: `/api/calls/${callId}/state`, token: outsiderToken }),
    (err) => err.status === 403
  );

  // Rider pushes ICE candidate; Driver answers
  await callApi(db, {
    method: 'POST',
    urlPath: `/api/calls/${callId}/ice`,
    token: riderToken,
    body: { candidate: { candidate: 'candidate:1', sdpMid: '0', sdpMLineIndex: 0 } },
  });

  const ansRes = await callApi(db, {
    method: 'POST',
    urlPath: `/api/calls/${callId}/answer`,
    token: driverToken,
    body: { answerSdp: 'v=0\r\nanswer-sdp' },
  });
  assert.equal(ansRes.status, 200);
  assert.equal(ansRes.payload.status, 'active');

  // Driver reads Rider ICE candidate
  const dState = await callApi(db, { method: 'GET', urlPath: `/api/calls/${callId}/state?since=0`, token: driverToken });
  assert.equal(dState.payload.status, 'active');
  assert.equal(dState.payload.candidates.length, 1);

  // Rider sees answerSdp
  const rState = await callApi(db, { method: 'GET', urlPath: `/api/calls/${callId}/state?since=0`, token: riderToken });
  assert.equal(rState.payload.answerSdp, 'v=0\r\nanswer-sdp');

  // Driver ends call
  const endRes = await callApi(db, { method: 'POST', urlPath: `/api/calls/${callId}/end`, token: driverToken });
  assert.equal(endRes.status, 200);
  assert.equal(endRes.payload.status, 'ended');
});
