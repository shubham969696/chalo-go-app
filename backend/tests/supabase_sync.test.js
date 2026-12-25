'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const config = require('../src/config');
const { createDatabase, seedInitialConfig } = require('../src/db');
const supabaseSync = require('../src/utils/supabase_sync');

test('Supabase Cloud Sync: atomic backup (VACUUM INTO) uploads SQLite and restores cleanly across restart', async () => {
  config.supabase.url = 'https://demo-proj.supabase.co';
  config.supabase.serviceRoleKey = 'test-service-role-key';
  config.supabase.bucket = 'chalogo-db';
  config.supabase.objectPath = 'chalo_go.sqlite';

  const store = new Map();
  const mockFetch = async (url, opts = {}) => {
    if (url.endsWith('/storage/v1/bucket')) {
      return { ok: true, status: 201, text: async () => '{}' };
    }
    if (opts.method === 'POST' && url.includes('/storage/v1/object/')) {
      store.set(url, Buffer.from(opts.body));
      return { ok: true, status: 200, text: async () => '{}' };
    }
    if ((opts.method || 'GET') === 'GET' && url.includes('/storage/v1/object/')) {
      const data = store.get(url);
      if (!data) return { ok: false, status: 404, text: async () => 'Not found' };
      return { ok: true, status: 200, arrayBuffer: async () => data };
    }
    return { ok: false, status: 500, text: async () => 'Unexpected call' };
  };

  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'cg-sync-'));
  const dbPath1 = path.join(dir, 'first.sqlite');
  const dbPath2 = path.join(dir, 'restarted.sqlite');

  // 1. Fresh DB with a registered user
  const db1 = createDatabase(dbPath1);
  seedInitialConfig(db1);
  const now = new Date().toISOString();
  db1.prepare(`
    INSERT INTO users (id, phone, name, email, language, role_flags, is_admin, status, terms_accepted_at, privacy_accepted_at, created_at, updated_at)
    VALUES ('u-perm-1', '+919876543210', 'सुरेश यादव', 'suresh@gmail.com', 'hi', 'rider', 0, 'active', ?, ?, ?, ?)
  `).run(now, now, now, now);

  // 2. Backup snapshot to mock Supabase Storage
  const up = await supabaseSync.backupDatabaseToSupabase(db1, mockFetch);
  assert.equal(up.ok, true);
  assert.ok(up.bytes > 8000);
  db1.close();

  // 3. Simulate Render restart with empty disk -> restore from Supabase!
  const restored = await supabaseSync.restoreDatabaseFromSupabase(dbPath2, mockFetch);
  assert.equal(restored.restored, true);
  assert.equal(restored.bytes, up.bytes);

  // 4. Open restored DB and verify user survived intact!
  const db2 = createDatabase(dbPath2);
  const row = db2.prepare('SELECT id, name, email, phone FROM users WHERE id = ?').get('u-perm-1');
  assert.equal(row.name, 'सुरेश यादव');
  assert.equal(row.email, 'suresh@gmail.com');
  assert.equal(row.phone, '+919876543210');
  db2.close();

  fs.rmSync(dir, { recursive: true, force: true });
  config.supabase.url = '';
  config.supabase.serviceRoleKey = '';
});
