'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const config = require('../src/config');
const { createDatabase, seedInitialConfig } = require('../src/db');
const { dispatchRequest } = require('../src/server');

async function callApi(db, { method, urlPath, token, body }) {
  const headers = {};
  if (token) headers.authorization = `Bearer ${token}`;
  return dispatchRequest(db, { method, urlPath, headers, body: body || {} });
}

test('Admin Panel login, overview, user block, KYC review, dispute resolve, broadcast & live fare update', async () => {
  config.admin.email = 'admin@chalogo.test';
  config.admin.password = 'SuperSecret123!';
  const db = createDatabase(':memory:');
  seedInitialConfig(db);

  // Create regular user & upload KYC doc + dispute
  const r1 = await callApi(db, { method: 'POST', urlPath: '/api/auth/request-otp', body: { phone: '9988776655' } });
  const uRes = await callApi(db, { method: 'POST', urlPath: '/api/auth/verify-otp', body: { phone: '9988776655', otp: r1.payload.devOtp } });
  const userToken = uRes.payload.token;
  const userId = uRes.payload.user.id;
  await callApi(db, { method: 'PUT', urlPath: '/api/users/me', token: userToken, body: { name: 'अमित कुमार', acceptTerms: true } });

  const docRes = await callApi(db, {
    method: 'POST',
    urlPath: '/api/users/documents',
    token: userToken,
    body: { docType: 'driving_license', docNumber: 'UP321234567890' },
  });
  const docId = docRes.payload.document.id;

  const dispRes = await callApi(db, {
    method: 'POST',
    urlPath: '/api/disputes',
    token: userToken,
    body: { category: 'safety', description: 'टेस्ट शिकायत' },
  });
  const dispId = dispRes.payload.id;

  // Regular user must get 403 on admin endpoints
  await assert.rejects(
    () => callApi(db, { method: 'GET', urlPath: '/api/admin/overview', token: userToken }),
    (e) => e.status === 403
  );

  // Admin wrong password rejected
  await assert.rejects(
    () => callApi(db, { method: 'POST', urlPath: '/api/admin/login', body: { email: 'admin@chalogo.test', password: 'wrong' } }),
    (e) => e.status === 401
  );

  // Admin real login works
  const loginRes = await callApi(db, {
    method: 'POST',
    urlPath: '/api/admin/login',
    body: { email: 'admin@chalogo.test', password: 'SuperSecret123!' },
  });
  assert.equal(loginRes.status, 200);
  const adminToken = loginRes.payload.token;

  // Overview KPIs
  const ov = await callApi(db, { method: 'GET', urlPath: '/api/admin/overview', token: adminToken });
  assert.equal(ov.payload.metrics.totalUsers, 1);
  assert.equal(ov.payload.metrics.pendingKyc, 1);
  assert.equal(ov.payload.metrics.openDisputes, 1);

  // Verify KYC doc
  const kycOk = await callApi(db, {
    method: 'POST',
    urlPath: `/api/admin/kyc/${docId}/review`,
    token: adminToken,
    body: { status: 'verified' },
  });
  assert.equal(kycOk.payload.status, 'verified');

  // Resolve dispute
  const dOk = await callApi(db, {
    method: 'POST',
    urlPath: `/api/admin/disputes/${dispId}/resolve`,
    token: adminToken,
    body: { status: 'resolved', resolutionNote: 'हल किया गया' },
  });
  assert.equal(dOk.payload.status, 'resolved');

  // Broadcast announcement with banner image
  const bc = await callApi(db, {
    method: 'POST',
    urlPath: '/api/admin/broadcast',
    token: adminToken,
    body: {
      title: 'नमस्ते!',
      body: 'नया अपडेट लाइव है।',
      imageUrl: 'data:image/jpeg;base64,/9j/4AAQSkZJRg==',
    },
  });
  assert.equal(bc.status, 201);
  const notifs = await callApi(db, { method: 'GET', urlPath: '/api/notifications', token: userToken });
  const bcNotif = notifs.payload.notifications.find((n) => n.title === 'नमस्ते!');
  assert.ok(bcNotif);
  assert.equal(bcNotif.data.imageUrl, 'data:image/jpeg;base64,/9j/4AAQSkZJRg==');

  // User swipe-dismiss broadcast hides it for that user
  const dismissRes = await callApi(db, { method: 'DELETE', urlPath: `/api/notifications/${bcNotif.id}`, token: userToken });
  assert.equal(dismissRes.status, 200);
  const afterDismiss = await callApi(db, { method: 'GET', urlPath: '/api/notifications', token: userToken });
  assert.equal(afterDismiss.payload.notifications.some((n) => n.id === bcNotif.id), false);

  // Admin can permanently delete broadcast
  const delBc = await callApi(db, { method: 'DELETE', urlPath: `/api/admin/broadcasts/${bcNotif.id}`, token: adminToken });
  assert.equal(delBc.status, 200);
  const bcList = await callApi(db, { method: 'GET', urlPath: '/api/admin/broadcasts', token: adminToken });
  assert.equal(bcList.payload.broadcasts.some((n) => n.id === bcNotif.id), false);

  // Home Banners CRUD + public feed
  const bAdd = await callApi(db, {
    method: 'POST',
    urlPath: '/api/admin/banners',
    token: adminToken,
    body: {
      title: 'होली ऑफर',
      subtitle: '20% छूट',
      imageUrl: 'https://example.com/banner.jpg',
      actionType: 'bike_ride',
      sortOrder: 1,
    },
  });
  assert.equal(bAdd.status, 201);
  const bannerId = bAdd.payload.banner.id;
  const pubBanners = await callApi(db, { method: 'GET', urlPath: '/api/home/banners' });
  assert.equal(pubBanners.status, 200);
  assert.equal(pubBanners.payload.banners.length, 1);
  assert.equal(pubBanners.payload.banners[0].actionType, 'bike_ride');
  await callApi(db, { method: 'POST', urlPath: `/api/admin/banners/${bannerId}/toggle`, token: adminToken, body: { isActive: false } });
  const pubAfterToggle = await callApi(db, { method: 'GET', urlPath: '/api/home/banners' });
  assert.equal(pubAfterToggle.payload.banners.length, 0);
  await callApi(db, { method: 'DELETE', urlPath: `/api/admin/banners/${bannerId}`, token: adminToken });

  // DigiLocker status honest check when unconfigured
  const dlStatus = await callApi(db, { method: 'GET', urlPath: '/api/kyc/digilocker/status', token: userToken });
  assert.equal(dlStatus.status, 200);
  assert.equal(dlStatus.payload.configured, false);
  await assert.rejects(
    () => callApi(db, { method: 'POST', urlPath: '/api/kyc/digilocker/authorize', token: userToken }),
    (e) => e.status === 503
  );

  // Update live fare rule & confirm /api/fares/quote reflects it immediately
  const setRes = await callApi(db, {
    method: 'POST',
    urlPath: '/api/admin/settings',
    token: adminToken,
    body: { commissionRate: 0.12, ride: { baseFare: 30, perKmByVehicle: { mini: 8 } } },
  });
  assert.equal(setRes.status, 200);
  const qRes = await callApi(db, {
    method: 'POST',
    urlPath: '/api/fares/quote',
    body: { serviceType: 'ride', distanceKm: 10, vehicleType: 'mini' },
  });
  assert.equal(qRes.payload.quote.baseFare, 30);
  assert.equal(qRes.payload.quote.distanceCharge, 80);

  // Public /api/fares/config returns live Admin fare settings for all app screens
  const fcRes = await callApi(db, { method: 'GET', urlPath: '/api/fares/config' });
  assert.equal(fcRes.status, 200);
  assert.equal(fcRes.payload.fare.commissionRate, 0.12);
  assert.equal(fcRes.payload.fare.ride.baseFare, 30);
  assert.equal(fcRes.payload.fare.ride.perKmByVehicle.mini, 8);

  // Block user revokes access
  const blk = await callApi(db, {
    method: 'POST',
    urlPath: `/api/admin/users/${userId}/status`,
    token: adminToken,
    body: { status: 'blocked' },
  });
  assert.equal(blk.payload.status, 'blocked');
});
