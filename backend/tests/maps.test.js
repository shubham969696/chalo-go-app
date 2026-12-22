'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { createDatabase } = require('../src/db');
const { dispatchRequest } = require('../src/server');
const { decodePolyline } = require('../src/routes/maps');

test('Google Maps proxy decodes encoded polyline accurately', () => {
  const pts = decodePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@');
  assert.equal(pts.length, 3);
  assert.ok(Math.abs(pts[0].lat - 38.5) < 0.001);
  assert.ok(Math.abs(pts[0].lng - -120.2) < 0.001);
});

test('Health endpoint reports googleMapsConfigured boolean without leaking key', async () => {
  const db = createDatabase(':memory:');
  try {
    const res = await dispatchRequest(db, { method: 'GET', urlPath: '/api/health' });
    assert.equal(res.status, 200);
    assert.equal(typeof res.payload.googleMapsConfigured, 'boolean');
    assert.equal('googleMapsApiKey' in res.payload, false);
  } finally {
    db.close();
  }
});

test('Maps reverse rejects missing coordinates instead of treating null as 0,0', async () => {
  const db = createDatabase(':memory:');
  try {
    await assert.rejects(
      () => dispatchRequest(db, { method: 'GET', urlPath: '/api/maps/reverse' }),
      (err) => err && err.status === 400 && err.code === 'invalid_coordinates',
    );
  } finally {
    db.close();
  }
});

test('Maps autocomplete returns empty list safely for short query', async () => {
  const db = createDatabase(':memory:');
  try {
    const res = await dispatchRequest(db, { method: 'GET', urlPath: '/api/maps/autocomplete?q=a' });
    assert.equal(res.status, 200);
    assert.equal(res.payload.ok, true);
    assert.deepEqual(res.payload.predictions, []);
  } finally {
    db.close();
  }
});
