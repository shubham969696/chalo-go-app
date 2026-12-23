'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { createDatabase } = require('../src/db');
const { dispatchRequest } = require('../src/server');

async function authUser(db, phone, name, gender = 'male') {
  const reqOtp = await dispatchRequest(db, {
    method: 'POST',
    urlPath: '/api/auth/request-otp',
    body: { phone },
  });
  const ver = await dispatchRequest(db, {
    method: 'POST',
    urlPath: '/api/auth/verify-otp',
    body: { phone, otp: reqOtp.payload.devOtp, name },
  });
  const token = ver.payload.token;
  await dispatchRequest(db, {
    method: 'PUT',
    urlPath: '/api/users/me',
    headers: { authorization: `Bearer ${token}` },
    body: { name, gender, acceptTerms: true },
  });
  return { token, userId: ver.payload.user.id };
}

test('New ride broadcasts notification to all users; accept auto-sends chat welcome & enforces privacy', async () => {
  const db = createDatabase(':memory:');
  try {
    const driver = await authUser(db, '9876500001', 'अमित', 'male');
    const rider = await authUser(db, '9876500002', 'प्रिया', 'female');
    const bystander = await authUser(db, '9876500003', 'राहुल', 'male');

    // Driver offers a ride -> should broadcast notification to ALL users
    const rideRes = await dispatchRequest(db, {
      method: 'POST',
      urlPath: '/api/rides',
      headers: { authorization: `Bearer ${driver.token}` },
      body: {
        originName: 'Charbagh',
        originLat: 26.8318,
        originLng: 80.9191,
        destName: 'Barabanki',
        destLat: 26.9277,
        destLng: 81.1835,
        vehicleType: 'car',
        totalSeats: 3,
      },
    });
    assert.equal(rideRes.status, 201);
    const rideId = rideRes.payload.ride.id;

    // Bystander receives broadcast notification!
    const notifs = await dispatchRequest(db, {
      method: 'GET',
      urlPath: '/api/notifications',
      headers: { authorization: `Bearer ${bystander.token}` },
    });
    assert.equal(notifs.status, 200);
    assert.ok(notifs.payload.unreadCount >= 1);
    assert.equal(notifs.payload.notifications[0].type, 'new_ride');
    assert.equal(notifs.payload.notifications[0].isBroadcast, true);

    // Rider books ride
    const bookRes = await dispatchRequest(db, {
      method: 'POST',
      urlPath: `/api/rides/${rideId}/book`,
      headers: { authorization: `Bearer ${rider.token}` },
      body: {
        pickupName: 'Charbagh',
        pickupLat: 26.8318,
        pickupLng: 80.9191,
        dropName: 'Barabanki',
        dropLat: 26.9277,
        dropLng: 81.1835,
        seats: 1,
      },
    });
    assert.equal(bookRes.status, 201);
    const bookingId = bookRes.payload.booking.id;

    // Driver accepts -> auto-sends warm Hindi welcome message into chat
    const acc = await dispatchRequest(db, {
      method: 'POST',
      urlPath: `/api/ride-bookings/${bookingId}/accept`,
      headers: { authorization: `Bearer ${driver.token}` },
    });
    assert.equal(acc.status, 200);
    assert.equal(acc.payload.booking.driver.phone, '+919876500001');
    assert.equal(acc.payload.booking.rider.phone, '+919876500002');

    // Chat includes auto welcome message
    const chatRes = await dispatchRequest(db, {
      method: 'GET',
      urlPath: `/api/chat/ride/${bookingId}`,
      headers: { authorization: `Bearer ${rider.token}` },
    });
    assert.equal(chatRes.status, 200);
    assert.equal(chatRes.payload.messages.length, 1);
    assert.equal(chatRes.payload.messages[0].isSystem, true);
    assert.equal(chatRes.payload.otherParty.phone, '+919876500001');

    // Bystander blocked from reading chat
    await assert.rejects(
      () => dispatchRequest(db, {
        method: 'GET',
        urlPath: `/api/chat/ride/${bookingId}`,
        headers: { authorization: `Bearer ${bystander.token}` },
      }),
      (err) => err && err.status === 403,
    );

    // Rider replies in chat -> driver notified
    const msgRes = await dispatchRequest(db, {
      method: 'POST',
      urlPath: `/api/chat/ride/${bookingId}`,
      headers: { authorization: `Bearer ${rider.token}` },
      body: { message: 'मैं गेट नंबर 2 पर खड़ी हूँ' },
    });
    assert.equal(msgRes.status, 201);

    const driverNotifs = await dispatchRequest(db, {
      method: 'GET',
      urlPath: '/api/notifications',
      headers: { authorization: `Bearer ${driver.token}` },
    });
    assert.ok(driverNotifs.payload.notifications.some((n) => n.type === 'chat_message'));
  } finally {
    db.close();
  }
});

test('Email OTP login requires 10-digit phone and stores name + gender', async () => {
  const db = createDatabase(':memory:');
  try {
    const send = await dispatchRequest(db, {
      method: 'POST',
      urlPath: '/api/auth/email-otp/send',
      body: { email: 'user@gmail.com' },
    });
    assert.equal(send.status, 200);
    assert.match(send.payload.devOtp, /^\d{6}$/);

    // Reject missing phone for new account
    await assert.rejects(
      () => dispatchRequest(db, {
        method: 'POST',
        urlPath: '/api/auth/email-otp/verify',
        body: { email: 'user@gmail.com', otp: send.payload.devOtp, name: 'रोहित', gender: 'male' },
      }),
      (err) => err && err.status === 400 && err.code === 'phone_required',
    );

    // Succeed with mandatory phone + name + gender
    const ver = await dispatchRequest(db, {
      method: 'POST',
      urlPath: '/api/auth/email-otp/verify',
      body: {
        email: 'user@gmail.com',
        otp: send.payload.devOtp,
        phone: '9999911111',
        name: 'रोहित शर्मा',
        gender: 'male',
      },
    });
    assert.equal(ver.status, 200);
    assert.equal(ver.payload.user.phone, '+919999911111');
    assert.equal(ver.payload.user.gender, 'male');
    assert.equal(ver.payload.user.email, 'user@gmail.com');
  } finally {
    db.close();
  }
});
