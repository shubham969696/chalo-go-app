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

  // POST /api/auth/google-login — Google Sign-In via Firebase ID Token (name/gender/phone collected if missing)
  if (method === 'POST' && pathname === '/api/auth/google-login') {
    const idToken = String(body.idToken || '').trim();
    const verified = await verifyFirebaseIdToken(idToken, config.firebaseProjectId);
    const email = String(verified.email || body.email || '').trim().toLowerCase();
    const fbUid = String(verified.uid || '');
    if (!email && !fbUid) {
      throw new HttpError(400, 'Google अकाउंट की जानकारी नहीं मिली।', 'invalid_google_token');
    }

    const now = new Date().toISOString();
    let user = db.prepare('SELECT * FROM users WHERE firebase_uid = ? OR (email IS NOT NULL AND lower(email) = ?)').get(fbUid, email);
    let isNewUser = false;
    if (!user) {
      isNewUser = true;
      const userId = crypto.randomUUID();
      const pendingPhone = `pending:${userId.slice(0, 12)}`;
      db.prepare(`
        INSERT INTO users (id, phone, name, email, photo_url, language, auth_provider, firebase_uid, role_flags, status, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, 'google', ?, 'rider,sender', 'active', ?, ?)
      `).run(
        userId,
        pendingPhone,
        body.name || null,
        email || null,
        body.photoUrl || null,
        body.language === 'en' ? 'en' : 'hi',
        fbUid,
        now,
        now
      );
      user = db.prepare('SELECT * FROM users WHERE id = ?').get(userId);
      writeAudit(db, {
        actorId: userId,
        action: 'user.registered_google',
        entityType: 'user',
        entityId: userId,
        newValue: { email, firebaseUid: fbUid },
      });
    } else if (!user.firebase_uid && fbUid) {
      db.prepare('UPDATE users SET firebase_uid = ?, updated_at = ? WHERE id = ?').run(fbUid, now, user.id);
      user = db.prepare('SELECT * FROM users WHERE id = ?').get(user.id);
    }

    if (user.status !== 'active') {
      throw new HttpError(403, 'आपका अकाउंट निष्क्रिय है। सपोर्ट से संपर्क करें।', 'account_blocked');
    }

    const token = crypto.randomBytes(32).toString('hex');
    const sessionExpiry = new Date(Date.now() + config.sessionTtlDays * 86400 * 1000).toISOString();
    db.prepare(`
      INSERT INTO sessions (token_hash, user_id, device_info, expires_at, created_at)
      VALUES (?, ?, ?, ?, ?)
    `).run(sha256(token), user.id, String(body.deviceInfo || 'android-google'), sessionExpiry, now);

    const hasValidPhone = user.phone && !String(user.phone).startsWith('pending:');
    const needsProfile = !hasValidPhone || !user.name || !user.gender || !user.terms_accepted_at;

    return {
      status: 200,
      payload: {
        ok: true,
        isNewUser,
        needsProfile,
        authProvider: 'google',
        token,
        expiresAt: sessionExpiry,
        user: sanitizeUser(user),
      },
    };
  }

  // POST /api/auth/email-otp/send — Send 6-digit OTP to user's Gmail/Email (Resend API when configured)
  if (method === 'POST' && pathname === '/api/auth/email-otp/send') {
    const email = String(body.email || '').trim().toLowerCase();
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      throw new HttpError(400, 'सही Gmail / Email ID दर्ज करें।', 'invalid_email');
    }
    const nowMs = Date.now();
    const nowIso = new Date(nowMs).toISOString();
    const code = generateOtp(6);
    const expiresAt = new Date(nowMs + config.otpTtlMinutes * 60 * 1000).toISOString();

    db.prepare('UPDATE email_otps SET consumed_at = ? WHERE email = ? AND consumed_at IS NULL').run(nowIso, email);
    db.prepare(`
      INSERT INTO email_otps (id, email, code_hash, expires_at, attempts, created_at)
      VALUES (?, ?, ?, ?, 0, ?)
    `).run(crypto.randomUUID(), email, sha256(code), expiresAt, nowIso);

    let sentLive = false;
    if (config.emailOtp && config.emailOtp.resendApiKey) {
      try {
        const res = await fetch('https://api.resend.com/emails', {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${config.emailOtp.resendApiKey}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            from: config.emailOtp.fromEmail,
            to: [email],
            subject: 'Chalo Go लॉगिन OTP कोड',
            html: `<div style="font-family:sans-serif;padding:18px;border:1px solid #e2e8f0;border-radius:12px"><h2>Chalo Go — चलो साथ, आगे बढ़ें!</h2><p>आपका 6 अंकों का लॉगिन OTP कोड है:</p><div style="font-size:32px;font-weight:800;letter-spacing:6px;color:#0B5ED7;margin:14px 0">${code}</div><p style="color:#64748b">यह कोड ${config.otpTtlMinutes} मिनट के लिए मान्य है। इसे किसी के साथ साझा न करें।</p></div>`,
          }),
          signal: AbortSignal.timeout(8000),
        });
        sentLive = res.ok;
      } catch (_) {
        sentLive = false;
      }
    }

    const payload = {
      ok: true,
      email,
      expiresAt,
      emailSent: sentLive,
      message: sentLive
        ? `${email} पर OTP कोड भेज दिया गया है।`
        : 'ईमेल सेवा (RESEND_API_KEY) अभी सर्वर पर सेट नहीं है — पायलट टेस्ट OTP नीचे दिया गया है।',
    };
    if (!sentLive) {
      payload.devOtp = code;
    }
    return { status: 200, payload };
  }

  // POST /api/auth/email-otp/verify — Verify Gmail OTP + require mandatory 10-digit phone, name & gender!
  if (method === 'POST' && pathname === '/api/auth/email-otp/verify') {
    const email = String(body.email || '').trim().toLowerCase();
    const otp = String(body.otp || '').trim();
    const rawPhone = body.phone ? normalizePhone(body.phone) : '';
    const name = body.name !== undefined ? String(body.name).trim().slice(0, 120) : '';
    const gender = ['male', 'female', 'other'].includes(body.gender) ? body.gender : null;

    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || !/^\d{6}$/.test(otp)) {
      throw new HttpError(400, 'सही Email ID और 6 अंकों का OTP दर्ज करें।', 'invalid_email_otp_input');
    }

    const record = db.prepare(`
      SELECT * FROM email_otps WHERE email = ? AND consumed_at IS NULL ORDER BY created_at DESC LIMIT 1
    `).get(email);
    if (!record) {
      throw new HttpError(400, 'कोई सक्रिय ईमेल OTP नहीं मिला। कृपया नया कोड मंगाएँ।', 'otp_not_found');
    }
    if (Date.parse(record.expires_at) < Date.now()) {
      throw new HttpError(400, 'OTP की समय सीमा समाप्त हो गई है।', 'otp_expired');
    }
    if (record.attempts >= config.otpMaxAttempts) {
      throw new HttpError(429, 'अधिकतम प्रयास पूरे हो गए। नया OTP मंगाएँ।', 'otp_locked');
    }
    if (record.code_hash !== sha256(otp)) {
      db.prepare('UPDATE email_otps SET attempts = attempts + 1 WHERE id = ?').run(record.id);
      throw new HttpError(400, 'गलत OTP। कृपया पुनः जाँचें।', 'otp_mismatch');
    }

    const now = new Date().toISOString();
    let user = db.prepare('SELECT * FROM users WHERE lower(email) = ?').get(email);
    if (!user && rawPhone) {
      user = db.prepare('SELECT * FROM users WHERE phone = ?').get(rawPhone);
    }

    let isNewUser = false;
    if (!user) {
      if (!rawPhone) {
        throw new HttpError(400, 'रजिस्ट्रेशन के लिए 10 अंकों का मोबाइल नंबर अनिवार्य है।', 'phone_required');
      }
      isNewUser = true;
      const userId = crypto.randomUUID();
      db.prepare(`
        INSERT INTO users (id, phone, name, email, gender, language, auth_provider, role_flags, status, terms_accepted_at, privacy_accepted_at, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, 'email', 'rider,sender', 'active', ?, ?, ?, ?)
      `).run(
        userId,
        rawPhone,
        name || null,
        email,
        gender,
        body.language === 'en' ? 'en' : 'hi',
        now,
        now,
        now,
        now
      );
      user = db.prepare('SELECT * FROM users WHERE id = ?').get(userId);
      writeAudit(db, {
        actorId: userId,
        action: 'user.registered_email_otp',
        entityType: 'user',
        entityId: userId,
        newValue: { email, phone: rawPhone, gender },
      });
    } else {
      const nextPhone = rawPhone && String(user.phone).startsWith('pending:') ? rawPhone : user.phone;
      db.prepare(`
        UPDATE users SET email = COALESCE(email, ?), phone = ?, name = COALESCE(NULLIF(?, ''), name),
          gender = COALESCE(?, gender), updated_at = ?
        WHERE id = ?
      `).run(email, nextPhone, name, gender, now, user.id);
      user = db.prepare('SELECT * FROM users WHERE id = ?').get(user.id);
    }

    db.prepare('UPDATE email_otps SET consumed_at = ? WHERE id = ?').run(now, record.id);

    if (user.status !== 'active') {
      throw new HttpError(403, 'आपका अकाउंट निष्क्रिय है। सपोर्ट से संपर्क करें।', 'account_blocked');
    }

    const token = crypto.randomBytes(32).toString('hex');
    const sessionExpiry = new Date(Date.now() + config.sessionTtlDays * 86400 * 1000).toISOString();
    db.prepare(`
      INSERT INTO sessions (token_hash, user_id, device_info, expires_at, created_at)
      VALUES (?, ?, ?, ?, ?)
    `).run(sha256(token), user.id, String(body.deviceInfo || 'android-email'), sessionExpiry, now);

    const hasValidPhone = user.phone && !String(user.phone).startsWith('pending:');
    const needsProfile = !hasValidPhone || !user.name || !user.gender;

    return {
      status: 200,
      payload: {
        ok: true,
        isNewUser,
        needsProfile,
        authProvider: 'email',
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

  // PUT /api/users/me (update profile, phone, gender, language, consent)
  if (method === 'PUT' && pathname === '/api/users/me') {
    const user = requireAuth(db, req);
    const now = new Date().toISOString();
    const name = body.name !== undefined ? String(body.name).trim().slice(0, 120) : user.name;
    const email = body.email !== undefined ? String(body.email).trim().slice(0, 160) : user.email;
    const gender = ['male', 'female', 'other'].includes(body.gender) ? body.gender : user.gender;
    let phone = user.phone;
    if (body.phone !== undefined && String(body.phone).trim().length > 0) {
      const normalized = normalizePhone(body.phone);
      if (!normalized) {
        throw new HttpError(400, 'सही 10 अंकों का मोबाइल नंबर दर्ज करें।', 'invalid_phone');
      }
      const conflict = db.prepare('SELECT id FROM users WHERE phone = ? AND id != ?').get(normalized, user.id);
      if (conflict) {
        throw new HttpError(409, 'यह मोबाइल नंबर किसी अन्य अकाउंट से पहले ही जुड़ा हुआ है।', 'phone_already_used');
      }
      phone = normalized;
    }
    const photoUrl = body.photoUrl !== undefined ? String(body.photoUrl).trim() : user.photo_url;
    const language = body.language === 'en' ? 'en' : body.language === 'hi' ? 'hi' : user.language;
    const termsAt = body.acceptTerms ? (user.terms_accepted_at || now) : user.terms_accepted_at;
    const privacyAt = body.acceptTerms ? (user.privacy_accepted_at || now) : user.privacy_accepted_at;
    const roleFlags = Array.isArray(body.roleFlags)
      ? body.roleFlags.filter((r) => ['rider', 'driver', 'sender', 'carrier'].includes(r)).join(',') || 'rider,sender'
      : user.role_flags;

    db.prepare(`
      UPDATE users SET phone = ?, name = ?, email = ?, gender = ?, photo_url = ?, language = ?, role_flags = ?,
        terms_accepted_at = ?, privacy_accepted_at = ?, updated_at = ?
      WHERE id = ?
    `).run(phone, name, email, gender, photoUrl, language, roleFlags, termsAt, privacyAt, now, user.id);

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
