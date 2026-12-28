'use strict';

const config = require('../config');

function isFast2SmsConfigured() {
  return Boolean(config.fast2sms && config.fast2sms.apiKey);
}

/**
 * Sends a 6-digit OTP SMS to an Indian 10-digit mobile number via Fast2SMS.
 * Uses route='otp' (https://www.fast2sms.com/dev/bulkV2).
 */
async function sendFast2SmsOtp(phone, code) {
  if (!isFast2SmsConfigured()) {
    return { sent: false, reason: 'fast2sms_not_configured' };
  }
  const digits = String(phone || '').replace(/\D/g, '');
  const tenDigit = digits.length >= 10 ? digits.slice(-10) : digits;
  if (tenDigit.length !== 10) {
    return { sent: false, reason: 'invalid_phone' };
  }

  const res = await fetch('https://www.fast2sms.com/dev/bulkV2', {
    method: 'POST',
    headers: {
      authorization: config.fast2sms.apiKey,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      route: 'q',
      message: `Your ChaloGo OTP is ${code}. Valid for 5 minutes. Do not share it with anyone.`,
      language: 'english',
      flash: 0,
      numbers: tenDigit,
    }),
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok || data.return === false) {
    throw new Error(Array.isArray(data.message) ? data.message.join(', ') : (data.message || `Fast2SMS error ${res.status}`));
  }
  return { sent: true, data };
}

module.exports = { isFast2SmsConfigured, sendFast2SmsOtp };
