'use strict';

const config = require('../config');

function isOpenWaConfigured() {
  return Boolean(config.openwa.baseUrl && config.openwa.appSlug && config.openwa.apiKey);
}

/**
 * Formats an Indian 10-digit mobile number to WhatsApp format `91XXXXXXXXXX`.
 */
function formatWaPhone(phone) {
  const digits = String(phone || '').replace(/\D/g, '');
  if (digits.length === 10) return `91${digits}`;
  if (digits.length === 12 && digits.startsWith('91')) return digits;
  return digits;
}

/**
 * Sends a WhatsApp OTP through the deployed OpenWA-OTP server.
 */
async function sendWhatsAppOtp(phone, customCode = null) {
  if (!isOpenWaConfigured()) {
    return { sent: false, reason: 'openwa_not_configured' };
  }
  const waPhone = formatWaPhone(phone);
  const url = `${config.openwa.baseUrl}/api/v1/apps/${encodeURIComponent(config.openwa.appSlug)}/send-otp`;
  const body = { phone: waPhone };
  if (customCode) body.otp = String(customCode);

  const res = await fetch(url, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'x-api-key': config.openwa.apiKey,
    },
    body: JSON.stringify(body),
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    throw new Error(data.error || data.message || `OpenWA error ${res.status}`);
  }
  return { sent: true, data };
}

/**
 * Verifies a WhatsApp OTP via OpenWA-OTP.
 */
async function verifyWhatsAppOtp(phone, otp) {
  if (!isOpenWaConfigured()) {
    return { verified: false, reason: 'openwa_not_configured' };
  }
  const waPhone = formatWaPhone(phone);
  const url = `${config.openwa.baseUrl}/api/v1/apps/${encodeURIComponent(config.openwa.appSlug)}/verify-otp`;
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'x-api-key': config.openwa.apiKey,
    },
    body: JSON.stringify({ phone: waPhone, otp: String(otp).trim() }),
  });
  const data = await res.json().catch(() => ({}));
  return { verified: res.ok && (data.valid !== false && data.verified !== false), data };
}

module.exports = { isOpenWaConfigured, formatWaPhone, sendWhatsAppOtp, verifyWhatsAppOtp };
