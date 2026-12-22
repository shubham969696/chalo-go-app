'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const config = require('../src/config');
const { dispatchRequest } = require('../src/server');
const { createDatabase } = require('../src/db');

test('GET /api/app/version returns valid update metadata for in-app updater', async () => {
  const db = createDatabase(':memory:');
  const prev = { ...config.appUpdate };
  try {
    config.appUpdate.latestVersion = '1.0.2';
    config.appUpdate.latestBuild = 3;
    config.appUpdate.forceUpdate = false;
    config.appUpdate.apkUrl = 'https://github.com/shubham969696/chalo-go-app/releases/latest/download/app-release.apk';
    config.appUpdate.releaseNotes = 'Live map & Figma redesign';

    const res = await dispatchRequest(db, { method: 'GET', urlPath: '/api/app/version' });
    assert.equal(res.status, 200);
    assert.equal(res.payload.ok, true);
    assert.equal(res.payload.latestVersion, '1.0.2');
    assert.equal(res.payload.latestBuild, 3);
    assert.equal(res.payload.apkUrl.endsWith('.apk'), true);
  } finally {
    Object.assign(config.appUpdate, prev);
    db.close();
  }
});
