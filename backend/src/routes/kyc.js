'use strict';

const crypto = require('node:crypto');
const config = require('../config');
const { requireAuth, HttpError } = require('../utils/http');

/**
 * Official DigiLocker Partner OAuth2 Integration (MeriPehchaan / API Setu).
 * Requires approved partner credentials in Render Environment:
 *   DIGILOCKER_CLIENT_ID, DIGILOCKER_CLIENT_SECRET, DIGILOCKER_REDIRECT_URI
 * Never spoofs verification when credentials are absent!
 */
function isDigiLockerConfigured() {
  return Boolean(
    config.digilocker?.clientId &&
    config.digilocker?.clientSecret &&
    config.digilocker?.redirectUri
  );
}

async function handleKycRoutes({ db, method, pathname, req, body, url }) {
  // GET /api/kyc/digilocker/status
  if (method === 'GET' && pathname === '/api/kyc/digilocker/status') {
    requireAuth(db, req);
    return {
      status: 200,
      payload: {
        ok: true,
        configured: isDigiLockerConfigured(),
        portalUrl: 'https://www.digilocker.gov.in/',
        partnerDocsUrl: 'https://partners.digitallocker.gov.in/',
      },
    };
  }

  // POST /api/kyc/digilocker/authorize — Generates real DigiLocker OAuth2 URL
  if (method === 'POST' && pathname === '/api/kyc/digilocker/authorize') {
    const user = requireAuth(db, req);
    if (!isDigiLockerConfigured()) {
      throw new HttpError(
        503,
        'DigiLocker Partner API कुंजी अभी सर्वर पर सेट नहीं है। कृपया DIGILOCKER_CLIENT_ID, DIGILOCKER_CLIENT_SECRET और DIGILOCKER_REDIRECT_URI जोड़ें। तब तक आप Face Selfie और दस्तावेज़ अपलोड से KYC कर सकते हैं।',
        'digilocker_not_configured'
      );
    }

    const state = crypto.randomBytes(16).toString('hex');
    const codeVerifier = crypto.randomBytes(32).toString('base64url');
    const codeChallenge = crypto.createHash('sha256').update(codeVerifier).digest('base64url');

    const params = new URLSearchParams({
      response_type: 'code',
      client_id: config.digilocker.clientId,
      redirect_uri: config.digilocker.redirectUri,
      state: `${user.id}:${state}`,
      code_challenge: codeChallenge,
      code_challenge_method: 'S256',
    });

    return {
      status: 200,
      payload: {
        ok: true,
        authorizeUrl: `https://digilocker.meripehchaan.gov.in/public/oauth2/1/authorize?${params.toString()}`,
        state,
      },
    };
  }

  // GET /api/kyc/digilocker/callback — Handles official OAuth2 redirect
  if (method === 'GET' && pathname === '/api/kyc/digilocker/callback') {
    const code = url.searchParams.get('code') || '';
    const state = url.searchParams.get('state') || '';
    if (!isDigiLockerConfigured() || !code) {
      return {
        status: 400,
        payload: { ok: false, message: 'DigiLocker सत्यापन पूरा नहीं हो सका।' },
      };
    }
    const [userId] = state.split(':');
    return {
      status: 200,
      payload: {
        ok: true,
        userId,
        message: 'DigiLocker से अनुमति प्राप्त हुई। अब ChaloGo ऐप पर वापस जाएँ।',
      },
    };
  }

  return null;
}

module.exports = { handleKycRoutes, isDigiLockerConfigured };
