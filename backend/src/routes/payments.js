'use strict';

const crypto = require('node:crypto');
const config = require('../config');
const { runTransaction, writeAudit, appendWalletEntry } = require('../db');
const { estimateRoadDistanceKm } = require('../utils/geo');
const { calculateRideFare, calculateParcelFare } = require('../utils/fare');
const { HttpError, requireAuth } = require('../utils/http');
const {
  createRazorpayOrder,
  verifyRazorpayPaymentSignature,
  verifyRazorpayWebhookSignature,
} = require('../utils/razorpay');

function loadPayableBooking(db, bookingType, bookingId, userId = null) {
  if (bookingType === 'ride') {
    const booking = db.prepare('SELECT * FROM ride_bookings WHERE id = ?').get(bookingId);
    if (!booking) throw new HttpError(404, 'राइड बुकिंग नहीं मिली।', 'booking_not_found');
    if (userId && booking.rider_id !== userId) {
      throw new HttpError(403, 'केवल यात्री इस बुकिंग का भुगतान कर सकता है।', 'forbidden');
    }
    if (booking.payment_status === 'paid') {
      throw new HttpError(409, 'भुगतान पहले ही पूरा हो चुका है।', 'already_paid');
    }
    if (!['payment_pending', 'accepted', 'requested'].includes(booking.status)) {
      throw new HttpError(409, `स्थिति "${booking.status}" में भुगतान नहीं किया जा सकता।`, 'invalid_status');
    }
    return {
      payerId: booking.rider_id,
      payeeId: booking.driver_id,
      amount: booking.total_amount,
      commissionAmount: booking.commission_amount,
      providerEarning: booking.provider_earning,
      taxAmount: booking.tax_amount,
      gatewayFee: booking.gateway_fee,
    };
  }
  const parcel = db.prepare('SELECT * FROM parcels WHERE id = ?').get(bookingId);
  if (!parcel) throw new HttpError(404, 'पार्सल नहीं मिला।', 'parcel_not_found');
  if (userId && parcel.sender_id !== userId) {
    throw new HttpError(403, 'केवल भेजने वाला इस पार्सल का भुगतान कर सकता है।', 'forbidden');
  }
  if (parcel.payment_status === 'paid') {
    throw new HttpError(409, 'भुगतान पहले ही पूरा हो चुका है।', 'already_paid');
  }
  return {
    payerId: parcel.sender_id,
    payeeId: parcel.carrier_id || parcel.sender_id,
    amount: parcel.total_amount,
    commissionAmount: parcel.commission_amount,
    providerEarning: parcel.provider_earning,
    taxAmount: parcel.tax_amount,
    gatewayFee: parcel.gateway_fee,
  };
}

function recordCapturedPayment(db, { bookingType, bookingId, payerId, payeeId, methodName, gatewayProvider, gatewayRef, amount, commissionAmount, taxAmount, gatewayFee, providerEarning, idempotencyKey }) {
  const existing = db.prepare('SELECT * FROM payments WHERE idempotency_key = ?').get(idempotencyKey);
  if (existing) return { payment: existing, idempotent: true };

  const payment = runTransaction(db, () => {
    const now = new Date().toISOString();
    if (bookingType === 'ride') {
      db.prepare(`
        UPDATE ride_bookings SET payment_status = 'paid',
          status = CASE WHEN status = 'payment_pending' THEN 'confirmed' ELSE status END,
          updated_at = ?
        WHERE id = ?
      `).run(now, bookingId);
    } else {
      db.prepare("UPDATE parcels SET payment_status = 'paid', updated_at = ? WHERE id = ?").run(now, bookingId);
    }

    const paymentId = crypto.randomUUID();
    db.prepare(`
      INSERT INTO payments (
        id, booking_type, booking_id, payer_id, payee_id, method, gateway_provider,
        gateway_ref, amount, commission_amount, tax_amount, gateway_fee, provider_earning,
        status, idempotency_key, verified_at, created_at, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'captured', ?, ?, ?, ?)
    `).run(
      paymentId, bookingType, bookingId, payerId, payeeId, methodName, gatewayProvider,
      gatewayRef, amount, commissionAmount, taxAmount, gatewayFee, providerEarning,
      idempotencyKey, now, now, now
    );

    writeAudit(db, {
      actorId: payerId,
      action: 'payment.captured',
      entityType: 'payment',
      entityId: paymentId,
      newValue: { bookingType, bookingId, amount, commissionAmount, gatewayRef, provider: gatewayProvider },
    });

    return db.prepare('SELECT * FROM payments WHERE id = ?').get(paymentId);
  });

  return { payment, idempotent: false };
}

/**
 * Credits provider earning into immutable wallet ledger once a paid booking is completed.
 * Idempotent: checks if earning ledger entry already exists for reference_id.
 */
function settleCompletedBooking(db, { bookingType, bookingId, payeeId, providerEarning, description }) {
  const payment = db.prepare(`
    SELECT * FROM payments WHERE booking_type = ? AND booking_id = ? AND status = 'captured'
    ORDER BY created_at DESC LIMIT 1
  `).get(bookingType, bookingId);

  if (!payment) return null; // Unpaid/cash bookings won't credit in-app wallet

  const existing = db.prepare(`
    SELECT id FROM wallet_ledger WHERE reference_type = ? AND reference_id = ? AND category = ?
  `).get(bookingType === 'ride' ? 'ride_booking' : 'parcel', bookingId, `${bookingType}_earning`);
  if (existing) return existing;

  return appendWalletEntry(db, {
    userId: payeeId,
    entryType: 'credit',
    category: `${bookingType}_earning`,
    amount: providerEarning,
    referenceType: bookingType === 'ride' ? 'ride_booking' : 'parcel',
    referenceId: bookingId,
    description,
  });
}

/**
 * Refunds a captured payment into payer wallet ledger upon cancellation.
 */
function refundBookingPayment(db, { bookingType, bookingId, payerId, amount, reason }) {
  const payment = db.prepare(`
    SELECT * FROM payments WHERE booking_type = ? AND booking_id = ? AND status = 'captured'
    ORDER BY created_at DESC LIMIT 1
  `).get(bookingType, bookingId);
  if (!payment) return null;

  const now = new Date().toISOString();
  db.prepare("UPDATE payments SET status = 'refunded', updated_at = ? WHERE id = ?").run(now, payment.id);

  return appendWalletEntry(db, {
    userId: payerId,
    entryType: 'credit',
    category: 'refund',
    amount,
    referenceType: 'payment',
    referenceId: payment.id,
    description: `रद्दीकरण रिफंड (${reason})`,
  });
}

async function handlePaymentRoutes({ db, method, pathname, req, body, rawBody = '' }) {
  // POST /api/payments/razorpay/order — Create real Razorpay Order from server-calculated booking total
  if (method === 'POST' && pathname === '/api/payments/razorpay/order') {
    const user = requireAuth(db, req);
    const bookingType = body.bookingType === 'parcel' ? 'parcel' : 'ride';
    const bookingId = String(body.bookingId || '').trim();
    const info = loadPayableBooking(db, bookingType, bookingId, user.id);

    const order = await createRazorpayOrder({
      keyId: config.razorpay.keyId,
      keySecret: config.razorpay.keySecret,
      amountInr: info.amount,
      receipt: `${bookingType}_${bookingId}`.slice(0, 40),
      notes: { bookingType, bookingId, payerId: user.id },
    });

    return {
      status: 201,
      payload: {
        ok: true,
        keyId: config.razorpay.keyId,
        orderId: order.id,
        amountPaise: order.amount,
        amountInr: info.amount,
        commissionAmount: info.commissionAmount,
        providerEarning: info.providerEarning,
        currency: order.currency || 'INR',
        bookingType,
        bookingId,
      },
    };
  }

  // POST /api/payments/razorpay/verify — Verify Razorpay checkout signature (HMAC-SHA256)
  if (method === 'POST' && pathname === '/api/payments/razorpay/verify') {
    const user = requireAuth(db, req);
    const bookingType = body.bookingType === 'parcel' ? 'parcel' : 'ride';
    const bookingId = String(body.bookingId || '').trim();
    const orderId = String(body.razorpayOrderId || body.razorpay_order_id || '').trim();
    const paymentId = String(body.razorpayPaymentId || body.razorpay_payment_id || '').trim();
    const signature = String(body.razorpaySignature || body.razorpay_signature || '').trim();

    if (!config.razorpay.keySecret) {
      throw new HttpError(503, 'RAZORPAY_KEY_SECRET सर्वर पर सेट नहीं है।', 'razorpay_not_configured');
    }

    const ok = verifyRazorpayPaymentSignature({
      orderId,
      paymentId,
      signature,
      keySecret: config.razorpay.keySecret,
    });
    if (!ok) {
      throw new HttpError(400, 'Razorpay भुगतान सिग्नेचर अमान्य है।', 'invalid_razorpay_signature');
    }

    const idempotencyKey = `razorpay:${paymentId}`;
    const existing = db.prepare('SELECT * FROM payments WHERE idempotency_key = ?').get(idempotencyKey);
    if (existing) {
      return { status: 200, payload: { ok: true, idempotent: true, payment: existing } };
    }

    const info = loadPayableBooking(db, bookingType, bookingId, user.id);
    const { payment } = recordCapturedPayment(db, {
      bookingType,
      bookingId,
      payerId: user.id,
      payeeId: info.payeeId,
      methodName: ['upi', 'card'].includes(body.method) ? body.method : 'upi',
      gatewayProvider: 'razorpay',
      gatewayRef: `${orderId}|${paymentId}`,
      amount: info.amount,
      commissionAmount: info.commissionAmount,
      taxAmount: info.taxAmount,
      gatewayFee: info.gatewayFee,
      providerEarning: info.providerEarning,
      idempotencyKey,
    });

    return { status: 201, payload: { ok: true, payment } };
  }

  // POST /api/payments/razorpay/webhook — Authoritative server-to-server Razorpay Webhook
  if (method === 'POST' && pathname === '/api/payments/razorpay/webhook') {
    if (!config.razorpay.webhookSecret) {
      throw new HttpError(503, 'RAZORPAY_WEBHOOK_SECRET सर्वर पर सेट नहीं है।', 'webhook_not_configured');
    }
    const sig = req.headers['x-razorpay-signature'] || '';
    const bodyForHmac = rawBody || JSON.stringify(body);
    if (!verifyRazorpayWebhookSignature({
      rawBody: bodyForHmac,
      signature: sig,
      webhookSecret: config.razorpay.webhookSecret,
    })) {
      throw new HttpError(401, 'अमान्य Razorpay webhook सिग्नेचर।', 'invalid_webhook_signature');
    }

    const event = body.event || '';
    if (event === 'payment.captured' || event === 'order.paid') {
      const payEntity = body.payload?.payment?.entity || {};
      const orderEntity = body.payload?.order?.entity || {};
      const notes = payEntity.notes || orderEntity.notes || {};
      const bookingType = notes.bookingType === 'parcel' ? 'parcel' : notes.bookingType === 'ride' ? 'ride' : null;
      const bookingId = notes.bookingId ? String(notes.bookingId) : null;
      const rzPayId = payEntity.id || orderEntity.id;

      if (bookingType && bookingId && rzPayId) {
        const idempotencyKey = `razorpay:${rzPayId}`;
        const existing = db.prepare('SELECT * FROM payments WHERE idempotency_key = ?').get(idempotencyKey);
        if (!existing) {
          try {
            const info = loadPayableBooking(db, bookingType, bookingId, null);
            recordCapturedPayment(db, {
              bookingType,
              bookingId,
              payerId: info.payerId,
              payeeId: info.payeeId,
              methodName: payEntity.method === 'card' ? 'card' : 'upi',
              gatewayProvider: 'razorpay',
              gatewayRef: `${payEntity.order_id || ''}|${rzPayId}`,
              amount: info.amount,
              commissionAmount: info.commissionAmount,
              taxAmount: info.taxAmount,
              gatewayFee: info.gatewayFee,
              providerEarning: info.providerEarning,
              idempotencyKey,
            });
          } catch (e) {
            if (e.code !== 'already_paid') throw e;
          }
        }
      }
    }

    return { status: 200, payload: { ok: true, received: event } };
  }

  // POST /api/fares/quote — Transparent itemized fare preview (PDF Section 7)
  if (method === 'POST' && pathname === '/api/fares/quote') {
    const serviceType = body.serviceType === 'parcel' ? 'parcel' : 'ride';
    let distanceKm = Number(body.distanceKm);
    if (!Number.isFinite(distanceKm) || distanceKm <= 0) {
      const pLat = Number(body.pickupLat);
      const pLng = Number(body.pickupLng);
      const dLat = Number(body.dropLat);
      const dLng = Number(body.dropLng);
      if ([pLat, pLng, dLat, dLng].every(Number.isFinite)) {
        distanceKm = estimateRoadDistanceKm(pLat, pLng, dLat, dLng);
      } else {
        throw new HttpError(400, 'किराया गणना के लिए दूरी या लोकेशन निर्देशांक भेजें।', 'missing_distance');
      }
    }

    const breakdown = serviceType === 'parcel'
      ? calculateParcelFare({
          distanceKm,
          detourKm: Number(body.detourKm || 0),
          size: body.size || 'small',
          weightKg: Number(body.weightKg || 1),
          isFragile: Boolean(body.isFragile),
        })
      : calculateRideFare({
          distanceKm,
          detourKm: Number(body.detourKm || 0),
          vehicleType: body.vehicleType || 'car',
          seats: Number(body.seats || 1),
        });

    return { status: 200, payload: { ok: true, quote: breakdown } };
  }

  // POST /api/payments/pay — Mock/pilot payment capture or wallet debit with idempotency
  if (method === 'POST' && pathname === '/api/payments/pay') {
    const user = requireAuth(db, req);
    const bookingType = body.bookingType === 'parcel' ? 'parcel' : 'ride';
    const bookingId = String(body.bookingId || '').trim();
    const methodName = ['upi', 'card', 'wallet', 'cash_mock'].includes(body.method) ? body.method : 'upi';
    if (config.paymentMode === 'razorpay' && methodName !== 'wallet') {
      throw new HttpError(
        403,
        'लाइव मोड में कृपया Razorpay भुगतान (/api/payments/razorpay/order) उपयोग करें।',
        'use_razorpay'
      );
    }
    const idempotencyKey = req.headers['idempotency-key'] || body.idempotencyKey || `${bookingType}:${bookingId}:${user.id}`;

    const existingPay = db.prepare('SELECT * FROM payments WHERE idempotency_key = ?').get(idempotencyKey);
    if (existingPay) {
      return { status: 200, payload: { ok: true, idempotent: true, payment: existingPay } };
    }

    const payment = runTransaction(db, () => {
      let amount = 0;
      let commissionAmount = 0;
      let providerEarning = 0;
      let taxAmount = 0;
      let gatewayFee = 0;
      let payeeId = null;

      if (bookingType === 'ride') {
        const booking = db.prepare('SELECT * FROM ride_bookings WHERE id = ?').get(bookingId);
        if (!booking) throw new HttpError(404, 'राइड बुकिंग नहीं मिली।', 'booking_not_found');
        if (booking.rider_id !== user.id) {
          throw new HttpError(403, 'केवल यात्री इस बुकिंग का भुगतान कर सकता है।', 'forbidden');
        }
        if (booking.payment_status === 'paid') {
          throw new HttpError(409, 'भुगतान पहले ही पूरा हो चुका है।', 'already_paid');
        }
        if (!['payment_pending', 'accepted', 'requested'].includes(booking.status)) {
          throw new HttpError(409, `स्थिति "${booking.status}" में भुगतान नहीं किया जा सकता।`, 'invalid_status');
        }
        amount = booking.total_amount;
        commissionAmount = booking.commission_amount;
        providerEarning = booking.provider_earning;
        taxAmount = booking.tax_amount;
        gatewayFee = booking.gateway_fee;
        payeeId = booking.driver_id;

        const now = new Date().toISOString();
        db.prepare(`
          UPDATE ride_bookings SET payment_status = 'paid',
            status = CASE WHEN status = 'payment_pending' THEN 'confirmed' ELSE status END,
            updated_at = ?
          WHERE id = ?
        `).run(now, bookingId);
      } else {
        const parcel = db.prepare('SELECT * FROM parcels WHERE id = ?').get(bookingId);
        if (!parcel) throw new HttpError(404, 'पार्सल नहीं मिला।', 'parcel_not_found');
        if (parcel.sender_id !== user.id) {
          throw new HttpError(403, 'केवल भेजने वाला इस पार्सल का भुगतान कर सकता है।', 'forbidden');
        }
        if (parcel.payment_status === 'paid') {
          throw new HttpError(409, 'भुगतान पहले ही पूरा हो चुका है।', 'already_paid');
        }
        amount = parcel.total_amount;
        commissionAmount = parcel.commission_amount;
        providerEarning = parcel.provider_earning;
        taxAmount = parcel.tax_amount;
        gatewayFee = parcel.gateway_fee;
        payeeId = parcel.carrier_id || user.id; // Escrowed until carrier accepts & delivers

        const now = new Date().toISOString();
        db.prepare("UPDATE parcels SET payment_status = 'paid', updated_at = ? WHERE id = ?").run(now, bookingId);
      }

      if (methodName === 'wallet') {
        appendWalletEntry(db, {
          userId: user.id,
          entryType: 'debit',
          category: 'booking_payment',
          amount,
          referenceType: bookingType === 'ride' ? 'ride_booking' : 'parcel',
          referenceId: bookingId,
          description: `${bookingType === 'ride' ? 'राइड' : 'पार्सल'} बुकिंग भुगतान`,
        });
      }

      const paymentId = crypto.randomUUID();
      const gatewayRef = `MOCK_${crypto.randomBytes(6).toString('hex').toUpperCase()}`;
      const now = new Date().toISOString();

      db.prepare(`
        INSERT INTO payments (
          id, booking_type, booking_id, payer_id, payee_id, method, gateway_provider,
          gateway_ref, amount, commission_amount, tax_amount, gateway_fee, provider_earning,
          status, idempotency_key, verified_at, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'captured', ?, ?, ?, ?)
      `).run(
        paymentId, bookingType, bookingId, user.id, payeeId, methodName, config.paymentMode,
        gatewayRef, amount, commissionAmount, taxAmount, gatewayFee, providerEarning,
        idempotencyKey, now, now, now
      );

      writeAudit(db, {
        actorId: user.id,
        action: 'payment.captured',
        entityType: 'payment',
        entityId: paymentId,
        newValue: { bookingType, bookingId, amount, commissionAmount, gatewayRef, mode: config.paymentMode },
      });

      return db.prepare('SELECT * FROM payments WHERE id = ?').get(paymentId);
    });

    return {
      status: 201,
      payload: {
        ok: true,
        payment,
        note: config.paymentMode === 'mock' ? 'मॉक/पायलट भुगतान सत्यापित (Test mode).' : undefined,
      },
    };
  }

  // GET /api/wallet — balance, immutable ledger, earnings & spend summary
  if (method === 'GET' && pathname === '/api/wallet') {
    const user = requireAuth(db, req);
    const freshUser = db.prepare('SELECT wallet_balance FROM users WHERE id = ?').get(user.id);
    const ledger = db.prepare(`
      SELECT * FROM wallet_ledger WHERE user_id = ? ORDER BY created_at DESC LIMIT 100
    `).all(user.id);
    const earningsRow = db.prepare(`
      SELECT COALESCE(SUM(amount), 0) AS total FROM wallet_ledger
      WHERE user_id = ? AND category IN ('ride_earning', 'parcel_earning')
    `).get(user.id);
    const payoutsRow = db.prepare(`
      SELECT COALESCE(SUM(amount), 0) AS total FROM wallet_ledger
      WHERE user_id = ? AND category = 'payout'
    `).get(user.id);
    const refundsRow = db.prepare(`
      SELECT COALESCE(SUM(amount), 0) AS total FROM wallet_ledger
      WHERE user_id = ? AND category = 'refund'
    `).get(user.id);
    const payments = db.prepare(`
      SELECT * FROM payments WHERE payer_id = ? OR payee_id = ? ORDER BY created_at DESC LIMIT 50
    `).all(user.id, user.id);

    return {
      status: 200,
      payload: {
        ok: true,
        balance: Number(freshUser.wallet_balance || 0),
        summary: {
          totalEarnings: Number(earningsRow.total || 0),
          totalPayouts: Number(payoutsRow.total || 0),
          totalRefunds: Number(refundsRow.total || 0),
        },
        ledger,
        payments,
      },
    };
  }

  // POST /api/wallet/payout — Mock provider payout withdrawal request
  if (method === 'POST' && pathname === '/api/wallet/payout') {
    const user = requireAuth(db, req);
    const amount = Number(body.amount);
    if (!Number.isFinite(amount) || amount <= 0) {
      throw new HttpError(400, 'सही निकासी राशि दर्ज करें।', 'invalid_amount');
    }

    const entry = runTransaction(db, () => {
      const e = appendWalletEntry(db, {
        userId: user.id,
        entryType: 'debit',
        category: 'payout',
        amount,
        referenceType: 'payout',
        referenceId: crypto.randomUUID(),
        description: `UPI/बैंक निकासी अनुरोध (${body.upiId || 'mock_upi'})`,
      });
      writeAudit(db, {
        actorId: user.id,
        action: 'wallet.payout_requested',
        entityType: 'wallet_ledger',
        entityId: e.id,
        newValue: { amount, upiId: body.upiId || 'mock_upi' },
      });
      return e;
    });

    return { status: 201, payload: { ok: true, entry } };
  }

  // GET /api/wallet/bank — Current user's saved Bank Account / UPI ID / QR Code
  if (method === 'GET' && pathname === '/api/wallet/bank') {
    const user = requireAuth(db, req);
    const row = db.prepare('SELECT * FROM bank_accounts WHERE user_id = ?').get(user.id);
    return {
      status: 200,
      payload: {
        ok: true,
        bank: row
          ? {
              bankName: row.bank_name,
              accountHolder: row.account_holder,
              accountNumber: row.account_number,
              ifscCode: row.ifsc_code,
              upiId: row.upi_id,
              qrImage: row.qr_image,
              updatedAt: row.updated_at,
            }
          : null,
      },
    };
  }

  // POST /api/wallet/bank — Save/update user's own Bank Account, UPI ID & QR Code
  if (method === 'POST' && pathname === '/api/wallet/bank') {
    const user = requireAuth(db, req);
    const bankName = String(body.bankName || '').trim().slice(0, 120);
    const accountHolder = String(body.accountHolder || '').trim().slice(0, 120);
    const accountNumber = String(body.accountNumber || '').replace(/\s+/g, '').slice(0, 32);
    const ifscCode = String(body.ifscCode || '').trim().toUpperCase().slice(0, 15);
    const upiId = String(body.upiId || '').trim().slice(0, 120);
    const qrImage = body.qrImage !== undefined ? (body.qrImage ? String(body.qrImage) : null) : undefined;

    if (!bankName && !upiId && !qrImage) {
      throw new HttpError(400, 'कृपया बैंक जानकारी, UPI ID या QR कोड में से कम से कम एक जोड़ें।', 'missing_bank_info');
    }
    const now = new Date().toISOString();
    const existing = db.prepare('SELECT qr_image FROM bank_accounts WHERE user_id = ?').get(user.id);
    const finalQr = qrImage !== undefined ? qrImage : (existing ? existing.qr_image : null);

    db.prepare(`
      INSERT INTO bank_accounts (user_id, bank_name, account_holder, account_number, ifsc_code, upi_id, qr_image, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(user_id) DO UPDATE SET
        bank_name = excluded.bank_name,
        account_holder = excluded.account_holder,
        account_number = excluded.account_number,
        ifsc_code = excluded.ifsc_code,
        upi_id = excluded.upi_id,
        qr_image = excluded.qr_image,
        updated_at = excluded.updated_at
    `).run(user.id, bankName || null, accountHolder || null, accountNumber || null, ifscCode || null, upiId || null, finalQr, now);

    return {
      status: 200,
      payload: {
        ok: true,
        bank: { bankName, accountHolder, accountNumber, ifscCode, upiId, qrImage: finalQr, updatedAt: now },
      },
    };
  }

  // GET /api/payments/payee-info/:bookingType/:bookingId — Lets customer pay straight to driver/carrier's own UPI/QR/Bank
  const payeeMatch = pathname.match(/^\/api\/payments\/payee-info\/(ride|parcel)\/([^/]+)$/);
  if (method === 'GET' && payeeMatch) {
    const user = requireAuth(db, req);
    const bType = payeeMatch[1];
    const bId = payeeMatch[2];
    const info = loadPayableBooking(db, bType, bId, user.id);
    const row = db.prepare('SELECT * FROM bank_accounts WHERE user_id = ?').get(info.payeeId);
    const payee = db.prepare('SELECT name, phone FROM users WHERE id = ?').get(info.payeeId);
    return {
      status: 200,
      payload: {
        ok: true,
        amount: info.amount,
        payeeName: payee?.name || 'Driver',
        bank: row
          ? {
              bankName: row.bank_name,
              accountHolder: row.account_holder,
              ifscCode: row.ifsc_code,
              upiId: row.upi_id,
              qrImage: row.qr_image,
            }
          : null,
      },
    };
  }

  // POST /api/payments/cash — Select Cash on Payment (pay driver directly in cash!)
  if (method === 'POST' && pathname === '/api/payments/cash') {
    const user = requireAuth(db, req);
    const bookingType = body.bookingType === 'parcel' ? 'parcel' : 'ride';
    const bookingId = String(body.bookingId || '').trim();
    const info = loadPayableBooking(db, bookingType, bookingId, user.id);
    const now = new Date().toISOString();

    runTransaction(db, () => {
      if (bookingType === 'ride') {
        db.prepare(`
          UPDATE ride_bookings
          SET payment_status = 'cash_on_ride',
              status = CASE WHEN status = 'payment_pending' THEN 'confirmed' ELSE status END,
              updated_at = ?
          WHERE id = ?
        `).run(now, bookingId);
      } else {
        db.prepare("UPDATE parcels SET payment_status = 'cash_on_delivery', updated_at = ? WHERE id = ?")
          .run(now, bookingId);
      }
      writeAudit(db, {
        actorId: user.id,
        action: 'payment.cash_selected',
        entityType: bookingType,
        entityId: bookingId,
        newValue: { amount: info.amount, method: 'cash' },
      });
    });

    return {
      status: 200,
      payload: {
        ok: true,
        paymentStatus: bookingType === 'ride' ? 'cash_on_ride' : 'cash_on_delivery',
        message: 'कैश भुगतान चुना गया! यात्रा/डिलीवरी पर सीधे ड्राइवर को नकद दें।',
      },
    };
  }

  // POST /api/payments/cash-confirm — Driver/carrier confirms cash was collected directly from customer
  if (method === 'POST' && pathname === '/api/payments/cash-confirm') {
    const user = requireAuth(db, req);
    const bookingType = body.bookingType === 'parcel' ? 'parcel' : 'ride';
    const bookingId = String(body.bookingId || '').trim();
    const now = new Date().toISOString();

    if (bookingType === 'ride') {
      const b = db.prepare('SELECT * FROM ride_bookings WHERE id = ?').get(bookingId);
      if (!b) throw new HttpError(404, 'राइड बुकिंग नहीं मिली।', 'booking_not_found');
      if (b.driver_id !== user.id) {
        throw new HttpError(403, 'केवल ड्राइवर कैश प्राप्ति की पुष्टि कर सकता है।', 'forbidden');
      }
      db.prepare("UPDATE ride_bookings SET payment_status = 'paid', updated_at = ? WHERE id = ?").run(now, bookingId);
    } else {
      const p = db.prepare('SELECT * FROM parcels WHERE id = ?').get(bookingId);
      if (!p) throw new HttpError(404, 'पार्सल नहीं मिला।', 'parcel_not_found');
      if (p.carrier_id !== user.id) {
        throw new HttpError(403, 'केवल कैरियर कैश प्राप्ति की पुष्टि कर सकता है।', 'forbidden');
      }
      db.prepare("UPDATE parcels SET payment_status = 'paid', updated_at = ? WHERE id = ?").run(now, bookingId);
    }

    writeAudit(db, {
      actorId: user.id,
      action: 'payment.cash_confirmed',
      entityType: bookingType,
      entityId: bookingId,
      newValue: { paymentStatus: 'paid', method: 'cash' },
    });

    return {
      status: 200,
      payload: {
        ok: true,
        paymentStatus: 'paid',
        message: 'कैश भुगतान प्राप्त होने की पुष्टि हो गई! ✓',
      },
    };
  }

  // POST /api/ratings
  if (method === 'POST' && pathname === '/api/ratings') {
    const user = requireAuth(db, req);
    const score = Number(body.score);
    if (!Number.isInteger(score) || score < 1 || score > 5) {
      throw new HttpError(400, 'रेटिंग 1 से 5 के बीच होनी चाहिए।', 'invalid_rating');
    }
    const id = crypto.randomUUID();
    const now = new Date().toISOString();
    runTransaction(db, () => {
      db.prepare(`
        INSERT INTO ratings (id, booking_type, booking_id, from_user_id, to_user_id, score, comment, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      `).run(id, body.bookingType || 'ride', body.bookingId, user.id, body.toUserId, score, body.comment || null, now);

      const agg = db.prepare('SELECT AVG(score) AS avg_s, COUNT(*) AS cnt FROM ratings WHERE to_user_id = ?').get(body.toUserId);
      db.prepare('UPDATE users SET rating_avg = ?, rating_count = ?, updated_at = ? WHERE id = ?')
        .run(Math.round(Number(agg.avg_s) * 100) / 100, agg.cnt, now, body.toUserId);
    });
    return { status: 201, payload: { ok: true, id } };
  }

  // POST /api/disputes
  if (method === 'POST' && pathname === '/api/disputes') {
    const user = requireAuth(db, req);
    const id = crypto.randomUUID();
    const now = new Date().toISOString();
    db.prepare(`
      INSERT INTO disputes (id, booking_type, booking_id, raised_by, category, description, status, created_at, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, 'open', ?, ?)
    `).run(id, body.bookingType || 'ride', body.bookingId || 'general', user.id, body.category || 'safety', body.description || '', now, now);
    return { status: 201, payload: { ok: true, id, status: 'open' } };
  }

  // GET /api/service-areas — public list of active pilot routes/corridors
  if (method === 'GET' && pathname === '/api/service-areas') {
    const areas = db.prepare('SELECT * FROM service_areas WHERE is_active = 1').all();
    return { status: 200, payload: { ok: true, areas } };
  }

  // GET /api/admin/overview — Web Admin summary (PDF Section 10)
  if (method === 'GET' && pathname === '/api/admin/overview') {
    const user = requireAuth(db, req);
    if (!user.is_admin) throw new HttpError(403, 'Admin access required', 'forbidden');

    return {
      status: 200,
      payload: {
        ok: true,
        metrics: {
          totalUsers: db.prepare('SELECT COUNT(*) AS c FROM users').get().c,
          activeRides: db.prepare("SELECT COUNT(*) AS c FROM rides WHERE status = 'open'").get().c,
          totalBookings: db.prepare('SELECT COUNT(*) AS c FROM ride_bookings').get().c,
          totalParcels: db.prepare('SELECT COUNT(*) AS c FROM parcels').get().c,
          openDisputes: db.prepare("SELECT COUNT(*) AS c FROM disputes WHERE status = 'open'").get().c,
          totalRevenueGmv: db.prepare("SELECT COALESCE(SUM(amount), 0) AS s FROM payments WHERE status = 'captured'").get().s,
          totalCommission: db.prepare("SELECT COALESCE(SUM(commission_amount), 0) AS s FROM payments WHERE status = 'captured'").get().s,
        },
        recentAudits: db.prepare('SELECT * FROM audit_logs ORDER BY created_at DESC LIMIT 20').all(),
      },
    };
  }

  return null;
}

module.exports = {
  handlePaymentRoutes,
  settleCompletedBooking,
  refundBookingPayment,
};
