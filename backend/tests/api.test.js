'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { createDatabase, seedInitialConfig } = require('../src/db');
const { dispatchRequest } = require('../src/server');
const { HttpError } = require('../src/utils/http');
const { calculateRideFare } = require('../src/utils/fare');

async function startTestServer() {
  const db = createDatabase(':memory:');
  seedInitialConfig(db);

  async function req(method, path, { body, token, headers = {} } = {}) {
    const normalizedHeaders = {};
    for (const [k, v] of Object.entries(headers)) {
      normalizedHeaders[k.toLowerCase()] = v;
    }
    if (token) normalizedHeaders.authorization = `Bearer ${token}`;
    try {
      const res = await dispatchRequest(db, {
        method,
        urlPath: path,
        headers: normalizedHeaders,
        body: body ?? {},
      });
      return { status: res.status, json: res.payload };
    } catch (err) {
      if (err instanceof HttpError) {
        return {
          status: err.status,
          json: { ok: false, error: { code: err.code, message: err.message } },
        };
      }
      throw err;
    }
  }

  return { db, req, close: async () => db.close() };
}

async function loginWithOtp(req, phone, name) {
  const r1 = await req('POST', '/api/auth/request-otp', { body: { phone } });
  assert.equal(r1.status, 200);
  assert.ok(r1.json.devOtp);

  const r2 = await req('POST', '/api/auth/verify-otp', {
    body: { phone, otp: r1.json.devOtp, name },
  });
  assert.equal(r2.status, 200);
  assert.ok(r2.json.token);
  return { token: r2.json.token, user: r2.json.user };
}

test('Fare breakdown accurately splits customer total, 10% commission, and provider earning', () => {
  // Blueprint example: ₹200 subtotal, 10% commission = ₹20, provider = ₹180
  const calc = calculateRideFare({
    distanceKm: 20,
    detourKm: 0,
    vehicleType: 'suv', // 20 + 20*7.5 = 170; add 30 base check
    rules: { baseFare: 50, perKmByVehicle: { suv: 7.5 }, perDetourKm: 4, minFare: 30, maxFare: 2500 },
    commissionRate: 0.10,
    gstRate: 0,
    gatewayFeeRate: 0,
  });
  assert.equal(calc.totalAmount, 200);
  assert.equal(calc.commissionAmount, 20);
  assert.equal(calc.providerEarning, 180);
});

test('Full end-to-end Chalo Go flow: OTP login, Ride matching, Seat lock, Payment, Parcel OTP & Ledger', async () => {
  const { db, req, close } = await startTestServer();
  try {
    // 1. Health check
    const health = await req('GET', '/api/health');
    assert.equal(health.status, 200);
    assert.equal(health.json.ok, true);

    // 2. OTP Auth — wrong OTP fails, valid OTP logs in
    const otpReq = await req('POST', '/api/auth/request-otp', { body: { phone: '9876500001' } });
    assert.equal(otpReq.status, 200);
    const badVerify = await req('POST', '/api/auth/verify-otp', {
      body: { phone: '9876500001', otp: '000000' },
    });
    assert.equal(badVerify.status, 400);

    const driverAuth = await req('POST', '/api/auth/verify-otp', {
      body: { phone: '9876500001', otp: otpReq.json.devOtp, name: 'राजेश ड्राइवर' },
    });
    assert.equal(driverAuth.status, 200);
    const driverToken = driverAuth.json.token;

    // Update profile & accept terms
    const profRes = await req('PUT', '/api/users/me', {
      token: driverToken,
      body: { name: 'राजेश वर्मा', language: 'hi', acceptTerms: true },
    });
    assert.equal(profRes.status, 200);
    assert.equal(profRes.json.user.termsAccepted, true);

    // Register vehicle & KYC doc
    const vehRes = await req('POST', '/api/vehicles', {
      token: driverToken,
      body: {
        vehicleType: 'car',
        brandModel: 'Maruti Dzire',
        registrationNumber: 'UP32AB9999',
        seatCapacity: 3,
        parcelCapacityKg: 20,
      },
    });
    assert.equal(vehRes.status, 201);

    const docRes = await req('POST', '/api/users/documents', {
      token: driverToken,
      body: { docType: 'driving_license', docNumber: 'UP3220260001234' },
    });
    assert.equal(docRes.status, 201);
    assert.equal(docRes.json.document.docNumberMasked.endsWith('1234'), true);

    // 3. Driver Offers Ride: Lucknow (Charbagh) -> Barabanki via Chinhat
    const departure = new Date(Date.now() + 2 * 3600 * 1000).toISOString();
    const offerRes = await req('POST', '/api/rides', {
      token: driverToken,
      body: {
        vehicleId: vehRes.json.vehicle.id,
        vehicleType: 'car',
        originName: 'लखनऊ (चारबाग)',
        originLat: 26.8318,
        originLng: 80.9191,
        destName: 'बाराबंकी',
        destLat: 26.9277,
        destLng: 81.1835,
        departureTime: departure,
        totalSeats: 1, // Only 1 seat to verify double-booking prevention!
        stops: [{ name: 'चिनहट', lat: 26.8780, lng: 81.0315 }],
      },
    });
    assert.equal(offerRes.status, 201);
    const rideId = offerRes.json.ride.id;

    // 4. Route Matching checks
    // 4a. Forward corridor match (Chinhat -> Barabanki)
    const goodMatch = await req('POST', '/api/rides/search', {
      body: {
        pickupLat: 26.8790,
        pickupLng: 81.0320,
        dropLat: 26.9250,
        dropLng: 81.1800,
        departureTime: departure,
        seats: 1,
      },
    });
    assert.equal(goodMatch.status, 200);
    assert.equal(goodMatch.json.count, 1);
    assert.equal(goodMatch.json.matches[0].ride.id, rideId);
    assert.ok(goodMatch.json.matches[0].match.matchScore > 50);

    // 4b. Reverse direction must NOT match
    const reverseMatch = await req('POST', '/api/rides/search', {
      body: {
        pickupLat: 26.9277,
        pickupLng: 81.1835,
        dropLat: 26.8318,
        dropLng: 80.9191,
        departureTime: departure,
        seats: 1,
      },
    });
    assert.equal(reverseMatch.json.count, 0);

    // 4c. Far-away route (Kanpur -> Unnao) must NOT match
    const farMatch = await req('POST', '/api/rides/search', {
      body: {
        pickupLat: 26.4499,
        pickupLng: 80.3319,
        dropLat: 26.5393,
        dropLng: 80.4878,
        departureTime: departure,
        seats: 1,
      },
    });
    assert.equal(farMatch.json.count, 0);

    // 5. Double-booking prevention with 2 riders requesting the same 1 seat
    const rider1 = await loginWithOtp(req, '9876500002', 'प्रिया यात्री');
    const rider2 = await loginWithOtp(req, '9876500003', 'सोनू यात्री');

    const book1 = await req('POST', `/api/rides/${rideId}/book`, {
      token: rider1.token,
      body: { pickupName: 'चिनहट', pickupLat: 26.8780, pickupLng: 81.0315, dropName: 'बाराबंकी', dropLat: 26.9277, dropLng: 81.1835, seats: 1 },
    });
    assert.equal(book1.status, 201);
    const startOtp = book1.json.booking.startOtp;
    assert.ok(startOtp);

    const book2 = await req('POST', `/api/rides/${rideId}/book`, {
      token: rider2.token,
      body: { pickupName: 'चिनहट', pickupLat: 26.8780, pickupLng: 81.0315, dropName: 'बाराबंकी', dropLat: 26.9277, dropLng: 81.1835, seats: 1 },
    });
    assert.equal(book2.status, 201);

    // Driver accepts rider1 -> succeeds and locks last seat
    const acc1 = await req('POST', `/api/ride-bookings/${book1.json.booking.id}/accept`, { token: driverToken });
    assert.equal(acc1.status, 200);
    assert.equal(acc1.json.booking.status, 'payment_pending');

    // Driver accepts rider2 -> MUST fail with 409 seat_conflict
    const acc2 = await req('POST', `/api/ride-bookings/${book2.json.booking.id}/accept`, { token: driverToken });
    assert.equal(acc2.status, 409);

    // 6. Payment (idempotent) -> Start Ride (OTP) -> Complete -> Wallet Ledger credit
    const pay1 = await req('POST', '/api/payments/pay', {
      token: rider1.token,
      headers: { 'Idempotency-Key': 'pay-ride-test-1' },
      body: { bookingType: 'ride', bookingId: book1.json.booking.id, method: 'upi' },
    });
    assert.equal(pay1.status, 201);
    assert.equal(pay1.json.payment.status, 'captured');

    // Replay same idempotency key -> returns same payment
    const payDup = await req('POST', '/api/payments/pay', {
      token: rider1.token,
      headers: { 'Idempotency-Key': 'pay-ride-test-1' },
      body: { bookingType: 'ride', bookingId: book1.json.booking.id, method: 'upi' },
    });
    assert.equal(payDup.status, 200);
    assert.equal(payDup.json.idempotent, true);

    const startRes = await req('POST', `/api/ride-bookings/${book1.json.booking.id}/start`, {
      token: driverToken,
      body: { otp: startOtp },
    });
    assert.equal(startRes.status, 200);
    assert.equal(startRes.json.booking.status, 'in_progress');

    const compRes = await req('POST', `/api/ride-bookings/${book1.json.booking.id}/complete`, { token: driverToken });
    assert.equal(compRes.status, 200);
    assert.equal(compRes.json.booking.status, 'completed');

    // 7. Parcel System (prohibited declaration + route match + pickup OTP + delivery OTP)
    const badParcel = await req('POST', '/api/parcels', {
      token: rider1.token,
      body: {
        pickupName: 'चिनहट', pickupLat: 26.8780, pickupLng: 81.0315,
        dropName: 'बाराबंकी', dropLat: 26.9277, dropLng: 81.1835,
        receiverName: 'सुनील', receiverPhone: '9800001111',
        prohibitedConfirmed: false,
      },
    });
    assert.equal(badParcel.status, 400);

    const pclRes = await req('POST', '/api/parcels', {
      token: rider1.token,
      body: {
        pickupName: 'चिनहट', pickupLat: 26.8780, pickupLng: 81.0315,
        dropName: 'बाराबंकी', dropLat: 26.9277, dropLng: 81.1835,
        receiverName: 'सुनील', receiverPhone: '9800001111',
        parcelType: 'document', size: 'small', weightKg: 1.5, isFragile: true,
        prohibitedConfirmed: true,
      },
    });
    assert.equal(pclRes.status, 201);
    const parcelId = pclRes.json.parcel.id;
    const pickupOtp = pclRes.json.parcel.pickupOtp;
    const deliveryOtp = pclRes.json.parcel.deliveryOtp;

    // Sender pays parcel upfront (escrow)
    const pclPay = await req('POST', '/api/payments/pay', {
      token: rider1.token,
      body: { bookingType: 'parcel', bookingId: parcelId, method: 'upi' },
    });
    assert.equal(pclPay.status, 201);

    // Driver matches parcel along Lucknow -> Barabanki route
    const pclMatch = await req('POST', '/api/parcels/match-route', {
      body: { originLat: 26.8318, originLng: 80.9191, destLat: 26.9277, destLng: 81.1835, maxWeightKg: 10 },
    });
    assert.equal(pclMatch.json.count, 1);
    assert.equal(pclMatch.json.matches[0].parcel.id, parcelId);

    // Driver accepts parcel
    const pclAcc = await req('POST', `/api/parcels/${parcelId}/accept`, {
      token: driverToken,
      body: { capacityAndRulesConfirmed: true, rideId },
    });
    assert.equal(pclAcc.status, 200);

    // Pickup OTP & Delivery OTP verification
    const pclPick = await req('POST', `/api/parcels/${parcelId}/pickup`, {
      token: driverToken,
      body: { otp: pickupOtp, conditionNote: 'अच्छी पैकिंग में प्राप्त' },
    });
    assert.equal(pclPick.status, 200);
    assert.equal(pclPick.json.parcel.status, 'in_transit');

    const pclDel = await req('POST', `/api/parcels/${parcelId}/deliver`, {
      token: driverToken,
      body: { otp: deliveryOtp, conditionNote: 'सुरक्षित डिलीवर' },
    });
    assert.equal(pclDel.status, 200);
    assert.equal(pclDel.json.parcel.status, 'delivered');

    // Verify Driver Wallet Ledger has BOTH ride_earning & parcel_earning
    const wallet = await req('GET', '/api/wallet', { token: driverToken });
    assert.equal(wallet.status, 200);
    const expectedTotal = Math.round((book1.json.booking.providerEarning + pclRes.json.parcel.providerEarning) * 100) / 100;
    assert.equal(wallet.json.balance, expectedTotal);
    assert.equal(wallet.json.ledger.length, 2);

    // Verify audit logs recorded critical transitions
    const audits = db.prepare('SELECT COUNT(*) AS c FROM audit_logs').get().c;
    assert.ok(audits >= 6);
  } finally {
    await close();
  }
});
