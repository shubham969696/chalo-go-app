'use strict';

const crypto = require('node:crypto');
const { HttpError } = require('./http');

const GOOGLE_CERTS_URL =
  'https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com';

let cachedCerts = null;
let cachedCertsExpiresAt = 0;

function base64UrlDecode(str) {
  const padded = str.replace(/-/g, '+').replace(/_/g, '/');
  const padLen = (4 - (padded.length % 4)) % 4;
  return Buffer.from(padded + '='.repeat(padLen), 'base64');
}

async function fetchGooglePublicCerts() {
  if (cachedCerts && Date.now() < cachedCertsExpiresAt) {
    return cachedCerts;
  }
  const res = await fetch(GOOGLE_CERTS_URL, { signal: AbortSignal.timeout(8000) });
  if (!res.ok) {
    throw new HttpError(502, 'Firebase प्रमाणपत्र लोड नहीं हो सके।', 'firebase_certs_unavailable');
  }
  const certs = await res.json();
  const cacheControl = res.headers.get('cache-control') || '';
  const maxAgeMatch = cacheControl.match(/max-age=(\d+)/i);
  const maxAgeSec = maxAgeMatch ? Math.min(Number(maxAgeMatch[1]), 86400) : 3600;
  cachedCerts = certs;
  cachedCertsExpiresAt = Date.now() + maxAgeSec * 1000;
  return certs;
}

/**
 * Cryptographically verifies a Firebase Phone Auth ID Token (RS256 JWT)
 * using Google's official public certificates — zero external packages required.
 *
 * Accepts an optional `certsOverride` + `nowSec` for deterministic unit testing.
 */
async function verifyFirebaseIdToken(idToken, projectId, options = {}) {
  if (!projectId) {
    throw new HttpError(
      503,
      'FIREBASE_PROJECT_ID सर्वर पर कॉन्फ़िगर नहीं है।',
      'firebase_not_configured'
    );
  }
  if (!idToken || typeof idToken !== 'string') {
    throw new HttpError(400, 'Firebase ID token आवश्यक है।', 'missing_id_token');
  }

  const parts = idToken.split('.');
  if (parts.length !== 3) {
    throw new HttpError(401, 'अमान्य Firebase ID token।', 'invalid_id_token');
  }

  let header;
  let payload;
  try {
    header = JSON.parse(base64UrlDecode(parts[0]).toString('utf8'));
    payload = JSON.parse(base64UrlDecode(parts[1]).toString('utf8'));
  } catch {
    throw new HttpError(401, 'अमान्य Firebase token फॉर्मेट।', 'invalid_id_token');
  }

  if (header.alg !== 'RS256' || !header.kid) {
    throw new HttpError(401, 'अमान्य Firebase token algorithm/kid।', 'invalid_id_token');
  }

  const certs = options.certsOverride || (await fetchGooglePublicCerts());
  const certPem = certs[header.kid];
  if (!certPem) {
    throw new HttpError(401, 'Firebase token कुंजी मान्य नहीं है।', 'invalid_token_key');
  }

  const signingInput = `${parts[0]}.${parts[1]}`;
  const signature = base64UrlDecode(parts[2]);
  const isValid = crypto.verify(
    'RSA-SHA256',
    Buffer.from(signingInput, 'utf8'),
    certPem,
    signature
  );
  if (!isValid) {
    throw new HttpError(401, 'Firebase token सिग्नेचर अमान्य है।', 'invalid_token_signature');
  }

  const nowSec = options.nowSec ?? Math.floor(Date.now() / 1000);
  const expectedIssuer = `https://securetoken.google.com/${projectId}`;

  if (payload.aud !== projectId) {
    throw new HttpError(401, 'Firebase token audience मेल नहीं खाता।', 'invalid_token_aud');
  }
  if (payload.iss !== expectedIssuer) {
    throw new HttpError(401, 'Firebase token issuer मेल नहीं खाता।', 'invalid_token_iss');
  }
  if (!payload.sub || typeof payload.sub !== 'string') {
    throw new HttpError(401, 'Firebase token subject अनुपस्थित है।', 'invalid_token_sub');
  }
  if (typeof payload.exp !== 'number' || payload.exp <= nowSec) {
    throw new HttpError(401, 'Firebase token की समय सीमा समाप्त हो गई है।', 'token_expired');
  }
  if (typeof payload.iat !== 'number' || payload.iat > nowSec + 60) {
    throw new HttpError(401, 'Firebase token समय अमान्य है।', 'invalid_token_iat');
  }
  if (options.requirePhone !== false && !payload.phone_number) {
    throw new HttpError(400, 'इस Firebase खाते में मोबाइल नंबर सत्यापित नहीं है।', 'phone_not_verified');
  }

  return {
    uid: payload.sub,
    phoneNumber: payload.phone_number || null,
    email: payload.email || null,
    name: payload.name || null,
    picture: payload.picture || null,
    firebase: payload.firebase || {},
  };
}

module.exports = { verifyFirebaseIdToken };
