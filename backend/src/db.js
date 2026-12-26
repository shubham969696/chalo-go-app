'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { DatabaseSync } = require('node:sqlite');
const config = require('./config');

let dbInstance = null;

function createDatabase(dbPath = config.dbPath) {
  if (dbPath !== ':memory:') {
    fs.mkdirSync(path.dirname(dbPath), { recursive: true });
  }

  const db = new DatabaseSync(dbPath);
  db.exec('PRAGMA foreign_keys = ON;');
  db.exec('PRAGMA journal_mode = WAL;');

  db.exec(`
    -- 1. Users (one account can switch roles: rider, driver, sender, carrier, admin)
    CREATE TABLE IF NOT EXISTS users (
      id TEXT PRIMARY KEY,
      phone TEXT UNIQUE NOT NULL,
      name TEXT,
      email TEXT,
      photo_url TEXT,
      language TEXT NOT NULL DEFAULT 'hi',
      role_flags TEXT NOT NULL DEFAULT 'rider,sender',
      is_admin INTEGER NOT NULL DEFAULT 0,
      status TEXT NOT NULL DEFAULT 'active', -- active | blocked | suspended
      terms_accepted_at TEXT,
      privacy_accepted_at TEXT,
      rating_avg REAL NOT NULL DEFAULT 5.0,
      rating_count INTEGER NOT NULL DEFAULT 0,
      wallet_balance REAL NOT NULL DEFAULT 0.0,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

    -- OTP verification records
    CREATE TABLE IF NOT EXISTS otp_codes (
      id TEXT PRIMARY KEY,
      phone TEXT NOT NULL,
      code_hash TEXT NOT NULL,
      purpose TEXT NOT NULL DEFAULT 'login', -- login | ride_start | parcel_pickup | parcel_delivery
      expires_at TEXT NOT NULL,
      attempts INTEGER NOT NULL DEFAULT 0,
      consumed_at TEXT,
      created_at TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_otp_phone ON otp_codes(phone, purpose, created_at);

    -- Auth sessions
    CREATE TABLE IF NOT EXISTS sessions (
      token_hash TEXT PRIMARY KEY,
      user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      device_info TEXT,
      expires_at TEXT NOT NULL,
      created_at TEXT NOT NULL
    );

    -- 2. Documents / KYC (kept private; never exposed publicly)
    CREATE TABLE IF NOT EXISTS documents (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      doc_type TEXT NOT NULL, -- identity | driving_license | rc | insurance | permit
      doc_number_masked TEXT,
      file_ref TEXT,
      status TEXT NOT NULL DEFAULT 'pending', -- pending | verified | rejected
      reviewer_note TEXT,
      reviewed_by TEXT,
      reviewed_at TEXT,
      created_at TEXT NOT NULL
    );

    -- 3. Vehicles
    CREATE TABLE IF NOT EXISTS vehicles (
      id TEXT PRIMARY KEY,
      owner_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      vehicle_type TEXT NOT NULL, -- bike | auto | car | suv | van
      brand_model TEXT NOT NULL,
      registration_number TEXT UNIQUE NOT NULL,
      color TEXT,
      seat_capacity INTEGER NOT NULL,
      parcel_capacity_kg REAL NOT NULL DEFAULT 5.0,
      doc_status TEXT NOT NULL DEFAULT 'pending', -- pending | verified | rejected
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL
    );

    -- Service areas / pilot corridors (PDF Section 10 & 14)
    CREATE TABLE IF NOT EXISTS service_areas (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      district TEXT NOT NULL,
      state TEXT NOT NULL DEFAULT 'Uttar Pradesh',
      center_lat REAL NOT NULL,
      center_lng REAL NOT NULL,
      radius_km REAL NOT NULL DEFAULT 40,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL
    );

    -- Configurable Fare rules snapshot table (PDF Section 7)
    CREATE TABLE IF NOT EXISTS fare_rules (
      id TEXT PRIMARY KEY,
      service_type TEXT NOT NULL, -- ride | parcel
      version TEXT NOT NULL,
      commission_rate REAL NOT NULL,
      gst_rate REAL NOT NULL,
      gateway_fee_rate REAL NOT NULL,
      rules_json TEXT NOT NULL,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL
    );

    -- 4. Rides (posted by drivers)
    CREATE TABLE IF NOT EXISTS rides (
      id TEXT PRIMARY KEY,
      driver_id TEXT NOT NULL REFERENCES users(id),
      vehicle_id TEXT REFERENCES vehicles(id),
      vehicle_type TEXT NOT NULL,
      origin_name TEXT NOT NULL,
      origin_lat REAL NOT NULL,
      origin_lng REAL NOT NULL,
      dest_name TEXT NOT NULL,
      dest_lat REAL NOT NULL,
      dest_lng REAL NOT NULL,
      departure_time TEXT NOT NULL,
      return_time TEXT,
      expires_at TEXT NOT NULL,
      total_seats INTEGER NOT NULL,
      available_seats INTEGER NOT NULL,
      luggage_capacity TEXT DEFAULT 'medium',
      accepts_parcel INTEGER NOT NULL DEFAULT 1,
      parcel_capacity_kg REAL NOT NULL DEFAULT 10.0,
      distance_km REAL NOT NULL,
      estimated_duration_min INTEGER NOT NULL,
      suggested_fare REAL NOT NULL,
      commission_rate REAL NOT NULL,
      fare_version TEXT NOT NULL,
      notes TEXT,
      status TEXT NOT NULL DEFAULT 'open', -- open | full | in_progress | completed | cancelled | expired
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_rides_status_time ON rides(status, departure_time);

    -- 5. Ride stops / waypoints along route
    CREATE TABLE IF NOT EXISTS ride_stops (
      id TEXT PRIMARY KEY,
      ride_id TEXT NOT NULL REFERENCES rides(id) ON DELETE CASCADE,
      stop_order INTEGER NOT NULL,
      stop_name TEXT NOT NULL,
      lat REAL NOT NULL,
      lng REAL NOT NULL,
      estimated_time TEXT
    );

    -- 6. Ride Bookings (status lifecycle from PDF Section 4)
    CREATE TABLE IF NOT EXISTS ride_bookings (
      id TEXT PRIMARY KEY,
      ride_id TEXT NOT NULL REFERENCES rides(id),
      rider_id TEXT NOT NULL REFERENCES users(id),
      driver_id TEXT NOT NULL REFERENCES users(id),
      pickup_name TEXT NOT NULL,
      pickup_lat REAL NOT NULL,
      pickup_lng REAL NOT NULL,
      drop_name TEXT NOT NULL,
      drop_lat REAL NOT NULL,
      drop_lng REAL NOT NULL,
      seats_requested INTEGER NOT NULL,
      route_distance_km REAL NOT NULL,
      detour_km REAL NOT NULL,
      detour_min INTEGER NOT NULL,
      match_score REAL NOT NULL,
      fare_breakdown_json TEXT NOT NULL,
      fare_version TEXT NOT NULL,
      total_amount REAL NOT NULL,
      commission_amount REAL NOT NULL,
      provider_earning REAL NOT NULL,
      tax_amount REAL NOT NULL DEFAULT 0.0,
      gateway_fee REAL NOT NULL DEFAULT 0.0,
      start_otp TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'requested',
        -- requested | accepted | payment_pending | confirmed | in_progress | completed | cancelled | expired
      payment_status TEXT NOT NULL DEFAULT 'unpaid', -- unpaid | authorized | paid | refunded
      cancelled_by TEXT,
      cancel_reason TEXT,
      started_at TEXT,
      completed_at TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_ride_bookings_ride ON ride_bookings(ride_id, status);
    CREATE INDEX IF NOT EXISTS idx_ride_bookings_rider ON ride_bookings(rider_id, created_at);

    -- 7. Parcels (v1 rule: 1 parcel = 1 carrier = direct pickup->drop, PDF Section 6)
    CREATE TABLE IF NOT EXISTS parcels (
      id TEXT PRIMARY KEY,
      sender_id TEXT NOT NULL REFERENCES users(id),
      carrier_id TEXT REFERENCES users(id),
      matched_ride_id TEXT REFERENCES rides(id),
      pickup_name TEXT NOT NULL,
      pickup_lat REAL NOT NULL,
      pickup_lng REAL NOT NULL,
      drop_name TEXT NOT NULL,
      drop_lat REAL NOT NULL,
      drop_lng REAL NOT NULL,
      receiver_name TEXT NOT NULL,
      receiver_phone TEXT NOT NULL,
      parcel_type TEXT NOT NULL, -- document | food | clothes | electronics | medicine | household | other
      description TEXT,
      photo_url TEXT,
      size TEXT NOT NULL, -- small | medium | large | extra_large
      weight_kg REAL NOT NULL,
      is_fragile INTEGER NOT NULL DEFAULT 0,
      handling_notes TEXT,
      prohibited_confirmed INTEGER NOT NULL DEFAULT 0,
      expected_by TEXT,
      route_distance_km REAL NOT NULL,
      detour_km REAL NOT NULL DEFAULT 0,
      fare_breakdown_json TEXT NOT NULL,
      fare_version TEXT NOT NULL,
      total_amount REAL NOT NULL,
      commission_amount REAL NOT NULL,
      provider_earning REAL NOT NULL,
      tax_amount REAL NOT NULL DEFAULT 0.0,
      gateway_fee REAL NOT NULL DEFAULT 0.0,
      pickup_otp TEXT NOT NULL,
      delivery_otp TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'open',
        -- open | matched | accepted | pickup_pending | picked_up | in_transit | delivered | cancelled | disputed
      payment_status TEXT NOT NULL DEFAULT 'unpaid', -- unpaid | authorized | paid | refunded
      cancel_reason TEXT,
      picked_up_at TEXT,
      delivered_at TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_parcels_status ON parcels(status, created_at);

    -- 8. Parcel Proofs (pickup/delivery photo & condition records)
    CREATE TABLE IF NOT EXISTS parcel_proofs (
      id TEXT PRIMARY KEY,
      parcel_id TEXT NOT NULL REFERENCES parcels(id) ON DELETE CASCADE,
      stage TEXT NOT NULL, -- pickup | delivery | damage_report
      photo_url TEXT,
      condition_note TEXT,
      verified_by_otp INTEGER NOT NULL DEFAULT 0,
      recorded_by TEXT NOT NULL REFERENCES users(id),
      lat REAL,
      lng REAL,
      created_at TEXT NOT NULL
    );

    -- 9. Payments (server-verified; never trust client screen message alone)
    CREATE TABLE IF NOT EXISTS payments (
      id TEXT PRIMARY KEY,
      booking_type TEXT NOT NULL, -- ride | parcel
      booking_id TEXT NOT NULL,
      payer_id TEXT NOT NULL REFERENCES users(id),
      payee_id TEXT NOT NULL REFERENCES users(id),
      method TEXT NOT NULL, -- upi | card | wallet | cash_mock
      gateway_provider TEXT NOT NULL DEFAULT 'mock',
      gateway_ref TEXT,
      amount REAL NOT NULL,
      commission_amount REAL NOT NULL,
      tax_amount REAL NOT NULL DEFAULT 0.0,
      gateway_fee REAL NOT NULL DEFAULT 0.0,
      provider_earning REAL NOT NULL,
      status TEXT NOT NULL DEFAULT 'pending', -- pending | authorized | captured | refunded | failed
      idempotency_key TEXT UNIQUE,
      verified_at TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

    -- 10. Wallet Ledger (immutable double-entry audit trail; PDF Section 8)
    CREATE TABLE IF NOT EXISTS wallet_ledger (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL REFERENCES users(id),
      entry_type TEXT NOT NULL, -- credit | debit
      category TEXT NOT NULL, -- ride_earning | parcel_earning | booking_payment | refund | payout | commission_info | adjustment
      amount REAL NOT NULL,
      balance_after REAL NOT NULL,
      reference_type TEXT NOT NULL, -- payment | ride_booking | parcel | payout | admin
      reference_id TEXT NOT NULL,
      description TEXT NOT NULL,
      created_at TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_ledger_user ON wallet_ledger(user_id, created_at);

    -- 11. Ratings & Disputes
    CREATE TABLE IF NOT EXISTS ratings (
      id TEXT PRIMARY KEY,
      booking_type TEXT NOT NULL, -- ride | parcel
      booking_id TEXT NOT NULL,
      from_user_id TEXT NOT NULL REFERENCES users(id),
      to_user_id TEXT NOT NULL REFERENCES users(id),
      score INTEGER NOT NULL CHECK(score BETWEEN 1 AND 5),
      comment TEXT,
      created_at TEXT NOT NULL,
      UNIQUE(booking_type, booking_id, from_user_id)
    );

    CREATE TABLE IF NOT EXISTS disputes (
      id TEXT PRIMARY KEY,
      booking_type TEXT NOT NULL, -- ride | parcel | account
      booking_id TEXT NOT NULL,
      raised_by TEXT NOT NULL REFERENCES users(id),
      category TEXT NOT NULL, -- payment | safety | damage | prohibited_item | behavior | route
      description TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'open', -- open | investigating | resolved | rejected
      resolution_note TEXT,
      resolved_by TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

    -- 12. Audit Logs (tracks every critical change: old/new value, actor, timestamp)
    CREATE TABLE IF NOT EXISTS audit_logs (
      id TEXT PRIMARY KEY,
      actor_id TEXT,
      action TEXT NOT NULL,
      entity_type TEXT NOT NULL,
      entity_id TEXT NOT NULL,
      old_value_json TEXT,
      new_value_json TEXT,
      created_at TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_audit_entity ON audit_logs(entity_type, entity_id, created_at);

    -- 13. Live Locations (consent-based real-time tracking during active ride/parcel only)
    CREATE TABLE IF NOT EXISTS live_locations (
      booking_type TEXT NOT NULL, -- ride | parcel
      booking_id TEXT NOT NULL,
      user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      role TEXT NOT NULL, -- driver | rider | carrier | sender
      lat REAL NOT NULL,
      lng REAL NOT NULL,
      heading REAL NOT NULL DEFAULT 0.0,
      speed_kmh REAL NOT NULL DEFAULT 0.0,
      updated_at TEXT NOT NULL,
      PRIMARY KEY (booking_type, booking_id, user_id)
    );

    -- 14. Email OTP codes (for Gmail OTP login with zero Firebase Blaze dependency)
    CREATE TABLE IF NOT EXISTS email_otps (
      id TEXT PRIMARY KEY,
      email TEXT NOT NULL,
      code_hash TEXT NOT NULL,
      expires_at TEXT NOT NULL,
      attempts INTEGER NOT NULL DEFAULT 0,
      consumed_at TEXT,
      created_at TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_email_otp_lookup ON email_otps(email, created_at);

    -- 15. Notifications (user_id = '*' broadcasts to ALL installed phones during pilot!)
    CREATE TABLE IF NOT EXISTS notifications (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL, -- specific user.id OR '*' for global broadcast
      type TEXT NOT NULL, -- new_ride | ride_accepted | chat_message | parcel_accepted | system
      title TEXT NOT NULL,
      body TEXT NOT NULL,
      data_json TEXT,
      created_at TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_notifications_user ON notifications(user_id, created_at);

    CREATE TABLE IF NOT EXISTS notification_reads (
      notification_id TEXT NOT NULL REFERENCES notifications(id) ON DELETE CASCADE,
      user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      read_at TEXT NOT NULL,
      PRIMARY KEY (notification_id, user_id)
    );

    -- Per-user dismissed/deleted notifications (lets users swipe-remove broadcasts safely)
    CREATE TABLE IF NOT EXISTS notification_dismissals (
      notification_id TEXT NOT NULL REFERENCES notifications(id) ON DELETE CASCADE,
      user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      dismissed_at TEXT NOT NULL,
      PRIMARY KEY (notification_id, user_id)
    );

    -- 16. Open Passenger Ride Requests (broadcast to ALL users so ANYONE can accept & drop!)
    CREATE TABLE IF NOT EXISTS ride_requests (
      id TEXT PRIMARY KEY,
      rider_id TEXT NOT NULL REFERENCES users(id),
      pickup_name TEXT NOT NULL,
      pickup_lat REAL NOT NULL,
      pickup_lng REAL NOT NULL,
      drop_name TEXT NOT NULL,
      drop_lat REAL NOT NULL,
      drop_lng REAL NOT NULL,
      vehicle_type TEXT NOT NULL DEFAULT 'car',
      seats INTEGER NOT NULL DEFAULT 1,
      distance_km REAL NOT NULL,
      total_amount REAL NOT NULL,
      fare_breakdown_json TEXT NOT NULL,
      payment_method TEXT NOT NULL DEFAULT 'cash',
      status TEXT NOT NULL DEFAULT 'open', -- open | accepted | cancelled
      accepted_by TEXT REFERENCES users(id),
      created_ride_id TEXT,
      created_booking_id TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_ride_requests_status ON ride_requests(status, created_at);

    -- 17. Admin-managed Services & Vehicle Tiers (Bike, Car, Auto, E-Rickshaw, Women Bike, Parcel)
    CREATE TABLE IF NOT EXISTS services (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      subtitle TEXT,
      icon TEXT NOT NULL DEFAULT 'car', -- bike | car | auto | e_rickshaw | women_bike | parcel
      tier_options_json TEXT NOT NULL DEFAULT '[]',
      is_active INTEGER NOT NULL DEFAULT 1,
      sort_order INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL
    );

    -- 18. Driver Partner Profiles (onboarding, live online status, vehicle setup, approval status)
    CREATE TABLE IF NOT EXISTS driver_profiles (
      user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
      partner_id TEXT UNIQUE NOT NULL,
      dob TEXT,
      gender TEXT,
      city TEXT,
      referral_code TEXT,
      referred_by TEXT,
      is_online INTEGER NOT NULL DEFAULT 0,
      verification_status TEXT NOT NULL DEFAULT 'pending', -- pending | under_review | approved | rejected
      reviewer_note TEXT,
      service_type TEXT,
      vehicle_tier TEXT,
      number_plate TEXT,
      vehicle_name TEXT,
      vehicle_image TEXT,
      last_lat REAL,
      last_lng REAL,
      joined_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

    -- 19. Driver Withdrawal Requests
    CREATE TABLE IF NOT EXISTS withdrawal_requests (
      id TEXT PRIMARY KEY,
      driver_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      amount REAL NOT NULL,
      status TEXT NOT NULL DEFAULT 'pending', -- pending | approved | paid | rejected
      note TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

    -- 20. Admin-managed Promo Coupons (Rapido/Ola-style live discounts!)
    CREATE TABLE IF NOT EXISTS coupons (
      id TEXT PRIMARY KEY,
      code TEXT UNIQUE NOT NULL,
      title TEXT,
      discount_type TEXT NOT NULL DEFAULT 'percent', -- percent | flat
      discount_value REAL NOT NULL,
      max_discount REAL NOT NULL DEFAULT 100.0,
      min_fare REAL NOT NULL DEFAULT 0.0,
      is_active INTEGER NOT NULL DEFAULT 1,
      expires_at TEXT,
      created_at TEXT NOT NULL
    );

    -- 22. Admin-controlled App Entry Popup Ads (shown in Customer &/or Driver app!)
    CREATE TABLE IF NOT EXISTS app_popups (
      id TEXT PRIMARY KEY,
      title TEXT,
      subtitle TEXT,
      image_url TEXT NOT NULL,
      target_role TEXT NOT NULL DEFAULT 'all', -- all | customer | driver
      cta_label TEXT DEFAULT 'OK',
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS profile_change_requests (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      requested_name TEXT,
      requested_phone TEXT,
      requested_city TEXT,
      requested_photo TEXT,
      status TEXT NOT NULL DEFAULT 'pending', -- pending | approved | rejected
      reviewer_note TEXT,
      created_at TEXT NOT NULL,
      reviewed_at TEXT
    );

    CREATE TABLE IF NOT EXISTS device_tokens (
      token TEXT PRIMARY KEY,
      user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      platform TEXT NOT NULL DEFAULT 'android',
      updated_at TEXT NOT NULL
    );

    -- 16. In-App Ride / Parcel Chat Messages (with automatic welcome message on accept!)
    CREATE TABLE IF NOT EXISTS chat_messages (
      id TEXT PRIMARY KEY,
      booking_type TEXT NOT NULL, -- ride | parcel
      booking_id TEXT NOT NULL,
      sender_id TEXT, -- NULL for system welcome message
      sender_role TEXT NOT NULL, -- driver | rider | carrier | sender | system
      sender_name TEXT NOT NULL,
      message TEXT NOT NULL,
      is_system INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_chat_booking ON chat_messages(booking_type, booking_id, created_at);

    -- 17. User Payout Bank Accounts / UPI ID / Personal QR Code
    CREATE TABLE IF NOT EXISTS bank_accounts (
      user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
      bank_name TEXT,
      account_holder TEXT,
      account_number TEXT,
      ifsc_code TEXT,
      upi_id TEXT,
      qr_image TEXT,
      updated_at TEXT NOT NULL
    );

    -- 18. Native In-App WebRTC Voice Call Signaling (WhatsApp-style audio calls)
    CREATE TABLE IF NOT EXISTS voice_calls (
      id TEXT PRIMARY KEY,
      booking_type TEXT NOT NULL,
      booking_id TEXT NOT NULL,
      caller_id TEXT NOT NULL REFERENCES users(id),
      callee_id TEXT NOT NULL REFERENCES users(id),
      caller_name TEXT,
      callee_name TEXT,
      offer_sdp TEXT,
      answer_sdp TEXT,
      status TEXT NOT NULL DEFAULT 'ringing',
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      ended_at TEXT
    );
    CREATE INDEX IF NOT EXISTS idx_voice_calls_callee ON voice_calls(callee_id, status, created_at);

    CREATE TABLE IF NOT EXISTS call_ice_candidates (
      seq INTEGER PRIMARY KEY AUTOINCREMENT,
      call_id TEXT NOT NULL REFERENCES voice_calls(id) ON DELETE CASCADE,
      sender_id TEXT NOT NULL,
      candidate_json TEXT NOT NULL,
      created_at TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_call_ice_call ON call_ice_candidates(call_id, seq);

    -- 19. Admin-managed Home Page Promotional Banners
    CREATE TABLE IF NOT EXISTS home_banners (
      id TEXT PRIMARY KEY,
      title TEXT,
      subtitle TEXT,
      image_url TEXT NOT NULL,
      action_type TEXT NOT NULL DEFAULT 'book_ride',
      sort_order INTEGER NOT NULL DEFAULT 0,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL
    );
  `);

  // Safe additive column migrations for existing users table
  const userCols = new Set(db.prepare('PRAGMA table_info(users)').all().map((c) => c.name));
  if (!userCols.has('gender')) {
    db.exec('ALTER TABLE users ADD COLUMN gender TEXT;');
  }
  if (!userCols.has('auth_provider')) {
    db.exec("ALTER TABLE users ADD COLUMN auth_provider TEXT NOT NULL DEFAULT 'phone';");
  }
  if (!userCols.has('firebase_uid')) {
    db.exec('ALTER TABLE users ADD COLUMN firebase_uid TEXT;');
  }
  if (!userCols.has('password_hash')) {
    db.exec('ALTER TABLE users ADD COLUMN password_hash TEXT;');
  }

  return db;
}

function getDb() {
  if (!dbInstance) {
    dbInstance = createDatabase();
    seedInitialConfig(dbInstance);
  }
  return dbInstance;
}

function setDb(db) {
  dbInstance = db;
}

function seedInitialConfig(db) {
  const now = new Date().toISOString();
  const areaCount = db.prepare('SELECT COUNT(*) AS c FROM service_areas').get().c;
  if (areaCount === 0) {
    const insertArea = db.prepare(`
      INSERT INTO service_areas (id, name, district, state, center_lat, center_lng, radius_km, is_active, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, 1, ?)
    `);
    insertArea.run('area-lucknow', 'Lucknow Pilot Corridor', 'Lucknow', 'Uttar Pradesh', 26.8467, 80.9462, 50, now);
    insertArea.run('area-barabanki', 'Barabanki–Lucknow Route', 'Barabanki', 'Uttar Pradesh', 26.9277, 81.1835, 35, now);
    insertArea.run('area-kanpur', 'Unnao–Kanpur Route', 'Kanpur', 'Uttar Pradesh', 26.4499, 80.3319, 45, now);
  }

  const ruleCount = db.prepare('SELECT COUNT(*) AS c FROM fare_rules').get().c;
  if (ruleCount === 0) {
    const insertRule = db.prepare(`
      INSERT INTO fare_rules (id, service_type, version, commission_rate, gst_rate, gateway_fee_rate, rules_json, is_active, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, 1, ?)
    `);
    insertRule.run(
      'rule-ride-v1',
      'ride',
      config.fare.version,
      config.fare.commissionRate,
      config.fare.gstRate,
      config.fare.paymentGatewayFeeRate,
      JSON.stringify(config.fare.ride),
      now
    );
    insertRule.run(
      'rule-parcel-v1',
      'parcel',
      config.fare.version,
      config.fare.commissionRate,
      config.fare.gstRate,
      config.fare.paymentGatewayFeeRate,
      JSON.stringify(config.fare.parcel),
      now
    );
  }

  // Safe migrations for new user profile columns
  for (const colDef of [
    'dob TEXT',
    'city TEXT',
    'referral_code TEXT',
    'referred_by TEXT',
    'receive_updates INTEGER NOT NULL DEFAULT 0',
  ]) {
    try {
      db.exec(`ALTER TABLE users ADD COLUMN ${colDef};`);
    } catch (_) {}
  }

  // Seed Admin-managed services (Bike, Car, Auto Rickshaw, E-Rickshaw, Women Bike, Parcel)
  const svcCount = db.prepare('SELECT COUNT(*) AS c FROM services').get().c;
  if (svcCount === 0) {
    const insSvc = db.prepare(`
      INSERT INTO services (id, name, subtitle, icon, tier_options_json, is_active, sort_order, created_at)
      VALUES (?, ?, ?, ?, ?, 1, ?, ?)
    `);
    insSvc.run('bike', 'Bike', 'Fast & Affordable', 'bike', JSON.stringify(['Lite Bike', 'Bike', 'Premium Bike']), 1, now);
    insSvc.run('car', 'Car', 'Comfortable Ride', 'car', JSON.stringify(['Mini', 'Sedan', 'XL', 'Premium']), 2, now);
    insSvc.run('auto', 'Auto Rickshaw', 'Local Easy Ride', 'auto', JSON.stringify(['Auto']), 3, now);
    insSvc.run('e_rickshaw', 'E-Rickshaw', 'Eco Short Ride', 'e_rickshaw', JSON.stringify(['E-Rickshaw']), 4, now);
    insSvc.run('women_bike', 'Women Bike', 'Safe Ride for Women', 'women_bike', JSON.stringify(['Women Bike']), 5, now);
    insSvc.run('parcel', 'Parcel Delivery', 'Send Anything Fast', 'parcel', JSON.stringify(['Small', 'Medium', 'Large']), 6, now);
  }

  // Seed default welcome coupon for pilot
  const cpCount = db.prepare('SELECT COUNT(*) AS c FROM coupons').get().c;
  if (cpCount === 0) {
    db.prepare(`
      INSERT INTO coupons (id, code, title, discount_type, discount_value, max_discount, min_fare, is_active, created_at)
      VALUES (?, 'CHALO20', 'पहली राइड पर 20% छूट', 'percent', 20, 50, 40, 1, ?)
    `).run('cpn-chalo20', now);
  }
}

function writeAudit(db, { actorId, action, entityType, entityId, oldValue = null, newValue = null }) {
  db.prepare(`
    INSERT INTO audit_logs (id, actor_id, action, entity_type, entity_id, old_value_json, new_value_json, created_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
  `).run(
    crypto.randomUUID(),
    actorId || 'system',
    action,
    entityType,
    entityId,
    oldValue ? JSON.stringify(oldValue) : null,
    newValue ? JSON.stringify(newValue) : null,
    new Date().toISOString()
  );
}

/**
 * Updates user wallet_balance strictly alongside an immutable wallet_ledger row.
 * Must be called inside a transaction (or standalone with atomic BEGIN/COMMIT).
 */
function appendWalletEntry(db, { userId, entryType, category, amount, referenceType, referenceId, description }) {
  const rounded = Math.round(Number(amount) * 100) / 100;
  if (rounded <= 0) {
    throw new Error('Wallet ledger amount must be positive');
  }
  const user = db.prepare('SELECT wallet_balance FROM users WHERE id = ?').get(userId);
  if (!user) throw new Error('User not found for wallet entry');

  const delta = entryType === 'credit' ? rounded : -rounded;
  const newBalance = Math.round((Number(user.wallet_balance) + delta) * 100) / 100;
  if (newBalance < 0) {
    throw new Error('Insufficient wallet balance');
  }

  const now = new Date().toISOString();
  const entryId = crypto.randomUUID();
  db.prepare('UPDATE users SET wallet_balance = ?, updated_at = ? WHERE id = ?').run(newBalance, now, userId);
  db.prepare(`
    INSERT INTO wallet_ledger (id, user_id, entry_type, category, amount, balance_after, reference_type, reference_id, description, created_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
  `).run(entryId, userId, entryType, category, rounded, newBalance, referenceType, referenceId, description, now);

  return { id: entryId, userId, entryType, category, amount: rounded, balanceAfter: newBalance, createdAt: now };
}

function runTransaction(db, fn) {
  db.exec('BEGIN IMMEDIATE;');
  try {
    const result = fn();
    db.exec('COMMIT;');
    return result;
  } catch (err) {
    db.exec('ROLLBACK;');
    throw err;
  }
}

module.exports = {
  createDatabase,
  getDb,
  setDb,
  seedInitialConfig,
  writeAudit,
  appendWalletEntry,
  runTransaction,
};
