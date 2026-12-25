'use strict';

const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const config = require('../config');

let backupTimer = null;
let backupInFlight = null;
let dirty = false;
let lastBackupAt = null;
let lastBackupError = null;
let lastRestoreStatus = 'not_configured';

function isConfigured() {
  return Boolean(config.supabase?.url && config.supabase?.serviceRoleKey);
}

function getStatus() {
  return {
    configured: isConfigured(),
    bucket: config.supabase?.bucket || 'chalogo-db',
    restoreStatus: lastRestoreStatus,
    lastBackupAt,
    lastBackupError,
  };
}

function authHeaders(extra = {}) {
  return {
    apikey: config.supabase.serviceRoleKey,
    Authorization: `Bearer ${config.supabase.serviceRoleKey}`,
    ...extra,
  };
}

async function ensurePrivateBucket(fetchImpl = fetch) {
  const url = `${config.supabase.url}/storage/v1/bucket`;
  const res = await fetchImpl(url, {
    method: 'POST',
    headers: authHeaders({ 'Content-Type': 'application/json' }),
    body: JSON.stringify({
      id: config.supabase.bucket,
      name: config.supabase.bucket,
      public: false,
    }),
  });
  // 200/201 created, 400/409 already exists
  if (!res.ok && res.status !== 409 && res.status !== 400) {
    const txt = await res.text().catch(() => '');
    throw new Error(`Supabase bucket error (${res.status}): ${txt.slice(0, 180)}`);
  }
}

/**
 * Downloads the latest SQLite database snapshot from the private Supabase Storage bucket
 * BEFORE opening SQLite on server startup, so Render Free deploys/restarts never lose data!
 */
async function restoreDatabaseFromSupabase(dbPath = config.dbPath, fetchImpl = fetch) {
  if (!isConfigured()) {
    lastRestoreStatus = 'not_configured';
    return { restored: false, reason: 'not_configured' };
  }
  if (dbPath === ':memory:') {
    lastRestoreStatus = 'memory_db';
    return { restored: false, reason: 'memory_db' };
  }
  try {
    await ensurePrivateBucket(fetchImpl);
    const objUrl = `${config.supabase.url}/storage/v1/object/${config.supabase.bucket}/${config.supabase.objectPath}`;
    const res = await fetchImpl(objUrl, {
      method: 'GET',
      headers: authHeaders(),
    });
    if (res.status === 404 || res.status === 400) {
      lastRestoreStatus = 'empty_bucket_fresh_db';
      console.log('ℹ️ Supabase DB snapshot not found yet — starting fresh and will auto-save.');
      return { restored: false, reason: 'not_found' };
    }
    if (!res.ok) {
      const txt = await res.text().catch(() => '');
      throw new Error(`Download failed (${res.status}): ${txt.slice(0, 180)}`);
    }
    const buf = Buffer.from(await res.arrayBuffer());
    if (buf.length < 4096 || buf.subarray(0, 15).toString('utf8') !== 'SQLite format 3') {
      throw new Error('Downloaded object is not a valid SQLite database');
    }
    fs.mkdirSync(path.dirname(dbPath), { recursive: true });
    // Remove stale WAL/SHM files before restoring clean snapshot
    for (const suffix of ['-wal', '-shm']) {
      try { fs.unlinkSync(`${dbPath}${suffix}`); } catch (_) {}
    }
    const tmpPath = `${dbPath}.restore_tmp`;
    fs.writeFileSync(tmpPath, buf);
    fs.renameSync(tmpPath, dbPath);
    lastRestoreStatus = 'restored';
    console.log(`✅ Restored permanent ChaloGo database from Supabase (${(buf.length / 1024).toFixed(1)} KB)`);
    return { restored: true, bytes: buf.length };
  } catch (err) {
    lastRestoreStatus = 'restore_error';
    lastBackupError = err.message;
    console.error('[Supabase Restore Error]', err.message);
    return { restored: false, reason: err.message };
  }
}

/**
 * Safely snapshots the live SQLite DB using `VACUUM INTO` (consistent even under WAL mode)
 * and uploads it atomically (`x-upsert: true`) to the private Supabase Storage bucket.
 */
async function backupDatabaseToSupabase(db, fetchImpl = fetch) {
  if (!isConfigured() || !db) return { ok: false, reason: 'not_configured' };
  if (backupInFlight) {
    dirty = true;
    return backupInFlight;
  }

  const tmpSnapshot = path.join(os.tmpdir(), `chalogo_snap_${Date.now()}.sqlite`);
  backupInFlight = (async () => {
    try {
      dirty = false;
      try { fs.unlinkSync(tmpSnapshot); } catch (_) {}
      const escaped = tmpSnapshot.replace(/'/g, "''");
      db.exec(`VACUUM INTO '${escaped}';`);
      const buf = fs.readFileSync(tmpSnapshot);
      const objUrl = `${config.supabase.url}/storage/v1/object/${config.supabase.bucket}/${config.supabase.objectPath}`;
      const res = await fetchImpl(objUrl, {
        method: 'POST',
        headers: authHeaders({
          'Content-Type': 'application/octet-stream',
          'x-upsert': 'true',
          'Cache-Control': 'no-cache',
        }),
        body: buf,
      });
      if (!res.ok) {
        const txt = await res.text().catch(() => '');
        throw new Error(`Upload failed (${res.status}): ${txt.slice(0, 180)}`);
      }
      lastBackupAt = new Date().toISOString();
      lastBackupError = null;
      return { ok: true, bytes: buf.length, lastBackupAt };
    } catch (err) {
      lastBackupError = err.message;
      console.error('[Supabase Backup Error]', err.message);
      return { ok: false, error: err.message };
    } finally {
      try { fs.unlinkSync(tmpSnapshot); } catch (_) {}
      backupInFlight = null;
      if (dirty) scheduleBackup(db, 1500, fetchImpl);
    }
  })();

  return backupInFlight;
}

function scheduleBackup(db, delayMs = 2000, fetchImpl = fetch) {
  if (!isConfigured() || !db) return;
  dirty = true;
  if (backupTimer) return;
  backupTimer = setTimeout(async () => {
    backupTimer = null;
    await backupDatabaseToSupabase(db, fetchImpl);
  }, delayMs);
  if (typeof backupTimer.unref === 'function') backupTimer.unref();
}

async function flushBackupNow(db, fetchImpl = fetch) {
  if (backupTimer) {
    clearTimeout(backupTimer);
    backupTimer = null;
  }
  if (!isConfigured() || !db) return;
  await backupDatabaseToSupabase(db, fetchImpl);
}

module.exports = {
  isConfigured,
  getStatus,
  restoreDatabaseFromSupabase,
  backupDatabaseToSupabase,
  scheduleBackup,
  flushBackupNow,
};
