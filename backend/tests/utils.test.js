'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { createDatabase } = require('../src/db');
const { dispatchRequest } = require('../src/server');

test('IFSC endpoint rejects malformed code with 400 invalid_ifsc', async () => {
  const db = createDatabase(':memory:');
  try {
    await assert.rejects(
      () => dispatchRequest(db, { method: 'GET', urlPath: '/api/utils/ifsc/BAD123' }),
      (err) => err && err.status === 400 && err.code === 'invalid_ifsc',
    );
  } finally {
    db.close();
  }
});

test('PIN code endpoint rejects malformed PIN with 400 invalid_pincode', async () => {
  const db = createDatabase(':memory:');
  try {
    await assert.rejects(
      () => dispatchRequest(db, { method: 'GET', urlPath: '/api/utils/pincode/1234' }),
      (err) => err && err.status === 400 && err.code === 'invalid_pincode',
    );
  } finally {
    db.close();
  }
});

test('Health endpoint reports geoapifyConfigured boolean without leaking key', async () => {
  const db = createDatabase(':memory:');
  try {
    const res = await dispatchRequest(db, { method: 'GET', urlPath: '/api/health' });
    assert.equal(res.status, 200);
    assert.equal(typeof res.payload.geoapifyConfigured, 'boolean');
    assert.equal('geoapifyApiKey' in res.payload, false);
  } finally {
    db.close();
  }
});
