'use strict';

const crypto = require('node:crypto');
const { HttpError } = require('./http');

function timingSafeHexEqual(a, b) {
  if (typeof a !== 'string' || typeof b !== 'string') return false;
  const bufA = Buffer.from(a.toLowerCase(), 'utf8');
  const bufB = Buffer.from(b.toLowerCase(), 'utf8');
  if (bufA.length !== bufB.length) return false;
  return crypto.timingSafeEqual(bufA, bufB);
}

/**
 * Verifies Razorpay Checkout signature: HMAC_SHA256(order_id + "|" + payment_id, keySecret)
 */
function verifyRazorpayPaymentSignature({ orderId, paymentId, signature, keySecret }) {
  if (!orderId || !paymentId || !signature || !keySecret) return false;
  const expected = crypto
    .createHmac('sha256', keySecret)
    .update(`${orderId}|${paymentId}`)
    .digest('hex');
  return timingSafeHexEqual(expected, signature);
}

/**
 * Verifies Razorpay Webhook signature: HMAC_SHA256(rawBody, webhookSecret)
 */
function verifyRazorpayWebhookSignature({ rawBody, signature, webhookSecret }) {
  if (!rawBody || !signature || !webhookSecret) return false;
  const expected = crypto
    .createHmac('sha256', webhookSecret)
    .update(rawBody)
    .digest('hex');
  return timingSafeHexEqual(expected, signature);
}

/**
 * Creates a real Razorpay Order using the official Orders REST API (amount in paise).
 */
async function createRazorpayOrder({ keyId, keySecret, amountInr, receipt, notes = {} }) {
  if (!keyId || !keySecret) {
    throw new HttpError(
      503,
      'Razorpay कुंजियाँ (RAZORPAY_KEY_ID / RAZORPAY_KEY_SECRET) सर्वर पर सेट नहीं हैं।',
      'razorpay_not_configured'
    );
  }
  const amountPaise = Math.round(Number(amountInr) * 100);
  if (!Number.isFinite(amountPaise) || amountPaise < 100) {
    throw new HttpError(400, 'न्यूनतम भुगतान राशि ₹1 होनी चाहिए।', 'invalid_amount');
  }

  const auth = Buffer.from(`${keyId}:${keySecret}`).toString('base64');
  const res = await fetch('https://api.razorpay.com/v1/orders', {
    method: 'POST',
    headers: {
      Authorization: `Basic ${auth}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      amount: amountPaise,
      currency: 'INR',
      receipt: String(receipt).slice(0, 40),
      notes,
    }),
    signal: AbortSignal.timeout(10000),
  });

  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    const desc = data?.error?.description || 'Razorpay ऑर्डर बनाने में समस्या आई।';
    throw new HttpError(502, desc, 'razorpay_order_failed', data?.error || null);
  }
  return data;
}

module.exports = {
  verifyRazorpayPaymentSignature,
  verifyRazorpayWebhookSignature,
  createRazorpayOrder,
};
