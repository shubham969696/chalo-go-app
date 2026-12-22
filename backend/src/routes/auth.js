'use strict';

const crypto = require('node:crypto');
const config = require('../config');
const { writeAudit } = require('../db');
const { verifyFirebaseIdToken } = require('../utils/firebase');
const {
  HttpError,
  sha256,
  generateOtp,
  normalizePhone,
  requireAuth,
  sanitizeUser,
  extractToken,
} = require('../utils/http');

async function handleAuthRoutes({ db, method, pathname, req, body }) {
  // POST /api/auth/firebase-login — Real Firebase Phone Auth ID Token verification
  if (method === 'POST' && pathname === '/api/auth/firebase-login') {
    const idToken = String(body.idToken || '').trim();
    const verified = await verifyFirebaseIdToken(idToken, config.firebaseProjectId);
    const phone = normalizePhone(verified.phoneNumber);
    if (!phone) {
      throw new HttpError(400, 'Firebase से प्राप्त मोबाइल नंबर अमान्य है।', 'invalid_phone');
    }

    const now = new Date().toISOString();
    let user = db.prepare('SELECT * FROM users WHERE phone = ?').get(phone);
    let isNewUser = false;
    if (!user) {
      isNewUser = true;
      const userId = crypto.randomUUID();
      db.prepare(`
        INSERT INTO users (id, phone, name, language, role_flags, status, created_at, updated_at)
        VALUES (?, ?, ?, ?, 'rider,sender', 'active', ?, ?)
      `).run(userId, phone, body.name || null, body.language === 'en' ? 'en' : 'hi', now, now);
      user = db.prepare('SELECT * FROM users WHERE id = ?').get(userId);
      writeAudit(db, {
        actorId: userId,
        action: 'user.registered_firebase',
        entityType: 'user',
        entityId: userId,
        newValue: { phone, firebaseUid: verified.uid },
      });
    }

    if (user.status !== 'active') {
      throw new HttpError(403, 'आपका अकाउंट निष्क्रिय है। सपोर्ट से संपर्क करें।', 'account_blocked');
    }

    const token = crypto.randomBytes(32).toString('hex');
    const sessionExpiry = new Date(Date.now() + config.sessionTtlDays * 86400 * 1000).toISOString();
    db.prepare(`
      INSERT INTO sessions (token_hash, user_id, device_info, expires_at, created_at)
      VALUES (?, ?, ?, ?, ?)
    `).run(sha256(token), user.id, String(body.deviceInfo || 'android-firebase'), sessionExpiry, now);

    return {
      status: 200,
      payload: {
        ok: true,
        isNewUser,
        authProvider: 'firebase',
        token,
        expiresAt: sessionExpiry,
        user: sanitizeUser(user),
      },
    };
  }

  // POST /api/auth/request-otp
  if (method === 'POST' && pathname === '/api/auth/request-otp') {
    if (config.authMode === 'firebase' && !config.exposeDevOtp) {
      throw new HttpError(
        403,
        'प्रोडक्शन में कृपया Firebase Phone Auth OTP से लॉगिन करें।',
        'use_firebase_auth'
      );
    }
    const phone = normalizePhone(body.phone);
    if (!phone) {
      throw new HttpError(400, 'सही 10 अंकों का मोबाइल नंबर दर्ज करें। (Valid mobile number required.)', 'invalid_phone');
    }

    const now = Date.now();
    const code = generateOtp(6);
    const expiresAt = new Date(now + config.otpTtlMinutes * 60 * 1000).toISOString();

    // Invalidate previous unused login OTPs for same phone
    db.prepare(`
      UPDATE otp_codes SET consumed_at = ? WHERE phone = ? AND purpose = 'login' AND consumed_at IS NULL
    `).run(new Date(now).toISOString(), phone);

    db.prepare(`
      INSERT INTO otp_codes (id, phone, code_hash, purpose, expires_at, attempts, created_at)
      VALUES (?, ?, ?, 'login', ?, 0, ?)
    `).run(crypto.randomUUID(), phone, sha256(code), expiresAt, new Date(now).toISOString());

    const payload = {
      ok: true,
      phone,
      expiresAt,
      ttlMinutes: config.otpTtlMinutes,
      message: 'OTP भेजा गया। (OTP sent successfully.)',
    };
    if (config.exposeDevOtp) {
      payload.devOtp = code;
    }
    return { status: 200, payload };
  }

  // POST /api/auth/verify-otp
  if (method === 'POST' && pathname === '/api/auth/verify-otp') {
    if (config.authMode === 'firebase' && !config.exposeDevOtp) {
      throw new HttpError(
        403,
        'प्रोडक्शन में कृपया Firebase Phone Auth OTP से लॉगिन करें।',
        'use_firebase_auth'
      );
    }
    const phone = normalizePhone(body.phone);
    const otp = String(body.otp || '').trim();
    if (!phone || !/^\d{6}$/.test(otp)) {
      throw new HttpError(400, 'मोबाइल नंबर और 6 अंकों का OTP दर्ज करें।', 'invalid_otp_input');
    }

    const record = db.prepare(`
      SELECT * FROM otp_codes
      WHERE phone = ? AND purpose = 'login' AND consumed_at IS NULL
      ORDER BY created_at DESC LIMIT 1
    `).get(phone);

    if (!record) {
      throw new HttpError(400, 'कोई सक्रिय OTP नहीं मिला। कृपया नया OTP मंगाएं।', 'otp_not_found');
    }
    if (Date.parse(record.expires_at) < Date.now()) {
      throw new HttpError(400, 'OTP की समय सीमा समाप्त हो गई है।', 'otp_expired');
    }
    if (record.attempts >= config.otpMaxAttempts) {
      throw new HttpError(429, 'अधिकतम प्रयास पूरे हो गए। नया OTP मंगाएं।', 'otp_locked');
    }

    if (record.code_hash !== sha256(otp)) {
      db.prepare('UPDATE otp_codes SET attempts = attempts + 1 WHERE id = ?').run(record.id);
      throw new HttpError(400, 'गलत OTP। कृपया पुनः जांचें।', 'otp_mismatch');
    }

    const now = new Date().toISOString();
    db.prepare('UPDATE otp_codes SET consumed_at = ? WHERE id = ?').run(now, record.id);

    let user = db.prepare('SELECT * FROM users WHERE phone = ?').get(phone);
    let isNewUser = false;
    if (!user) {
      isNewUser = true;
      const userId = crypto.randomUUID();
      db.prepare(`
        INSERT INTO users (id, phone, name, language, role_flags, status, created_at, updated_at)
        VALUES (?, ?, ?, ?, 'rider,sender', 'active', ?, ?)
      `).run(userId, phone, body.name || null, body.language === 'en' ? 'en' : 'hi', now, now);
      user = db.prepare('SELECT * FROM users WHERE id = ?').get(userId);
      writeAudit(db, {
        actorId: userId,
        action: 'user.registered',
        entityType: 'user',
        entityId: userId,
        newValue: { phone },
      });
    }

    if (user.status !== 'active') {
      throw new HttpError(403, 'आपका अकाउंट निष्क्रिय है। सपोर्ट से संपर्क करें।', 'account_blocked');
    }

    const token = crypto.randomBytes(32).toString('hex');
    const sessionExpiry = new Date(Date.now() + config.sessionTtlDays * 86400 * 1000).toISOString();
    db.prepare(`
      INSERT INTO sessions (token_hash, user_id, device_info, expires_at, created_at)
      VALUES (?, ?, ?, ?, ?)
    `).run(sha256(token), user.id, String(body.deviceInfo || 'android'), sessionExpiry, now);

    return {
      status: 200,
      payload: {
        ok: true,
        isNewUser,
        token,
        expiresAt: sessionExpiry,
        user: sanitizeUser(user),
      },
    };
  }

  // POST /api/auth/logout
  if (method === 'POST' && pathname === '/api/auth/logout') {
    const token = extractToken(req);
    if (token) {
      db.prepare('DELETE FROM sessions WHERE token_hash = ?').run(sha256(token));
    }
    return { status: 200, payload: { ok: true } };
  }

  // GET /api/users/me
  if (method === 'GET' && pathname === '/api/users/me') {
    const user = requireAuth(db, req);
    const docs = db.prepare(`
      SELECT id, doc_type, doc_number_masked, status, reviewer_note, created_at
      FROM documents WHERE user_id = ? ORDER BY created_at DESC
    `).all(user.id);
    const vehicles = db.prepare(`
      SELECT * FROM vehicles WHERE owner_id = ? ORDER BY created_at DESC
    `).all(user.id);
    return {
      status: 200,
      payload: {
        ok: true,
        user: sanitizeUser(user),
        documents: docs,
        vehicles,
      },
    };
  }

  // PUT /api/users/me (update profile, language, consent)
  if (method === 'PUT' && pathname === '/api/users/me') {
    const user = requireAuth(db, req);
    const now = new Date().toISOString();
    const name = body.name !== undefined ? String(body.name).trim().slice(0, 120) : user.name;
    const email = body.email !== undefined ? String(body.email).trim().slice(0, 160) : user.email;
    const photoUrl = body.photoUrl !== undefined ? String(body.photoUrl).trim() : user.photo_url;
    const language = body.language === 'en' ? 'en' : body.language === 'hi' ? 'hi' : user.language;
    const termsAt = body.acceptTerms ? (user.terms_accepted_at || now) : user.terms_accepted_at;
    const privacyAt = body.acceptTerms ? (user.privacy_accepted_at || now) : user.privacy_accepted_at;
    const roleFlags = Array.isArray(body.roleFlags)
      ? body.roleFlags.filter((r) => ['rider', 'driver', 'sender', 'carrier'].includes(r)).join(',') || 'rider,sender'
      : user.role_flags;

    db.prepare(`
      UPDATE users SET name = ?, email = ?, photo_url = ?, language = ?, role_flags = ?,
        terms_accepted_at = ?, privacy_accepted_at = ?, updated_at = ?
      WHERE id = ?
    `).run(name, email, photoUrl, language, roleFlags, termsAt, privacyAt, now, user.id);

    const updated = db.prepare('SELECT * FROM users WHERE id = ?').get(user.id);
    writeAudit(db, {
      actorId: user.id,
      action: 'user.profile_updated',
      entityType: 'user',
      entityId: user.id,
      oldValue: { name: user.name, language: user.language },
      newValue: { name: updated.name, language: updated.language },
    });

    return { status: 200, payload: { ok: true, user: sanitizeUser(updated) } };
  }

  // POST /api/users/documents (KYC / DL / RC / Insurance upload metadata)
  if (method === 'POST' && pathname === '/api/users/documents') {
    const user = requireAuth(db, req);
    const allowed = ['identity', 'driving_license', 'rc', 'insurance', 'permit'];
    if (!allowed.includes(body.docType)) {
      throw new HttpError(400, 'Invalid document type', 'invalid_doc_type');
    }
    const rawNum = String(body.docNumber || '').trim();
    const masked = rawNum.length > 4
      ? `${'*'.repeat(rawNum.length - 4)}${rawNum.slice(-4)}`
      : rawNum;
    const id = crypto.randomUUID();
    const now = new Date().toISOString();
    db.prepare(`
      INSERT INTO documents (id, user_id, doc_type, doc_number_masked, file_ref, status, created_at)
      VALUES (?, ?, ?, ?, ?, 'pending', ?)
    `).run(id, user.id, body.docType, masked, body.fileRef || null, now);

    return {
      status: 201,
      payload: {
        ok: true,
        document: { id, docType: body.docType, docNumberMasked: masked, status: 'pending', createdAt: now },
      },
    };
  }

  // POST /api/vehicles
  if (method === 'POST' && pathname === '/api/vehicles') {
    const user = requireAuth(db, req);
    const allowedTypes = ['bike', 'auto', 'car', 'suv', 'van'];
    if (!allowedTypes.includes(body.vehicleType)) {
      throw new HttpError(400, 'Invalid vehicle type', 'invalid_vehicle_type');
    }
    const reg = String(body.registrationNumber || '').trim().toUpperCase();
    const brandModel = String(body.brandModel || '').trim();
    const seatCapacity = Math.max(1, Math.min(8, Number(body.seatCapacity || 1)));
    const parcelCapacityKg = Math.max(0, Math.min(100, Number(body.parcelCapacityKg || 5)));

    if (!reg || !brandModel) {
      throw new HttpError(400, 'वाहन मॉडल और रजिस्ट्रेशन नंबर आवश्यक है।', 'missing_vehicle_fields');
    }

    const existing = db.prepare('SELECT id FROM vehicles WHERE registration_number = ?').get(reg);
    if (existing) {
      throw new HttpError(409, 'यह रजिस्ट्रेशन नंबर पहले से पंजीकृत है।', 'duplicate_vehicle');
    }

    const id = crypto.randomUUID();
    const now = new Date().toISOString();
    db.prepare(`
      INSERT INTO vehicles (id, owner_id, vehicle_type, brand_model, registration_number, color, seat_capacity, parcel_capacity_kg, doc_status, is_active, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'pending', 1, ?)
    `).run(id, user.id, body.vehicleType, brandModel, reg, body.color || null, seatCapacity, parcelCapacityKg, now);

    // Add driver role flag automatically
    const flags = new Set((user.role_flags || '').split(',').filter(Boolean));
    flags.add('driver');
    flags.add('carrier');
    db.prepare('UPDATE users SET role_flags = ?, updated_at = ? WHERE id = ?').run([...flags].join(','), now, user.id);

    const vehicle = db.prepare('SELECT * FROM vehicles WHERE id = ?').get(id);
    return { status: 201, payload: { ok: true, vehicle } };
  }

  // GET /api/vehicles
  if (method === 'GET' && pathname === '/api/vehicles') {
    const user = requireAuth(db, req);
    const vehicles = db.prepare('SELECT * FROM vehicles WHERE owner_id = ? ORDER BY created_at DESC').all(user.id);
    return { status: 200, payload: { ok: true, vehicles } };
  }

  return null;
}

module.exports = { handleAuthRoutes };
