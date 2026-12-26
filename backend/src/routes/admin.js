'use strict';

const crypto = require('node:crypto');
const config = require('../config');
const { runTransaction, writeAudit } = require('../db');
const { HttpError, requireAuth, sha256, verifyPassword } = require('../utils/http');
const { createNotification } = require('./notifications');

function safeEqual(a, b) {
  const ab = Buffer.from(String(a || ''), 'utf8');
  const bb = Buffer.from(String(b || ''), 'utf8');
  if (ab.length !== bb.length) return false;
  return crypto.timingSafeEqual(ab, bb);
}

function requireAdmin(db, req) {
  const user = requireAuth(db, req);
  if (!user.is_admin) {
    throw new HttpError(403, 'केवल Admin के लिए अनुमति है।', 'forbidden');
  }
  return user;
}

function applyStoredFareRules(db) {
  try {
    const rideRule = db.prepare("SELECT * FROM fare_rules WHERE service_type = 'ride' AND is_active = 1 ORDER BY created_at DESC LIMIT 1").get();
    if (rideRule) {
      config.fare.commissionRate = Number(rideRule.commission_rate);
      config.fare.gstRate = Number(rideRule.gst_rate);
      config.fare.gatewayFeeRate = Number(rideRule.gateway_fee_rate);
      const parsed = JSON.parse(rideRule.rules_json);
      if (parsed && typeof parsed === 'object') {
        config.fare.ride = { ...config.fare.ride, ...parsed, perKmByVehicle: { ...config.fare.ride.perKmByVehicle, ...(parsed.perKmByVehicle || {}) } };
      }
    }
    const parcelRule = db.prepare("SELECT * FROM fare_rules WHERE service_type = 'parcel' AND is_active = 1 ORDER BY created_at DESC LIMIT 1").get();
    if (parcelRule) {
      const parsed = JSON.parse(parcelRule.rules_json);
      if (parsed && typeof parsed === 'object') {
        config.fare.parcel = { ...config.fare.parcel, ...parsed, sizeAddon: { ...config.fare.parcel.sizeAddon, ...(parsed.sizeAddon || {}) } };
      }
    }
  } catch (_) {}
}

function ensureRootAdminSession(db, email, deviceInfo = 'admin-web') {
  const now = new Date().toISOString();
  const rootId = 'admin-root';
  let user = db.prepare('SELECT * FROM users WHERE id = ?').get(rootId);
  if (!user) {
    db.prepare(`
      INSERT INTO users (id, phone, name, email, language, role_flags, is_admin, status, auth_provider, terms_accepted_at, privacy_accepted_at, created_at, updated_at)
      VALUES (?, 'admin:root', 'ChaloGo Admin', ?, 'hi', 'admin', 1, 'active', 'admin_env', ?, ?, ?, ?)
    `).run(rootId, email, now, now, now, now);
    user = db.prepare('SELECT * FROM users WHERE id = ?').get(rootId);
  } else {
    db.prepare('UPDATE users SET is_admin = 1, email = ?, status = ?, updated_at = ? WHERE id = ?')
      .run(email, 'active', now, rootId);
    user = db.prepare('SELECT * FROM users WHERE id = ?').get(rootId);
  }
  const token = crypto.randomBytes(32).toString('base64url');
  const expiresAt = new Date(Date.now() + 7 * 24 * 3600 * 1000).toISOString();
  db.prepare('INSERT INTO sessions (token_hash, user_id, device_info, expires_at, created_at) VALUES (?, ?, ?, ?, ?)')
    .run(sha256(token), user.id, deviceInfo, expiresAt, now);
  return { token, user };
}

async function handleAdminRoutes({ db, method, pathname, req, body, url }) {
  // GET /api/fares/config — Public live fare config endpoint synced with Admin Panel settings
  if (method === 'GET' && pathname === '/api/fares/config') {
    return {
      status: 200,
      payload: {
        ok: true,
        fare: {
          version: config.fare.version,
          commissionRate: config.fare.commissionRate,
          gstRate: config.fare.gstRate,
          gatewayFeeRate: config.fare.gatewayFeeRate,
          ride: config.fare.ride,
          parcel: config.fare.parcel,
        },
      },
    };
  }

  // GET /api/home/banners — Public endpoint used by ChaloGo app Home Page
  if (method === 'GET' && pathname === '/api/home/banners') {
    const banners = db.prepare(`
      SELECT id, title, subtitle, image_url AS imageUrl, action_type AS actionType, sort_order AS sortOrder
      FROM home_banners
      WHERE is_active = 1
      ORDER BY sort_order ASC, created_at DESC
      LIMIT 12
    `).all();
    return { status: 200, payload: { ok: true, banners } };
  }

  // POST /api/admin/login — Authenticate via ADMIN_EMAIL + ADMIN_PASSWORD env vars OR is_admin=1 user
  if (method === 'POST' && pathname === '/api/admin/login') {
    const email = String(body.email || '').trim().toLowerCase();
    const password = String(body.password || '');
    if (!email || !password) {
      throw new HttpError(400, 'कृपया Admin ईमेल और पासवर्ड दोनों दर्ज करें।', 'missing_credentials');
    }

    const envEmail = String(config.admin.email || '').trim().toLowerCase();
    const envPass = String(config.admin.password || '');

    // 1. Check secure Render environment credentials
    if (envEmail && envPass && safeEqual(email, envEmail) && safeEqual(password, envPass)) {
      const { token, user } = ensureRootAdminSession(db, envEmail, req.headers['user-agent'] || 'admin-web');
      writeAudit(db, { actorId: user.id, action: 'admin.login', entityType: 'admin', entityId: user.id });
      return {
        status: 200,
        payload: {
          ok: true,
          token,
          admin: { id: user.id, name: user.name, email: user.email, role: 'super_admin' },
        },
      };
    }

    // 2. Fallback: existing DB user with is_admin=1 and password_hash
    const dbAdmin = db.prepare('SELECT * FROM users WHERE LOWER(email) = ? AND is_admin = 1').get(email);
    if (dbAdmin && dbAdmin.password_hash && verifyPassword(password, dbAdmin.password_hash)) {
      const now = new Date().toISOString();
      const token = crypto.randomBytes(32).toString('base64url');
      const expiresAt = new Date(Date.now() + 7 * 24 * 3600 * 1000).toISOString();
      db.prepare('INSERT INTO sessions (token_hash, user_id, device_info, expires_at, created_at) VALUES (?, ?, ?, ?, ?)')
        .run(sha256(token), dbAdmin.id, req.headers['user-agent'] || 'admin-web', expiresAt, now);
      writeAudit(db, { actorId: dbAdmin.id, action: 'admin.login', entityType: 'admin', entityId: dbAdmin.id });
      return {
        status: 200,
        payload: {
          ok: true,
          token,
          admin: { id: dbAdmin.id, name: dbAdmin.name || 'Admin', email: dbAdmin.email, role: 'admin' },
        },
      };
    }

    if (!envEmail || !envPass) {
      throw new HttpError(
        503,
        'Admin login सेट नहीं है। Render Environment में ADMIN_EMAIL और ADMIN_PASSWORD जोड़ें।',
        'admin_not_configured'
      );
    }

    throw new HttpError(401, 'गलत Admin ईमेल या पासवर्ड।', 'invalid_credentials');
  }

  // Only handle /api/admin/* below
  if (!pathname.startsWith('/api/admin/')) return null;

  // GET /api/admin/overview — Live KPIs, Charts & Recent Activity
  if (method === 'GET' && pathname === '/api/admin/overview') {
    const admin = requireAdmin(db, req);
    const totalUsers = db.prepare("SELECT COUNT(*) AS c FROM users WHERE id != 'admin-root'").get().c;
    const blockedUsers = db.prepare("SELECT COUNT(*) AS c FROM users WHERE status = 'blocked'").get().c;
    const activeRides = db.prepare("SELECT COUNT(*) AS c FROM rides WHERE status IN ('open', 'in_progress')").get().c;
    const totalRides = db.prepare('SELECT COUNT(*) AS c FROM rides').get().c;
    const totalBookings = db.prepare('SELECT COUNT(*) AS c FROM ride_bookings').get().c;
    const completedBookings = db.prepare("SELECT COUNT(*) AS c FROM ride_bookings WHERE status = 'completed'").get().c;
    const totalParcels = db.prepare('SELECT COUNT(*) AS c FROM parcels').get().c;
    const pendingKyc = db.prepare("SELECT COUNT(*) AS c FROM documents WHERE status = 'pending'").get().c;
    const verifiedDrivers = db.prepare("SELECT COUNT(DISTINCT user_id) AS c FROM documents WHERE doc_type = 'driving_license' AND status = 'verified'").get().c;
    const openDisputes = db.prepare("SELECT COUNT(*) AS c FROM disputes WHERE status = 'open'").get().c;
    const onlineGmv = db.prepare("SELECT COALESCE(SUM(amount), 0) AS s FROM payments WHERE status = 'captured'").get().s;
    const totalCommission = db.prepare("SELECT COALESCE(SUM(commission_amount), 0) AS s FROM payments WHERE status = 'captured'").get().s;
    const bookingGmv = db.prepare("SELECT COALESCE(SUM(total_amount), 0) AS s FROM ride_bookings WHERE status != 'cancelled'").get().s;
    const parcelGmv = db.prepare("SELECT COALESCE(SUM(total_amount), 0) AS s FROM parcels WHERE status != 'cancelled'").get().s;

    const recentBookings = db.prepare(`
      SELECT rb.id, rb.pickup_name, rb.drop_name, rb.total_amount, rb.status, rb.payment_status, rb.created_at,
             r.name AS rider_name, d.name AS driver_name
      FROM ride_bookings rb
      LEFT JOIN users r ON r.id = rb.rider_id
      LEFT JOIN users d ON d.id = rb.driver_id
      ORDER BY rb.created_at DESC LIMIT 8
    `).all();

    const recentAudits = db.prepare('SELECT * FROM audit_logs ORDER BY created_at DESC LIMIT 15').all();

    return {
      status: 200,
      payload: {
        ok: true,
        admin: { id: admin.id, name: admin.name, email: admin.email },
        metrics: {
          totalUsers,
          blockedUsers,
          verifiedDrivers,
          activeRides,
          totalRides,
          totalBookings,
          completedBookings,
          totalParcels,
          pendingKyc,
          openDisputes,
          onlineGmv: Number(onlineGmv || 0),
          totalGmv: Number(bookingGmv || 0) + Number(parcelGmv || 0),
          totalCommission: Number(totalCommission || 0),
        },
        recentBookings,
        recentAudits,
      },
    };
  }

  // GET /api/admin/users?q=
  if (method === 'GET' && pathname === '/api/admin/users') {
    requireAdmin(db, req);
    const q = String(url.searchParams.get('q') || '').trim().toLowerCase();
    const rows = q
      ? db.prepare(`
          SELECT id, name, phone, email, gender, auth_provider, role_flags, is_admin, status, rating_avg, wallet_balance, created_at
          FROM users
          WHERE id != 'admin-root' AND (LOWER(COALESCE(name,'')) LIKE ? OR LOWER(COALESCE(phone,'')) LIKE ? OR LOWER(COALESCE(email,'')) LIKE ?)
          ORDER BY created_at DESC LIMIT 200
        `).all(`%${q}%`, `%${q}%`, `%${q}%`)
      : db.prepare(`
          SELECT id, name, phone, email, gender, auth_provider, role_flags, is_admin, status, rating_avg, wallet_balance, created_at
          FROM users WHERE id != 'admin-root' ORDER BY created_at DESC LIMIT 200
        `).all();

    const docCountStmt = db.prepare('SELECT COUNT(*) AS total, SUM(CASE WHEN status = \'verified\' THEN 1 ELSE 0 END) AS verified FROM documents WHERE user_id = ?');
    const vehCountStmt = db.prepare('SELECT COUNT(*) AS c FROM vehicles WHERE owner_id = ?');
    const bankStmt = db.prepare('SELECT bank_name, upi_id FROM bank_accounts WHERE user_id = ?');

    const users = rows.map((u) => {
      const dc = docCountStmt.get(u.id);
      const vc = vehCountStmt.get(u.id);
      const bk = bankStmt.get(u.id);
      return {
        ...u,
        phone: String(u.phone || '').startsWith('pending:') ? '—' : u.phone,
        docsTotal: dc?.total || 0,
        docsVerified: dc?.verified || 0,
        vehiclesCount: vc?.c || 0,
        bankName: bk?.bank_name || null,
        upiId: bk?.upi_id || null,
      };
    });
    return { status: 200, payload: { ok: true, users } };
  }

  // POST /api/admin/users/:id/status — Block / Unblock user
  const userStatusMatch = pathname.match(/^\/api\/admin\/users\/([^/]+)\/status$/);
  if (method === 'POST' && userStatusMatch) {
    const admin = requireAdmin(db, req);
    const targetId = userStatusMatch[1];
    const nextStatus = body.status === 'blocked' ? 'blocked' : 'active';
    const target = db.prepare('SELECT * FROM users WHERE id = ?').get(targetId);
    if (!target) throw new HttpError(404, 'यूज़र नहीं मिला।', 'user_not_found');

    const now = new Date().toISOString();
    db.prepare('UPDATE users SET status = ?, updated_at = ? WHERE id = ?').run(nextStatus, now, targetId);
    if (nextStatus === 'blocked') {
      db.prepare('DELETE FROM sessions WHERE user_id = ?').run(targetId);
    }
    writeAudit(db, {
      actorId: admin.id,
      action: `user.${nextStatus}`,
      entityType: 'user',
      entityId: targetId,
      oldValue: { status: target.status },
      newValue: { status: nextStatus },
    });
    return { status: 200, payload: { ok: true, id: targetId, status: nextStatus } };
  }

  // GET /api/admin/kyc?status=
  if (method === 'GET' && pathname === '/api/admin/kyc') {
    requireAdmin(db, req);
    const statusFilter = String(url.searchParams.get('status') || '').trim();
    const rows = statusFilter && ['pending', 'verified', 'rejected'].includes(statusFilter)
      ? db.prepare(`
          SELECT d.*, u.name AS user_name, u.phone AS user_phone, u.email AS user_email
          FROM documents d
          LEFT JOIN users u ON u.id = d.user_id
          WHERE d.status = ?
          ORDER BY d.created_at DESC LIMIT 200
        `).all(statusFilter)
      : db.prepare(`
          SELECT d.*, u.name AS user_name, u.phone AS user_phone, u.email AS user_email
          FROM documents d
          LEFT JOIN users u ON u.id = d.user_id
          ORDER BY CASE d.status WHEN 'pending' THEN 0 WHEN 'rejected' THEN 1 ELSE 2 END, d.created_at DESC LIMIT 200
        `).all();
    return { status: 200, payload: { ok: true, documents: rows } };
  }

  // POST /api/admin/kyc/:docId/review — Verify or Reject uploaded KYC document
  const kycReviewMatch = pathname.match(/^\/api\/admin\/kyc\/([^/]+)\/review$/);
  if (method === 'POST' && kycReviewMatch) {
    const admin = requireAdmin(db, req);
    const docId = kycReviewMatch[1];
    const nextStatus = body.status === 'verified' ? 'verified' : body.status === 'rejected' ? 'rejected' : null;
    if (!nextStatus) throw new HttpError(400, 'status "verified" या "rejected" होना चाहिए।', 'invalid_status');
    const note = String(body.note || '').trim().slice(0, 300);

    const doc = db.prepare('SELECT * FROM documents WHERE id = ?').get(docId);
    if (!doc) throw new HttpError(404, 'दस्तावेज़ नहीं मिला।', 'document_not_found');

    const now = new Date().toISOString();
    runTransaction(db, () => {
      db.prepare('UPDATE documents SET status = ?, reviewer_note = ?, reviewed_by = ?, reviewed_at = ? WHERE id = ?')
        .run(nextStatus, note || null, admin.id, now, docId);
      createNotification(db, {
        userId: doc.user_id,
        type: 'kyc_update',
        title: nextStatus === 'verified' ? 'KYC दस्तावेज़ सत्यापित! ✅' : 'KYC दस्तावेज़ अस्वीकृत ❌',
        body: nextStatus === 'verified'
          ? `आपका ${doc.doc_type} सफलतापूर्वक सत्यापित हो गया है।`
          : `आपका ${doc.doc_type} अस्वीकृत हुआ। कारण: ${note || 'कृपया साफ़ फ़ोटो दोबारा अपलोड करें।'}`,
        data: { docId, docType: doc.doc_type, status: nextStatus },
      });
      writeAudit(db, {
        actorId: admin.id,
        action: `kyc.${nextStatus}`,
        entityType: 'document',
        entityId: docId,
        newValue: { status: nextStatus, note },
      });
    });

    return { status: 200, payload: { ok: true, id: docId, status: nextStatus } };
  }

  // GET /api/admin/rides
  if (method === 'GET' && pathname === '/api/admin/rides') {
    requireAdmin(db, req);
    const rides = db.prepare(`
      SELECT r.*, u.name AS driver_name, u.phone AS driver_phone
      FROM rides r
      LEFT JOIN users u ON u.id = r.driver_id
      ORDER BY r.created_at DESC LIMIT 200
    `).all();
    return { status: 200, payload: { ok: true, rides } };
  }

  // POST /api/admin/rides/:id/status
  const rideStatusMatch = pathname.match(/^\/api\/admin\/rides\/([^/]+)\/status$/);
  if (method === 'POST' && rideStatusMatch) {
    const admin = requireAdmin(db, req);
    const rideId = rideStatusMatch[1];
    const nextStatus = ['open', 'cancelled', 'completed'].includes(body.status) ? body.status : null;
    if (!nextStatus) throw new HttpError(400, 'अमान्य स्थिति।', 'invalid_status');
    db.prepare('UPDATE rides SET status = ?, updated_at = ? WHERE id = ?').run(nextStatus, new Date().toISOString(), rideId);
    writeAudit(db, { actorId: admin.id, action: `ride.${nextStatus}`, entityType: 'ride', entityId: rideId });
    return { status: 200, payload: { ok: true, id: rideId, status: nextStatus } };
  }

  // GET /api/admin/bookings
  if (method === 'GET' && pathname === '/api/admin/bookings') {
    requireAdmin(db, req);
    const bookings = db.prepare(`
      SELECT rb.id, rb.ride_id, rb.pickup_name, rb.drop_name, rb.seats_requested,
             rb.total_amount, rb.commission_amount, rb.provider_earning,
             rb.status, rb.payment_status, rb.created_at,
             r.name AS rider_name, r.phone AS rider_phone,
             d.name AS driver_name, d.phone AS driver_phone
      FROM ride_bookings rb
      LEFT JOIN users r ON r.id = rb.rider_id
      LEFT JOIN users d ON d.id = rb.driver_id
      ORDER BY rb.created_at DESC LIMIT 200
    `).all();
    return { status: 200, payload: { ok: true, bookings } };
  }

  // GET /api/admin/parcels
  if (method === 'GET' && pathname === '/api/admin/parcels') {
    requireAdmin(db, req);
    const parcels = db.prepare(`
      SELECT p.id, p.pickup_name, p.drop_name, p.parcel_type, p.size, p.weight_kg,
             p.is_fragile, p.total_amount, p.commission_amount, p.provider_earning,
             p.status, p.payment_status, p.receiver_name, p.receiver_phone, p.created_at,
             s.name AS sender_name, c.name AS carrier_name
      FROM parcels p
      LEFT JOIN users s ON s.id = p.sender_id
      LEFT JOIN users c ON c.id = p.carrier_id
      ORDER BY p.created_at DESC LIMIT 200
    `).all();
    return { status: 200, payload: { ok: true, parcels } };
  }

  // GET /api/admin/payments
  if (method === 'GET' && pathname === '/api/admin/payments') {
    requireAdmin(db, req);
    const payments = db.prepare(`
      SELECT p.*, u1.name AS payer_name, u2.name AS payee_name
      FROM payments p
      LEFT JOIN users u1 ON u1.id = p.payer_id
      LEFT JOIN users u2 ON u2.id = p.payee_id
      ORDER BY p.created_at DESC LIMIT 200
    `).all();
    const payouts = db.prepare(`
      SELECT wl.*, u.name AS user_name, u.phone AS user_phone
      FROM wallet_ledger wl
      LEFT JOIN users u ON u.id = wl.user_id
      WHERE wl.category = 'payout'
      ORDER BY wl.created_at DESC LIMIT 100
    `).all();
    return { status: 200, payload: { ok: true, payments, payouts } };
  }

  // GET /api/admin/disputes
  if (method === 'GET' && pathname === '/api/admin/disputes') {
    requireAdmin(db, req);
    const disputes = db.prepare(`
      SELECT d.*, u.name AS user_name, u.phone AS user_phone
      FROM disputes d
      LEFT JOIN users u ON u.id = d.raised_by
      ORDER BY CASE d.status WHEN 'open' THEN 0 WHEN 'in_review' THEN 1 ELSE 2 END, d.created_at DESC LIMIT 200
    `).all();
    return { status: 200, payload: { ok: true, disputes } };
  }

  // POST /api/admin/disputes/:id/resolve
  const disputeMatch = pathname.match(/^\/api\/admin\/disputes\/([^/]+)\/resolve$/);
  if (method === 'POST' && disputeMatch) {
    const admin = requireAdmin(db, req);
    const id = disputeMatch[1];
    const nextStatus = ['in_review', 'resolved', 'closed'].includes(body.status) ? body.status : 'resolved';
    const note = String(body.resolutionNote || '').trim().slice(0, 500);
    const d = db.prepare('SELECT * FROM disputes WHERE id = ?').get(id);
    if (!d) throw new HttpError(404, 'शिकायत नहीं मिली।', 'dispute_not_found');

    const now = new Date().toISOString();
    db.prepare('UPDATE disputes SET status = ?, resolution_note = ?, resolved_by = ?, updated_at = ? WHERE id = ?')
      .run(nextStatus, note || null, admin.id, now, id);
    createNotification(db, {
      userId: d.raised_by,
      type: 'dispute_update',
      title: `शिकायत अपडेट (${nextStatus === 'resolved' ? 'हल हुई ✅' : 'समीक्षा में'})`,
      body: note || 'हमारी टीम ने आपकी शिकायत पर कार्रवाई की है।',
      data: { disputeId: id, status: nextStatus },
    });
    writeAudit(db, { actorId: admin.id, action: `dispute.${nextStatus}`, entityType: 'dispute', entityId: id, newValue: { note } });
    return { status: 200, payload: { ok: true, id, status: nextStatus } };
  }

  // GET /api/admin/broadcasts — Show all sent broadcasts & notifications (with banner imageUrl!)
  if (method === 'GET' && pathname === '/api/admin/broadcasts') {
    requireAdmin(db, req);
    const items = db.prepare(`
      SELECT id, type, title, body, data_json, created_at
      FROM notifications
      WHERE user_id = '*'
      ORDER BY created_at DESC LIMIT 50
    `).all().map((r) => {
      let data = null;
      try { data = r.data_json ? JSON.parse(r.data_json) : null; } catch (_) {}
      return { id: r.id, type: r.type, title: r.title, body: r.body, imageUrl: data?.imageUrl || null, created_at: r.created_at };
    });
    return { status: 200, payload: { ok: true, broadcasts: items } };
  }

  // POST /api/admin/broadcast — Send instant notification (+ optional banner image!) to ALL ChaloGo users
  if (method === 'POST' && pathname === '/api/admin/broadcast') {
    const admin = requireAdmin(db, req);
    const title = String(body.title || '').trim().slice(0, 120);
    const message = String(body.body || '').trim().slice(0, 400);
    const imageUrl = body.imageUrl ? String(body.imageUrl).trim() : null;
    if (!title || !message) {
      throw new HttpError(400, 'कृपया सूचना का शीर्षक और संदेश दोनों लिखें।', 'missing_fields');
    }
    const notif = createNotification(db, {
      userId: '*',
      type: 'announcement',
      title,
      body: message,
      data: { fromAdmin: true, ...(imageUrl ? { imageUrl } : {}) },
    });
    writeAudit(db, { actorId: admin.id, action: 'admin.broadcast', entityType: 'notification', entityId: notif.id, newValue: { title, body: message, hasImage: Boolean(imageUrl) } });
    return { status: 201, payload: { ok: true, notification: notif } };
  }

  // DELETE /api/admin/broadcasts/:id — Permanently delete a broadcast notification from Admin & all users
  const bcDeleteMatch = pathname.match(/^\/api\/admin\/broadcasts\/([^/]+)$/);
  if (method === 'DELETE' && bcDeleteMatch) {
    const admin = requireAdmin(db, req);
    const id = bcDeleteMatch[1];
    db.prepare('DELETE FROM notifications WHERE id = ? AND user_id = ?').run(id, '*');
    writeAudit(db, { actorId: admin.id, action: 'admin.broadcast_deleted', entityType: 'notification', entityId: id });
    return { status: 200, payload: { ok: true, deleted: id } };
  }

  // GET /api/admin/banners — List all Home Page banners
  if (method === 'GET' && pathname === '/api/admin/banners') {
    requireAdmin(db, req);
    const banners = db.prepare('SELECT * FROM home_banners ORDER BY sort_order ASC, created_at DESC').all();
    return { status: 200, payload: { ok: true, banners } };
  }

  // POST /api/admin/banners — Create a new Admin-managed Home Page banner
  if (method === 'POST' && pathname === '/api/admin/banners') {
    const admin = requireAdmin(db, req);
    const imageUrl = String(body.imageUrl || '').trim();
    const title = String(body.title || '').trim().slice(0, 120);
    const subtitle = String(body.subtitle || '').trim().slice(0, 200);
    const actionType = ['book_ride', 'bike_ride', 'parcel', 'offer_ride', 'bookings', 'payments', 'none'].includes(body.actionType)
      ? body.actionType
      : 'book_ride';
    const sortOrder = Number.isFinite(Number(body.sortOrder)) ? Number(body.sortOrder) : 0;

    if (!imageUrl) {
      throw new HttpError(400, 'कृपया बैनर फ़ोटो अपलोड करें या Image URL डालें।', 'missing_image');
    }
    const id = crypto.randomUUID();
    const now = new Date().toISOString();
    db.prepare(`
      INSERT INTO home_banners (id, title, subtitle, image_url, action_type, sort_order, is_active, created_at)
      VALUES (?, ?, ?, ?, ?, ?, 1, ?)
    `).run(id, title || null, subtitle || null, imageUrl, actionType, sortOrder, now);
    writeAudit(db, { actorId: admin.id, action: 'banner.created', entityType: 'home_banner', entityId: id, newValue: { title, actionType } });
    return { status: 201, payload: { ok: true, banner: { id, title, subtitle, imageUrl, actionType, sortOrder, isActive: true, createdAt: now } } };
  }

  // POST /api/admin/banners/:id/toggle — Enable/disable a banner
  const bannerToggleMatch = pathname.match(/^\/api\/admin\/banners\/([^/]+)\/toggle$/);
  if (method === 'POST' && bannerToggleMatch) {
    requireAdmin(db, req);
    const id = bannerToggleMatch[1];
    const row = db.prepare('SELECT is_active FROM home_banners WHERE id = ?').get(id);
    if (!row) throw new HttpError(404, 'बैनर नहीं मिला।', 'banner_not_found');
    const next = row.is_active ? 0 : 1;
    db.prepare('UPDATE home_banners SET is_active = ? WHERE id = ?').run(next, id);
    return { status: 200, payload: { ok: true, id, isActive: Boolean(next) } };
  }

  // DELETE /api/admin/banners/:id — Delete a Home Page banner
  const bannerDeleteMatch = pathname.match(/^\/api\/admin\/banners\/([^/]+)$/);
  if (method === 'DELETE' && bannerDeleteMatch) {
    const admin = requireAdmin(db, req);
    const id = bannerDeleteMatch[1];
    db.prepare('DELETE FROM home_banners WHERE id = ?').run(id);
    writeAudit(db, { actorId: admin.id, action: 'banner.deleted', entityType: 'home_banner', entityId: id });
    return { status: 200, payload: { ok: true, deleted: id } };
  }

  // GET /api/admin/settings — Live Fare Rules & Service Status
  if (method === 'GET' && pathname === '/api/admin/settings') {
    requireAdmin(db, req);
    return {
      status: 200,
      payload: {
        ok: true,
        fare: {
          version: config.fare.version,
          commissionRate: config.fare.commissionRate,
          gstRate: config.fare.gstRate,
          gatewayFeeRate: config.fare.gatewayFeeRate,
          ride: config.fare.ride,
          parcel: config.fare.parcel,
        },
        service: {
          authMode: config.authMode,
          paymentMode: config.paymentMode,
          broadcastNewRides: config.broadcastNewRides,
          googleMapsConfigured: Boolean(config.googleMapsApiKey),
          razorpayConfigured: Boolean(config.razorpay.keyId && config.razorpay.keySecret),
        },
      },
    };
  }

  // ---------- ADMIN: DRIVERS MANAGEMENT ----------
  // GET /api/admin/drivers
  if (method === 'GET' && pathname === '/api/admin/drivers') {
    requireAdmin(db, req);
    const rows = db.prepare(`
      SELECT dp.*, u.name, u.phone, u.photo_url, u.rating_avg, u.rating_count,
             (SELECT COUNT(*) FROM documents d WHERE d.user_id = dp.user_id) AS docs_count,
             (SELECT COUNT(*) FROM documents d WHERE d.user_id = dp.user_id AND d.status = 'pending') AS pending_docs_count
      FROM driver_profiles dp
      JOIN users u ON u.id = dp.user_id
      ORDER BY dp.updated_at DESC
    `).all();
    const totalDrivers = rows.length;
    const verifiedDrivers = rows.filter((r) => r.verification_status === 'approved').length;
    const pendingDrivers = rows.filter((r) => r.verification_status === 'under_review' || r.verification_status === 'pending').length;
    const pendingDocs = db.prepare("SELECT COUNT(*) AS c FROM documents WHERE status = 'pending'").get().c;
    const pendingWithdrawals = db.prepare("SELECT COUNT(*) AS c FROM withdrawal_requests WHERE status = 'pending'").get().c;
    const totalCommission = db.prepare("SELECT COALESCE(SUM(commission_amount), 0) AS s FROM ride_bookings WHERE status = 'completed'").get().s;

    return {
      status: 200,
      payload: {
        ok: true,
        metrics: {
          totalDrivers,
          verifiedDrivers,
          pendingDrivers,
          pendingDocs: Number(pendingDocs || 0),
          pendingWithdrawals: Number(pendingWithdrawals || 0),
          totalCommission: Number(totalCommission || 0),
        },
        drivers: rows,
      },
    };
  }

  // POST /api/admin/drivers/:userId/status — Approve / Pending / Reject driver
  const drvStatusMatch = pathname.match(/^\/api\/admin\/drivers\/([^/]+)\/status$/);
  if (method === 'POST' && drvStatusMatch) {
    const admin = requireAdmin(db, req);
    const userId = drvStatusMatch[1];
    const status = ['pending', 'under_review', 'approved', 'rejected'].includes(body.status) ? body.status : null;
    if (!status) throw new HttpError(400, 'अमान्य स्टेटस।', 'invalid_status');
    const note = String(body.reviewerNote || '').trim() || null;
    db.prepare('UPDATE driver_profiles SET verification_status = ?, reviewer_note = ?, updated_at = ? WHERE user_id = ?')
      .run(status, note, new Date().toISOString(), userId);

    const statusLabel = status === 'approved' ? 'स्वीकार (Approved) 🎉' : status === 'rejected' ? 'अस्वीकार (Rejected)' : 'समीक्षाधीन (Under Review)';
    createNotification(db, {
      userId,
      type: 'kyc_update',
      title: `ड्राइवर खाता ${statusLabel}`,
      body: note || (status === 'approved' ? 'बधाई हो! अब आप Online जाकर राइड ले सकते हैं।' : 'कृपया अपने दस्तावेज़ और वाहन जानकारी देखें।'),
    });
    writeAudit(db, { actorId: admin.id, action: `driver.${status}`, entityType: 'driver_profile', entityId: userId, newValue: { status, note } });
    return { status: 200, payload: { ok: true, userId, status } };
  }

  // ---------- ADMIN: SERVICES MANAGEMENT (Add/Edit/Toggle Bike, Car, Auto, E-Rickshaw, etc.) ----------
  if (method === 'GET' && pathname === '/api/admin/services') {
    requireAdmin(db, req);
    const rows = db.prepare('SELECT * FROM services ORDER BY sort_order ASC, name ASC').all();
    return {
      status: 200,
      payload: {
        ok: true,
        services: rows.map((s) => {
          let tiers = [];
          try { tiers = JSON.parse(s.tier_options_json || '[]'); } catch (_) {}
          return { id: s.id, name: s.name, subtitle: s.subtitle || '', icon: s.icon, tiers, isActive: Boolean(s.is_active), sortOrder: s.sort_order };
        }),
      },
    };
  }

  if (method === 'POST' && pathname === '/api/admin/services') {
    const admin = requireAdmin(db, req);
    const name = String(body.name || '').trim();
    if (!name) throw new HttpError(400, 'सर्विस का नाम आवश्यक है।', 'missing_name');
    const id = String(body.id || name.toLowerCase().replace(/[^a-z0-9]+/g, '_')).replace(/^_+|_+$/g, '') || crypto.randomUUID().slice(0, 8);
    const subtitle = String(body.subtitle || '').trim();
    const icon = ['bike', 'car', 'auto', 'e_rickshaw', 'women_bike', 'parcel'].includes(body.icon) ? body.icon : 'car';
    const tiers = Array.isArray(body.tiers)
      ? body.tiers.map((t) => String(t).trim()).filter(Boolean)
      : String(body.tiers || '').split(',').map((t) => t.trim()).filter(Boolean);
    const sortOrder = Number.isFinite(Number(body.sortOrder)) ? Number(body.sortOrder) : 10;
    const now = new Date().toISOString();

    db.prepare(`
      INSERT INTO services (id, name, subtitle, icon, tier_options_json, is_active, sort_order, created_at)
      VALUES (?, ?, ?, ?, ?, 1, ?, ?)
      ON CONFLICT(id) DO UPDATE SET name = excluded.name, subtitle = excluded.subtitle,
        icon = excluded.icon, tier_options_json = excluded.tier_options_json, sort_order = excluded.sort_order
    `).run(id, name, subtitle, icon, JSON.stringify(tiers), sortOrder, now);
    writeAudit(db, { actorId: admin.id, action: 'service.upsert', entityType: 'service', entityId: id, newValue: { name, tiers } });
    return { status: 201, payload: { ok: true, id, name, subtitle, icon, tiers } };
  }

  const svcToggleMatch = pathname.match(/^\/api\/admin\/services\/([^/]+)\/toggle$/);
  if (method === 'POST' && svcToggleMatch) {
    requireAdmin(db, req);
    const row = db.prepare('SELECT is_active FROM services WHERE id = ?').get(svcToggleMatch[1]);
    if (!row) throw new HttpError(404, 'सर्विस नहीं मिली।', 'service_not_found');
    const next = row.is_active ? 0 : 1;
    db.prepare('UPDATE services SET is_active = ? WHERE id = ?').run(next, svcToggleMatch[1]);
    return { status: 200, payload: { ok: true, id: svcToggleMatch[1], isActive: Boolean(next) } };
  }

  const svcDelMatch = pathname.match(/^\/api\/admin\/services\/([^/]+)$/);
  if (method === 'DELETE' && svcDelMatch) {
    requireAdmin(db, req);
    db.prepare('DELETE FROM services WHERE id = ?').run(svcDelMatch[1]);
    return { status: 200, payload: { ok: true, deleted: svcDelMatch[1] } };
  }

  // ---------- ADMIN: WITHDRAWALS & COMMISSION HISTORY ----------
  if (method === 'GET' && pathname === '/api/admin/withdrawals') {
    requireAdmin(db, req);
    const items = db.prepare(`
      SELECT w.*, u.name AS driver_name, u.phone AS driver_phone
      FROM withdrawal_requests w
      JOIN users u ON u.id = w.driver_id
      ORDER BY w.created_at DESC LIMIT 60
    `).all();
    const commissions = db.prepare(`
      SELECT rb.id, rb.pickup_name, rb.drop_name, rb.total_amount, rb.commission_amount, rb.provider_earning, rb.created_at,
             u.name AS driver_name
      FROM ride_bookings rb
      JOIN users u ON u.id = rb.driver_id
      WHERE rb.status = 'completed'
      ORDER BY rb.created_at DESC LIMIT 50
    `).all();
    return { status: 200, payload: { ok: true, withdrawals: items, commissions } };
  }

  const wdMatch = pathname.match(/^\/api\/admin\/withdrawals\/([^/]+)\/status$/);
  if (method === 'POST' && wdMatch) {
    requireAdmin(db, req);
    const status = ['pending', 'approved', 'paid', 'rejected'].includes(body.status) ? body.status : null;
    if (!status) throw new HttpError(400, 'अमान्य स्टेटस।', 'invalid_status');
    db.prepare('UPDATE withdrawal_requests SET status = ?, updated_at = ? WHERE id = ?')
      .run(status, new Date().toISOString(), wdMatch[1]);
    return { status: 200, payload: { ok: true, id: wdMatch[1], status } };
  }

  // ---------- ADMIN: ZONES / SERVICE AREAS ----------
  if (method === 'GET' && pathname === '/api/admin/zones') {
    requireAdmin(db, req);
    const zones = db.prepare('SELECT * FROM service_areas ORDER BY name ASC').all();
    return { status: 200, payload: { ok: true, zones } };
  }

  if (method === 'POST' && pathname === '/api/admin/zones') {
    const admin = requireAdmin(db, req);
    const name = String(body.name || '').trim();
    const district = String(body.district || '').trim();
    const state = String(body.state || 'Uttar Pradesh').trim();
    const centerLat = Number(body.centerLat ?? 26.8467);
    const centerLng = Number(body.centerLng ?? 80.9462);
    const radiusKm = Math.max(5, Math.min(300, Number(body.radiusKm ?? 40)));
    if (!name) throw new HttpError(400, 'ज़ोन का नाम आवश्यक है।', 'missing_name');
    const id = `area-${crypto.randomUUID().slice(0, 8)}`;
    db.prepare(`
      INSERT INTO service_areas (id, name, district, state, center_lat, center_lng, radius_km, is_active, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, 1, ?)
    `).run(id, name, district || name, state, centerLat, centerLng, radiusKm, new Date().toISOString());
    writeAudit(db, { actorId: admin.id, action: 'zone.created', entityType: 'service_area', entityId: id, newValue: { name, radiusKm } });
    return { status: 201, payload: { ok: true, id, name, radiusKm } };
  }

  const zoneToggleMatch = pathname.match(/^\/api\/admin\/zones\/([^/]+)\/toggle$/);
  if (method === 'POST' && zoneToggleMatch) {
    requireAdmin(db, req);
    const row = db.prepare('SELECT is_active FROM service_areas WHERE id = ?').get(zoneToggleMatch[1]);
    if (!row) throw new HttpError(404, 'ज़ोन नहीं मिला।', 'zone_not_found');
    const next = row.is_active ? 0 : 1;
    db.prepare('UPDATE service_areas SET is_active = ? WHERE id = ?').run(next, zoneToggleMatch[1]);
    return { status: 200, payload: { ok: true, id: zoneToggleMatch[1], isActive: Boolean(next) } };
  }

  // ---------- ADMIN: PROMO COUPONS ----------
  if (method === 'GET' && pathname === '/api/admin/coupons') {
    requireAdmin(db, req);
    const coupons = db.prepare('SELECT * FROM coupons ORDER BY created_at DESC').all();
    return { status: 200, payload: { ok: true, coupons } };
  }

  if (method === 'POST' && pathname === '/api/admin/coupons') {
    const admin = requireAdmin(db, req);
    const code = String(body.code || '').trim().toUpperCase();
    const title = String(body.title || '').trim();
    const discountType = body.discountType === 'flat' ? 'flat' : 'percent';
    const discountValue = Number(body.discountValue || 0);
    const maxDiscount = Number(body.maxDiscount || 100);
    const minFare = Number(body.minFare || 0);
    if (!code || discountValue <= 0) {
      throw new HttpError(400, 'सही कूपन कोड और छूट मान आवश्यक है।', 'invalid_coupon');
    }
    const id = `cpn-${crypto.randomUUID().slice(0, 8)}`;
    db.prepare(`
      INSERT INTO coupons (id, code, title, discount_type, discount_value, max_discount, min_fare, is_active, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, 1, ?)
      ON CONFLICT(code) DO UPDATE SET title = excluded.title, discount_type = excluded.discount_type,
        discount_value = excluded.discount_value, max_discount = excluded.max_discount, min_fare = excluded.min_fare, is_active = 1
    `).run(id, code, title || null, discountType, discountValue, maxDiscount, minFare, new Date().toISOString());
    writeAudit(db, { actorId: admin.id, action: 'coupon.upsert', entityType: 'coupon', entityId: code, newValue: { discountType, discountValue } });
    return { status: 201, payload: { ok: true, code, discountType, discountValue } };
  }

  const cpnDelMatch = pathname.match(/^\/api\/admin\/coupons\/([^/]+)$/);
  if (method === 'DELETE' && cpnDelMatch) {
    requireAdmin(db, req);
    db.prepare('DELETE FROM coupons WHERE id = ?').run(cpnDelMatch[1]);
    return { status: 200, payload: { ok: true, deleted: cpnDelMatch[1] } };
  }

  // ---------- ADMIN: PROFILE CHANGE APPROVALS ----------
  if (method === 'GET' && pathname === '/api/admin/profile-changes') {
    requireAdmin(db, req);
    const items = db.prepare(`
      SELECT pcr.*, u.name AS current_name, u.phone AS current_phone
      FROM profile_change_requests pcr
      JOIN users u ON u.id = pcr.user_id
      ORDER BY pcr.created_at DESC LIMIT 60
    `).all();
    return { status: 200, payload: { ok: true, requests: items } };
  }

  const pcrMatch = pathname.match(/^\/api\/admin\/profile-changes\/([^/]+)\/review$/);
  if (method === 'POST' && pcrMatch) {
    const admin = requireAdmin(db, req);
    const id = pcrMatch[1];
    const status = body.status === 'approved' ? 'approved' : 'rejected';
    const row = db.prepare('SELECT * FROM profile_change_requests WHERE id = ?').get(id);
    if (!row) throw new HttpError(404, 'अनुरोध नहीं मिला।', 'not_found');
    const now = new Date().toISOString();
    if (status === 'approved') {
      if (row.requested_name) db.prepare('UPDATE users SET name = ?, updated_at = ? WHERE id = ?').run(row.requested_name, now, row.user_id);
      if (row.requested_city) db.prepare('UPDATE users SET city = ?, updated_at = ? WHERE id = ?').run(row.requested_city, now, row.user_id);
      if (row.requested_photo) db.prepare('UPDATE users SET photo_url = ?, updated_at = ? WHERE id = ?').run(row.requested_photo, now, row.user_id);
    }
    db.prepare('UPDATE profile_change_requests SET status = ?, reviewed_at = ? WHERE id = ?').run(status, now, id);
    createNotification(db, {
      userId: row.user_id,
      type: 'kyc_update',
      title: status === 'approved' ? 'प्रोफ़ाइल बदलाव स्वीकार हो गया ✅' : 'प्रोफ़ाइल बदलाव अस्वीकार किया गया ❌',
      body: status === 'approved' ? 'आपकी प्रोफ़ाइल अपडेट कर दी गई है।' : 'कृपया सही जानकारी के साथ दोबारा प्रयास करें।',
    });
    writeAudit(db, { actorId: admin.id, action: `profile_change.${status}`, entityType: 'profile_change', entityId: id });
    return { status: 200, payload: { ok: true, id, status } };
  }

  // ---------- ADMIN: FRESH START RESET (Clears all non-admin test users & rides) ----------
  if (method === 'POST' && pathname === '/api/admin/reset-test-data') {
    const admin = requireAdmin(db, req);
    if (body.confirm !== 'RESET_ALL_USERS') {
      throw new HttpError(400, 'पुष्टि के लिए RESET_ALL_USERS भेजें।', 'confirm_required');
    }
    db.exec('PRAGMA foreign_keys = OFF;');
    try {
      runTransaction(db, () => {
        for (const tbl of [
          'profile_change_requests',
          'withdrawal_requests',
          'driver_profiles',
          'ride_requests',
          'notification_dismissals',
          'notification_reads',
          'notifications',
          'call_signals',
          'call_sessions',
          'chat_messages',
          'live_locations',
          'parcel_proofs',
          'payments',
          'wallet_ledger',
          'ratings',
          'device_tokens',
          'email_otps',
          'otp_codes',
          'ride_bookings',
          'ride_stops',
          'rides',
          'parcels',
          'disputes',
          'documents',
          'vehicles',
          'sessions',
        ]) {
          try {
            db.prepare(`DELETE FROM ${tbl}`).run();
          } catch (_) {}
        }
        db.prepare("DELETE FROM users WHERE id != 'admin-root' AND is_admin = 0").run();
        writeAudit(db, { actorId: admin.id, action: 'admin.reset_test_data', entityType: 'system', entityId: 'all' });
      });
    } finally {
      db.exec('PRAGMA foreign_keys = ON;');
    }
    return { status: 200, payload: { ok: true, message: 'सभी पुराने यूज़र और टेस्ट डेटा साफ़ कर दिए गए! अब नया डेटा शुरू होगा।' } };
  }

  // GET /api/app/popup?role=customer|driver — Public endpoint returning active Admin promo popup
  if (method === 'GET' && pathname === '/api/app/popup') {
    const role = (url.searchParams.get('role') || 'all').toLowerCase();
    const row = db.prepare(`
      SELECT id, title, subtitle, image_url AS imageUrl, target_role AS targetRole, cta_label AS ctaLabel
      FROM app_popups
      WHERE is_active = 1 AND (target_role = 'all' OR target_role = ?)
      ORDER BY created_at DESC LIMIT 1
    `).get(role);
    return { status: 200, payload: { ok: true, popup: row || null } };
  }

  // ---------- ADMIN: PROMO POPUPS ----------
  if (method === 'GET' && pathname === '/api/admin/popups') {
    requireAdmin(db, req);
    const popups = db.prepare('SELECT * FROM app_popups ORDER BY created_at DESC').all();
    return { status: 200, payload: { ok: true, popups } };
  }

  if (method === 'POST' && pathname === '/api/admin/popups') {
    const admin = requireAdmin(db, req);
    const imageUrl = String(body.imageUrl || '').trim();
    if (!imageUrl) throw new HttpError(400, 'पॉपअप फ़ोटो या URL आवश्यक है।', 'missing_image');
    const id = crypto.randomUUID();
    const title = String(body.title || '').trim();
    const subtitle = String(body.subtitle || '').trim();
    const targetRole = ['all', 'customer', 'driver'].includes(body.targetRole) ? body.targetRole : 'all';
    const ctaLabel = String(body.ctaLabel || 'ठीक है').trim();
    db.prepare(`
      INSERT INTO app_popups (id, title, subtitle, image_url, target_role, cta_label, is_active, created_at)
      VALUES (?, ?, ?, ?, ?, ?, 1, ?)
    `).run(id, title || null, subtitle || null, imageUrl, targetRole, ctaLabel, new Date().toISOString());
    writeAudit(db, { actorId: admin.id, action: 'popup.created', entityType: 'app_popup', entityId: id, newValue: { title, targetRole } });
    return { status: 201, payload: { ok: true, id } };
  }

  const popToggle = pathname.match(/^\/api\/admin\/popups\/([^/]+)\/toggle$/);
  if (method === 'POST' && popToggle) {
    requireAdmin(db, req);
    const r = db.prepare('SELECT is_active FROM app_popups WHERE id = ?').get(popToggle[1]);
    if (!r) throw new HttpError(404, 'पॉपअप नहीं मिला।', 'not_found');
    const next = r.is_active ? 0 : 1;
    db.prepare('UPDATE app_popups SET is_active = ? WHERE id = ?').run(next, popToggle[1]);
    return { status: 200, payload: { ok: true, id: popToggle[1], isActive: Boolean(next) } };
  }

  const popDel = pathname.match(/^\/api\/admin\/popups\/([^/]+)$/);
  if (method === 'DELETE' && popDel) {
    requireAdmin(db, req);
    db.prepare('DELETE FROM app_popups WHERE id = ?').run(popDel[1]);
    return { status: 200, payload: { ok: true, deleted: popDel[1] } };
  }

  // GET /api/admin/live-tracking — Live map of all online drivers & active rides (customer + driver GPS)
  if (method === 'GET' && pathname === '/api/admin/live-tracking') {
    requireAdmin(db, req);
    const onlineDrivers = db.prepare(`
      SELECT u.id, u.name, u.phone,
             COALESCE(dp.is_online, 0) AS isOnline,
             dp.service_type AS vehicleType,
             dp.vehicle_name AS vehicleName,
             dp.number_plate AS vehicleNumber,
             COALESCE(
               (SELECT ll.lat FROM live_locations ll WHERE ll.user_id = u.id ORDER BY ll.updated_at DESC LIMIT 1),
               dp.last_lat
             ) AS lat,
             COALESCE(
               (SELECT ll.lng FROM live_locations ll WHERE ll.user_id = u.id ORDER BY ll.updated_at DESC LIMIT 1),
               dp.last_lng
             ) AS lng,
             COALESCE(
               (SELECT ll.updated_at FROM live_locations ll WHERE ll.user_id = u.id ORDER BY ll.updated_at DESC LIMIT 1),
               dp.updated_at
             ) AS updatedAt
      FROM driver_profiles dp
      JOIN users u ON u.id = dp.user_id
      WHERE dp.is_online = 1
        OR dp.last_lat IS NOT NULL
        OR EXISTS (SELECT 1 FROM live_locations ll WHERE ll.user_id = u.id)
      ORDER BY updatedAt DESC
      LIMIT 200
    `).all().filter((d) => d.lat != null && d.lng != null);

    const activeRides = db.prepare(`
      SELECT b.id AS bookingId, b.ride_id AS rideId, b.status, b.total_amount AS totalFare,
             b.rider_id AS customerId, cu.name AS customerName, cu.phone AS customerPhone,
             (SELECT ll.lat FROM live_locations ll WHERE ll.booking_type = 'ride' AND ll.booking_id = b.id AND ll.user_id = b.rider_id ORDER BY ll.updated_at DESC LIMIT 1) AS customerLat,
             (SELECT ll.lng FROM live_locations ll WHERE ll.booking_type = 'ride' AND ll.booking_id = b.id AND ll.user_id = b.rider_id ORDER BY ll.updated_at DESC LIMIT 1) AS customerLng,
             (SELECT ll.updated_at FROM live_locations ll WHERE ll.booking_type = 'ride' AND ll.booking_id = b.id AND ll.user_id = b.rider_id ORDER BY ll.updated_at DESC LIMIT 1) AS customerUpdatedAt,
             b.driver_id AS driverId, du.name AS driverName, du.phone AS driverPhone,
             COALESCE(
               (SELECT ll.lat FROM live_locations ll WHERE ll.booking_type = 'ride' AND ll.booking_id = b.id AND ll.user_id = b.driver_id ORDER BY ll.updated_at DESC LIMIT 1),
               dp.last_lat
             ) AS driverLat,
             COALESCE(
               (SELECT ll.lng FROM live_locations ll WHERE ll.booking_type = 'ride' AND ll.booking_id = b.id AND ll.user_id = b.driver_id ORDER BY ll.updated_at DESC LIMIT 1),
               dp.last_lng
             ) AS driverLng,
             COALESCE(
               (SELECT ll.updated_at FROM live_locations ll WHERE ll.booking_type = 'ride' AND ll.booking_id = b.id AND ll.user_id = b.driver_id ORDER BY ll.updated_at DESC LIMIT 1),
               dp.updated_at
             ) AS driverUpdatedAt,
             b.pickup_name AS fromLocation, b.drop_name AS toLocation,
             b.pickup_lat AS fromLat, b.pickup_lng AS fromLng, b.drop_lat AS toLat, b.drop_lng AS toLng
      FROM ride_bookings b
      LEFT JOIN users cu ON cu.id = b.rider_id
      LEFT JOIN users du ON du.id = b.driver_id
      LEFT JOIN driver_profiles dp ON dp.user_id = b.driver_id
      WHERE b.status IN ('confirmed', 'accepted', 'arrived', 'started', 'in_progress')
      ORDER BY b.created_at DESC
      LIMIT 100
    `).all();

    return {
      status: 200,
      payload: {
        ok: true,
        updatedAt: new Date().toISOString(),
        onlineDrivers,
        activeRides,
      },
    };
  }

  // POST /api/admin/settings — Update Fare Rates & Commission live (persisted in SQLite!)
  if (method === 'POST' && pathname === '/api/admin/settings') {
    const admin = requireAdmin(db, req);
    const now = new Date().toISOString();

    if (body.commissionRate !== undefined) {
      const rate = Number(body.commissionRate);
      if (Number.isFinite(rate) && rate >= 0 && rate <= 0.5) {
        config.fare.commissionRate = rate;
      }
    }
    if (body.ride && typeof body.ride === 'object') {
      if (Number.isFinite(Number(body.ride.baseFare))) config.fare.ride.baseFare = Number(body.ride.baseFare);
      if (body.ride.perKmByVehicle && typeof body.ride.perKmByVehicle === 'object') {
        for (const [k, v] of Object.entries(body.ride.perKmByVehicle)) {
          const n = Number(v);
          if (Number.isFinite(n) && n > 0 && n <= 100) config.fare.ride.perKmByVehicle[k] = n;
        }
      }
    }
    if (body.parcel && typeof body.parcel === 'object') {
      if (Number.isFinite(Number(body.parcel.baseFare))) config.fare.parcel.baseFare = Number(body.parcel.baseFare);
      if (Number.isFinite(Number(body.parcel.perKm))) config.fare.parcel.perKm = Number(body.parcel.perKm);
      if (Number.isFinite(Number(body.parcel.fragileAddon))) config.fare.parcel.fragileAddon = Number(body.parcel.fragileAddon);
    }

    runTransaction(db, () => {
      db.prepare("UPDATE fare_rules SET is_active = 0 WHERE service_type IN ('ride', 'parcel')").run();
      db.prepare(`
        INSERT INTO fare_rules (id, service_type, version, commission_rate, gst_rate, gateway_fee_rate, rules_json, is_active, created_at)
        VALUES (?, 'ride', ?, ?, ?, ?, ?, 1, ?)
      `).run(crypto.randomUUID(), config.fare.version, config.fare.commissionRate, config.fare.gstRate, config.fare.gatewayFeeRate || 0, JSON.stringify(config.fare.ride), now);
      db.prepare(`
        INSERT INTO fare_rules (id, service_type, version, commission_rate, gst_rate, gateway_fee_rate, rules_json, is_active, created_at)
        VALUES (?, 'parcel', ?, ?, ?, ?, ?, 1, ?)
      `).run(crypto.randomUUID(), config.fare.version, config.fare.commissionRate, config.fare.gstRate, config.fare.gatewayFeeRate || 0, JSON.stringify(config.fare.parcel), now);
      writeAudit(db, { actorId: admin.id, action: 'admin.fare_updated', entityType: 'fare_rules', entityId: 'global', newValue: config.fare });
    });

    return { status: 200, payload: { ok: true, fare: config.fare, message: 'किराया दरें सफलतापूर्वक अपडेट हो गईं!' } };
  }

  return null;
}

module.exports = { handleAdminRoutes, applyStoredFareRules };
