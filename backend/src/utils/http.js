'use strict';

const crypto = require('node:crypto');

class HttpError extends Error {
  constructor(status, message, code = 'error', details = null) {
    super(message);
    this.status = status;
    this.code = code;
    this.details = details;
  }
}

function sha256(text) {
  return crypto.createHash('sha256').update(String(text)).digest('hex');
}

function hashPassword(password) {
  const salt = crypto.randomBytes(16).toString('hex');
  const derived = crypto.scryptSync(String(password), salt, 64).toString('hex');
  return `${salt}:${derived}`;
}

function verifyPassword(password, storedHash) {
  if (!storedHash || !String(storedHash).includes(':')) return false;
  const [salt, keyHex] = String(storedHash).split(':');
  if (!salt || !keyHex) return false;
  try {
    const derived = crypto.scryptSync(String(password), salt, 64);
    const keyBuf = Buffer.from(keyHex, 'hex');
    if (derived.length !== keyBuf.length) return false;
    return crypto.timingSafeEqual(derived, keyBuf);
  } catch {
    return false;
  }
}

function maskEmail(email) {
  const [local, domain] = String(email || '').split('@');
  if (!local || !domain) return email;
  const head = local.slice(0, Math.min(2, local.length));
  return `${head}***@${domain}`;
}

function generateOtp(length = 6) {
  const digits = '0123456789';
  let out = '';
  const bytes = crypto.randomBytes(length);
  for (let i = 0; i < length; i++) {
    out += digits[bytes[i] % 10];
  }
  return out;
}

function normalizePhone(raw) {
  if (!raw) return '';
  const digits = String(raw).replace(/\D/g, '');
  if (digits.length === 10) return `+91${digits}`;
  if (digits.length === 12 && digits.startsWith('91')) return `+${digits}`;
  if (digits.length >= 10 && digits.length <= 15) return `+${digits}`;
  return '';
}

function sendJson(res, status, payload, corsOrigin = '*') {
  const body = JSON.stringify(payload);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Access-Control-Allow-Origin': corsOrigin,
    'Access-Control-Allow-Methods': 'GET, POST, PUT, PATCH, DELETE, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization, Idempotency-Key, X-Razorpay-Signature',
    'X-Content-Type-Options': 'nosniff',
  });
  res.end(body);
}

function readRawBody(req, maxBytes = 4 * 1024 * 1024) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let size = 0;
    req.on('data', (chunk) => {
      size += chunk.length;
      if (size > maxBytes) {
        reject(new HttpError(413, 'Request body too large', 'payload_too_large'));
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
    req.on('error', reject);
  });
}

async function readJsonBody(req, maxBytes = 1024 * 1024) {
  const data = await readRawBody(req, maxBytes);
  if (!data.trim()) return {};
  try {
    return JSON.parse(data);
  } catch {
    throw new HttpError(400, 'Invalid JSON body', 'invalid_json');
  }
}

function extractToken(req) {
  const auth = req.headers.authorization || '';
  if (auth.toLowerCase().startsWith('bearer ')) {
    return auth.slice(7).trim();
  }
  return null;
}

function requireAuth(db, req) {
  const token = extractToken(req);
  if (!token) {
    throw new HttpError(401, 'Authentication required', 'unauthorized');
  }
  const tokenHash = sha256(token);
  const row = db.prepare(`
    SELECT s.user_id, s.expires_at, u.*
    FROM sessions s
    JOIN users u ON u.id = s.user_id
    WHERE s.token_hash = ?
  `).get(tokenHash);

  if (!row) {
    throw new HttpError(401, 'Invalid or expired session', 'invalid_session');
  }
  if (Date.parse(row.expires_at) < Date.now()) {
    db.prepare('DELETE FROM sessions WHERE token_hash = ?').run(tokenHash);
    throw new HttpError(401, 'Session expired', 'session_expired');
  }
  if (row.status !== 'active') {
    throw new HttpError(403, 'Account is not active', 'account_suspended');
  }
  return row;
}

function sanitizeUser(u) {
  if (!u) return null;
  return {
    id: u.id,
    phone: u.phone,
    name: u.name,
    email: u.email,
    gender: u.gender || null,
    authProvider: u.auth_provider || 'phone',
    photoUrl: u.photo_url,
    language: u.language,
    roleFlags: u.role_flags ? u.role_flags.split(',') : ['rider', 'sender'],
    isAdmin: Boolean(u.is_admin),
    status: u.status,
    termsAccepted: Boolean(u.terms_accepted_at),
    termsAcceptedAt: u.terms_accepted_at,
    ratingAvg: Number(u.rating_avg || 5.0),
    ratingCount: Number(u.rating_count || 0),
    walletBalance: Number(u.wallet_balance || 0),
    createdAt: u.created_at,
  };
}

function publicUserSnippet(u, { includePhone = false } = {}) {
  if (!u) return null;
  const out = {
    id: u.id,
    name: u.name || 'Chalo Go User',
    photoUrl: u.photo_url,
    ratingAvg: Number(u.rating_avg || 5.0),
    ratingCount: Number(u.rating_count || 0),
  };
  if (includePhone && u.phone && !String(u.phone).startsWith('pending:')) {
    out.phone = u.phone;
  }
  return out;
}

module.exports = {
  HttpError,
  sha256,
  hashPassword,
  verifyPassword,
  maskEmail,
  generateOtp,
  normalizePhone,
  sendJson,
  readRawBody,
  readJsonBody,
  extractToken,
  requireAuth,
  sanitizeUser,
  publicUserSnippet,
};
