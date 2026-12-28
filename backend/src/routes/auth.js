'use strict';

const crypto = require('node:crypto');
const config = require('../config');
const { writeAudit } = require('../db');
const { verifyFirebaseIdToken } = require('../utils/firebase');
const { sendOtpEmail } = require('../utils/mailer');
const { isOpenWaConfigured, sendWhatsAppOtp } = require('../utils/openwa');
const { isFast2SmsConfigured, sendFast2SmsOtp } = require('../utils/fast2sms');
const {
  HttpError,
  sha256,
  hashPassword,
  verifyPassword,
  maskEmail,
  generateOtp,
  normalizePhone,
  requireAuth,
  sanitizeUser,
  extractToken,
} = require('../utils/http');

async function handleAuthRoutes({ db, method, pathname, req, body }) {
  // Helper: issue a fresh 6-digit OTP code & deliver via Gmail + WhatsApp (OpenWA-OTP)
  async function issueEmailOtp(email, phone = null) {
    const nowMs = Date.now();
    const nowIso = new Date(nowMs).toISOString();
    const code = generateOtp(6);
    const expiresAt = new Date(nowMs + config.otpTtlMinutes * 60 * 1000).toISOString();
    db.prepare('UPDATE email_otps SET consumed_at = ? WHERE email = ? AND consumed_at IS NULL').run(nowIso, email);
    db.prepare(`
      INSERT INTO email_otps (id, email, code_hash, expires_at, attempts, created_at)
      VALUES (?, ?, ?, ?, 0, ?)
    `).run(crypto.randomUUID(), email, sha256(code), expiresAt, nowIso);
    let whatsappSent = false;
    if (phone && isOpenWaConfigured()) {
      try {
        const waRes = await sendWhatsAppOtp(phone, code);
        whatsappSent = waRes.sent === true;
      } catch (_) {}
    }
    const emailResult = await sendOtpEmail({ to: email, code, ttlMinutes: config.otpTtlMinutes });
    return {
      code,
      expiresAt,
      emailSent: emailResult.sent || whatsappSent,
      whatsappSent,
      emailProvider: whatsappSent ? 'openwa+gmail' : emailResult.provider,
    };
  }

  function consumeValidEmailOtp(email, otp) {
    const record = db.prepare(`
      SELECT * FROM email_otps WHERE email = ? AND consumed_at IS NULL ORDER BY created_at DESC LIMIT 1
    `).get(email);
    if (!record) {
      throw new HttpError(400, 'कोई सक्रिय Gmail OTP नहीं मिला। कृपया नया कोड मंगाएँ।', 'otp_not_found');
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
    db.prepare('UPDATE email_otps SET consumed_at = ? WHERE id = ?').run(new Date().toISOString(), record.id);
  }

  function createSessionForUser(user, deviceInfo = 'android') {
    const now = new Date().toISOString();
    const token = crypto.randomBytes(32).toString('hex');
    const sessionExpiry = new Date(Date.now() + config.sessionTtlDays * 86400 * 1000).toISOString();
    db.prepare(`
      INSERT INTO sessions (token_hash, user_id, device_info, expires_at, created_at)
      VALUES (?, ?, ?, ?, ?)
    `).run(sha256(token), user.id, String(deviceInfo), sessionExpiry, now);
    return { token, expiresAt: sessionExpiry };
  }

  // POST /api/auth/signup/start — Separate Sign Up (validates name, email, phone, gender, password -> sends Gmail OTP)
  if (method === 'POST' && pathname === '/api/auth/signup/start') {
    const name = String(body.name || '').trim().slice(0, 120);
    const email = String(body.email || '').trim().toLowerCase();
    const phone = normalizePhone(body.phone);
    const gender = ['male', 'female', 'other'].includes(body.gender) ? body.gender : null;
    const password = String(body.password || '');

    if (!name) throw new HttpError(400, 'कृपया अपना पूरा नाम लिखें।', 'missing_name');
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      throw new HttpError(400, 'सही Gmail / Email ID दर्ज करें।', 'invalid_email');
    }
    if (!phone) throw new HttpError(400, 'सही 10 अंकों का मोबाइल नंबर दर्ज करें।', 'invalid_phone');
    if (!gender) throw new HttpError(400, 'कृपया अपना लिंग (Gender) चुनें।', 'missing_gender');
    if (password.length < 6) {
      throw new HttpError(400, 'पासवर्ड कम से कम 6 अक्षरों का होना चाहिए।', 'weak_password');
    }

    const existingEmail = db.prepare('SELECT id FROM users WHERE lower(email) = ?').get(email);
    if (existingEmail) {
      throw new HttpError(409, 'इस Gmail ID से अकाउंट पहले से बना हुआ है। कृपया लॉगिन करें।', 'email_exists');
    }
    const existingPhone = db.prepare('SELECT id FROM users WHERE phone = ?').get(phone);
    if (existingPhone) {
      throw new HttpError(409, 'इस मोबाइल नंबर से अकाउंट पहले से बना हुआ है। कृपया लॉगिन करें।', 'phone_exists');
    }

    const sent = await issueEmailOtp(email, phone);
    const payload = {
      ok: true,
      email,
      maskedEmail: maskEmail(email),
      expiresAt: sent.expiresAt,
      emailSent: sent.emailSent,
      emailProvider: sent.emailProvider,
      message: sent.emailSent
        ? `${maskEmail(email)} पर साइनअप OTP भेज दिया गया है।`
        : 'Gmail SMTP सेट होने तक पायलट टेस्ट OTP नीचे दिया गया है।',
    };
    if (!sent.emailSent) payload.devOtp = sent.code;
    return { status: 200, payload };
  }

  // POST /api/auth/signup/verify — Complete Sign Up after verifying Gmail OTP
  if (method === 'POST' && pathname === '/api/auth/signup/verify') {
    const name = String(body.name || '').trim().slice(0, 120);
    const email = String(body.email || '').trim().toLowerCase();
    const phone = normalizePhone(body.phone);
    const gender = ['male', 'female', 'other'].includes(body.gender) ? body.gender : null;
    const password = String(body.password || '');
    const otp = String(body.otp || '').trim();

    if (!name || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || !phone || !gender || password.length < 6 || !/^\d{6}$/.test(otp)) {
      throw new HttpError(400, 'कृपया सभी फ़ील्ड और 6 अंकों का Gmail OTP सही से भरें।', 'invalid_signup_input');
    }

    consumeValidEmailOtp(email, otp);

    const existing = db.prepare('SELECT id FROM users WHERE lower(email) = ? OR phone = ?').get(email, phone);
    if (existing) {
      throw new HttpError(409, 'अकाउंट पहले से बना हुआ है। कृपया लॉगिन करें।', 'already_registered');
    }

    const now = new Date().toISOString();
    const userId = crypto.randomUUID();
    db.prepare(`
      INSERT INTO users (id, phone, name, email, gender, password_hash, language, auth_provider, role_flags, status, terms_accepted_at, privacy_accepted_at, created_at, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, 'email_password', 'rider,sender', 'active', ?, ?, ?, ?)
    `).run(userId, phone, name, email, gender, hashPassword(password), body.language === 'en' ? 'en' : 'hi', now, now, now, now);

    const user = db.prepare('SELECT * FROM users WHERE id = ?').get(userId);
    writeAudit(db, {
      actorId: userId,
      action: 'user.signup_email_password',
      entityType: 'user',
      entityId: userId,
      newValue: { email, phone, gender },
    });

    const session = createSessionForUser(user, body.deviceInfo || 'android-signup');
    return {
      status: 201,
      payload: { ok: true, token: session.token, expiresAt: session.expiresAt, user: sanitizeUser(user) },
    };
  }

  // POST /api/auth/login/start — Returning user: Gmail OR Mobile + Password -> sends mandatory OTP to Gmail!
  if (method === 'POST' && pathname === '/api/auth/login/start') {
    const identifier = String(body.identifier || body.email || body.phone || '').trim();
    const password = String(body.password || '');
    if (!identifier || !password) {
      throw new HttpError(400, 'Gmail / मोबाइल नंबर और पासवर्ड दोनों दर्ज करें।', 'missing_credentials');
    }

    let user = null;
    if (identifier.includes('@')) {
      user = db.prepare('SELECT * FROM users WHERE lower(email) = ?').get(identifier.toLowerCase());
    } else {
      const normalized = normalizePhone(identifier);
      if (normalized) {
        user = db.prepare('SELECT * FROM users WHERE phone = ?').get(normalized);
      }
    }

    if (!user) {
      throw new HttpError(404, 'यह अकाउंट नहीं मिला। पहले नया अकाउंट (Sign Up) बनाएँ।', 'account_not_found');
    }
    if (user.status !== 'active') {
      throw new HttpError(403, 'आपका अकाउंट निष्क्रिय है। सपोर्ट से संपर्क करें।', 'account_blocked');
    }
    if (!user.password_hash) {
      throw new HttpError(400, 'इस अकाउंट में पासवर्ड सेट नहीं है। कृपया Google या पुराने तरीके से लॉगिन करें।', 'password_not_set');
    }
    if (!verifyPassword(password, user.password_hash)) {
      throw new HttpError(401, 'गलत पासवर्ड। कृपया सही पासवर्ड दर्ज करें।', 'invalid_password');
    }
    if (!user.email) {
      throw new HttpError(400, 'इस अकाउंट से कोई Gmail ID नहीं जुड़ी है।', 'email_missing');
    }

    // Strict 2FA: do NOT issue session token yet — send mandatory OTP strictly to registered Gmail!
    const sent = await issueEmailOtp(user.email.toLowerCase(), user.phone);
    const payload = {
      ok: true,
      email: user.email.toLowerCase(),
      maskedEmail: maskEmail(user.email),
      expiresAt: sent.expiresAt,
      emailSent: sent.emailSent,
      emailProvider: sent.emailProvider,
      message: sent.emailSent
        ? `पासवर्ड सही है! अब ${maskEmail(user.email)} पर भेजा गया OTP डालें।`
        : 'पासवर्ड सही है! Gmail SMTP सेट होने तक पायलट टेस्ट OTP नीचे दिया गया है।',
    };
    if (!sent.emailSent) payload.devOtp = sent.code;
    return { status: 200, payload };
  }

  // POST /api/auth/login/verify — Complete Login ONLY after valid Gmail OTP!
  if (method === 'POST' && pathname === '/api/auth/login/verify') {
    const email = String(body.email || '').trim().toLowerCase();
    const otp = String(body.otp || '').trim();
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || !/^\d{6}$/.test(otp)) {
      throw new HttpError(400, 'सही Email और 6 अंकों का OTP दर्ज करें।', 'invalid_otp_input');
    }

    consumeValidEmailOtp(email, otp);

    const user = db.prepare('SELECT * FROM users WHERE lower(email) = ?').get(email);
    if (!user) throw new HttpError(404, 'अकाउंट नहीं मिला।', 'account_not_found');
    if (user.status !== 'active') {
      throw new HttpError(403, 'आपका अकाउंट निष्क्रिय है।', 'account_blocked');
    }

    const session = createSessionForUser(user, body.deviceInfo || 'android-login-2fa');
    return {
      status: 200,
      payload: { ok: true, token: session.token, expiresAt: session.expiresAt, user: sanitizeUser(user) },
    };
  }

  // POST /api/auth/forgot-password/start — Send OTP to registered Gmail so user can reset password
  if (method === 'POST' && pathname === '/api/auth/forgot-password/start') {
    const identifier = String(body.identifier || body.email || body.phone || '').trim();
    if (!identifier) {
      throw new HttpError(400, 'कृपया अपना Gmail ID या मोबाइल नंबर दर्ज करें।', 'missing_identifier');
    }

    let user = null;
    if (identifier.includes('@')) {
      user = db.prepare('SELECT * FROM users WHERE lower(email) = ?').get(identifier.toLowerCase());
    } else {
      const normalized = normalizePhone(identifier);
      if (normalized) {
        user = db.prepare('SELECT * FROM users WHERE phone = ?').get(normalized);
      }
    }
    if (!user) {
      throw new HttpError(404, 'यह अकाउंट नहीं मिला। पहले नया अकाउंट (Sign Up) बनाएँ।', 'account_not_found');
    }
    if (!user.email) {
      throw new HttpError(400, 'इस अकाउंट से कोई Gmail ID नहीं जुड़ी है।', 'email_missing');
    }

    const sent = await issueEmailOtp(user.email.toLowerCase(), user.phone);
    const payload = {
      ok: true,
      email: user.email.toLowerCase(),
      maskedEmail: maskEmail(user.email),
      expiresAt: sent.expiresAt,
      emailSent: sent.emailSent,
      message: sent.emailSent
        ? `${maskEmail(user.email)} पर पासवर्ड रीसेट OTP भेजा गया है।`
        : 'Gmail SMTP सेट होने तक पायलट टेस्ट OTP नीचे दिया गया है।',
    };
    if (!sent.emailSent) payload.devOtp = sent.code;
    return { status: 200, payload };
  }

  // POST /api/auth/forgot-password/reset — Verify Gmail OTP, set new password, and log user in
  if (method === 'POST' && pathname === '/api/auth/forgot-password/reset') {
    const email = String(body.email || '').trim().toLowerCase();
    const otp = String(body.otp || '').trim();
    const newPassword = String(body.newPassword || '');
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || !/^\d{6}$/.test(otp)) {
      throw new HttpError(400, 'सही Email और 6 अंकों का OTP दर्ज करें।', 'invalid_otp_input');
    }
    if (newPassword.length < 6) {
      throw new HttpError(400, 'नया पासवर्ड कम से कम 6 अक्षरों का रखें।', 'weak_password');
    }

    consumeValidEmailOtp(email, otp);

    const user = db.prepare('SELECT * FROM users WHERE lower(email) = ?').get(email);
    if (!user) throw new HttpError(404, 'अकाउंट नहीं मिला।', 'account_not_found');

    const newHash = hashPassword(newPassword);
    db.prepare('UPDATE users SET password_hash = ?, updated_at = ? WHERE id = ?')
      .run(newHash, new Date().toISOString(), user.id);

    const updated = db.prepare('SELECT * FROM users WHERE id = ?').get(user.id);
    const session = createSessionForUser(updated, body.deviceInfo || 'android-forgot-reset');
    return {
      status: 200,
      payload: {
        ok: true,
        token: session.token,
        expiresAt: session.expiresAt,
        user: sanitizeUser(updated),
        message: 'पासवर्ड बदल दिया गया और लॉगिन सफल हुआ!',
      },
    };
  }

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
    const verified = await verifyFirebaseIdToken(idToken, config.firebaseProjectId, { requirePhone: false });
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
        body.name || verified.name || null,
        email || null,
        body.photoUrl || verified.picture || null,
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

    const emailResult = await sendOtpEmail({
      to: email,
      code,
      ttlMinutes: config.otpTtlMinutes,
    });
    const sentLive = emailResult.sent;

    const payload = {
      ok: true,
      email,
      expiresAt,
      emailSent: sentLive,
      emailProvider: emailResult.provider,
      message: sentLive
        ? `${email} के इनबॉक्स (या Spam) में OTP कोड भेज दिया गया है।`
        : 'Gmail SMTP सेट होने तक पायलट टेस्ट OTP नीचे दिया गया है (Render में GMAIL_USER और GMAIL_APP_PASSWORD जोड़ें)।',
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
    if (config.authMode === 'firebase' && !config.exposeDevOtp && !isOpenWaConfigured() && !isFast2SmsConfigured()) {
      throw new HttpError(
        403,
        'OTP सेवा अभी उपलब्ध नहीं है। कृपया सपोर्ट से संपर्क करें।',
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

    let smsSent = false;
    if (isFast2SmsConfigured()) {
      try {
        const smsRes = await sendFast2SmsOtp(phone, code);
        smsSent = smsRes.sent === true;
      } catch (_) {}
    }

    let whatsappSent = false;
    if (!smsSent && isOpenWaConfigured()) {
      try {
        const waRes = await sendWhatsAppOtp(phone, code);
        whatsappSent = waRes.sent === true;
      } catch (_) {}
    }

    const delivered = smsSent || whatsappSent;
    const payload = {
      ok: true,
      phone,
      expiresAt,
      ttlMinutes: config.otpTtlMinutes,
      smsSent,
      whatsappSent,
      message: smsSent
        ? 'आपके मोबाइल नंबर पर SMS OTP भेजा गया है।'
        : (whatsappSent
            ? 'आपके WhatsApp पर 6 अंकों का OTP भेजा गया है।'
            : 'OTP भेजा गया। (OTP sent successfully.)'),
    };
    if (!delivered && config.exposeDevOtp) {
      payload.devOtp = code;
    }
    return { status: 200, payload };
  }

  // POST /api/auth/verify-otp
  if (method === 'POST' && pathname === '/api/auth/verify-otp') {
    if (config.authMode === 'firebase' && !config.exposeDevOtp && !isOpenWaConfigured()) {
      throw new HttpError(
        403,
        'OTP सेवा अभी उपलब्ध नहीं है। कृपया सपोर्ट से संपर्क करें।',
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

  // POST /api/users/documents (KYC / DL / RC / Insurance / Vehicle Photo real upload)
  if (method === 'POST' && pathname === '/api/users/documents') {
    const user = requireAuth(db, req);
    const allowed = ['identity', 'driving_license', 'rc', 'insurance', 'vehicle_photo', 'permit'];
    if (!allowed.includes(body.docType)) {
      throw new HttpError(400, 'Invalid document type', 'invalid_doc_type');
    }
    const rawNum = String(body.docNumber || '').trim();
    const masked = rawNum.length > 4
      ? `${'*'.repeat(rawNum.length - 4)}${rawNum.slice(-4)}`
      : rawNum;
    const fileRef = body.fileRef ? String(body.fileRef) : null;
    const now = new Date().toISOString();

    const existing = db.prepare(`
      SELECT id FROM documents WHERE user_id = ? AND doc_type = ? ORDER BY created_at DESC LIMIT 1
    `).get(user.id, body.docType);

    let id;
    if (existing) {
      id = existing.id;
      db.prepare(`
        UPDATE documents SET doc_number_masked = ?, file_ref = COALESCE(?, file_ref),
          status = 'pending', reviewer_note = NULL, created_at = ?
        WHERE id = ?
      `).run(masked || null, fileRef, now, id);
    } else {
      id = crypto.randomUUID();
      db.prepare(`
        INSERT INTO documents (id, user_id, doc_type, doc_number_masked, file_ref, status, created_at)
        VALUES (?, ?, ?, ?, ?, 'pending', ?)
      `).run(id, user.id, body.docType, masked || null, fileRef, now);
    }

    return {
      status: 201,
      payload: {
        ok: true,
        document: {
          id,
          docType: body.docType,
          docNumberMasked: masked,
          fileRef,
          status: 'pending',
          createdAt: now,
        },
      },
    };
  }

  // GET /api/users/documents — Fetch all uploaded KYC & vehicle documents with previews
  if (method === 'GET' && pathname === '/api/users/documents') {
    const user = requireAuth(db, req);
    const docs = db.prepare(`
      SELECT id, doc_type, doc_number_masked, file_ref, status, reviewer_note, created_at
      FROM documents WHERE user_id = ? ORDER BY created_at DESC
    `).all(user.id);
    return {
      status: 200,
      payload: {
        ok: true,
        documents: docs.map((d) => ({
          id: d.id,
          docType: d.doc_type,
          docNumberMasked: d.doc_number_masked,
          fileRef: d.file_ref,
          status: d.status,
          reviewerNote: d.reviewer_note,
          createdAt: d.created_at,
        })),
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
