'use strict';

const crypto = require('node:crypto');
const { requireAuth, HttpError } = require('../utils/http');
const { createNotification } = require('./notifications');

function addSystemWelcomeMessage(db, { bookingType, bookingId, message }) {
  const id = crypto.randomUUID();
  const now = new Date().toISOString();
  db.prepare(`
    INSERT INTO chat_messages (id, booking_type, booking_id, sender_id, sender_role, sender_name, message, is_system, created_at)
    VALUES (?, ?, ?, NULL, 'system', 'Chalo Go', ?, 1, ?)
  `).run(id, bookingType, bookingId, String(message), now);
  return { id, bookingType, bookingId, senderRole: 'system', senderName: 'Chalo Go', message, isSystem: true, createdAt: now };
}

function getParticipantContext(db, user, bookingType, bookingId) {
  if (bookingType === 'ride') {
    const b = db.prepare('SELECT * FROM ride_bookings WHERE id = ?').get(bookingId);
    if (!b) throw new HttpError(404, 'राइड बुकिंग नहीं मिली।', 'booking_not_found');
    if (b.rider_id === user.id) {
      return { role: 'rider', otherUserId: b.driver_id, summary: `${b.pickup_name} → ${b.drop_name}` };
    }
    if (b.driver_id === user.id) {
      return { role: 'driver', otherUserId: b.rider_id, summary: `${b.pickup_name} → ${b.drop_name}` };
    }
    throw new HttpError(403, 'इस चैट को देखने की अनुमति नहीं है।', 'forbidden');
  }
  if (bookingType === 'parcel') {
    const p = db.prepare('SELECT * FROM parcels WHERE id = ?').get(bookingId);
    if (!p) throw new HttpError(404, 'पार्सल नहीं मिला।', 'parcel_not_found');
    if (p.sender_id === user.id) {
      return { role: 'sender', otherUserId: p.carrier_id, summary: `${p.pickup_name} → ${p.drop_name}` };
    }
    if (p.carrier_id === user.id) {
      return { role: 'carrier', otherUserId: p.sender_id, summary: `${p.pickup_name} → ${p.drop_name}` };
    }
    throw new HttpError(403, 'इस चैट को देखने की अनुमति नहीं है।', 'forbidden');
  }
  throw new HttpError(400, 'bookingType "ride" या "parcel" होना चाहिए।', 'invalid_booking_type');
}

async function handleChatRoutes({ db, method, pathname, req, body }) {
  const match = pathname.match(/^\/api\/chat\/(ride|parcel)\/([^/]+)$/);
  if (!match) return null;

  const user = requireAuth(db, req);
  const bookingType = match[1];
  const bookingId = match[2];
  const ctx = getParticipantContext(db, user, bookingType, bookingId);

  // GET /api/chat/:bookingType/:bookingId
  if (method === 'GET') {
    const rows = db.prepare(`
      SELECT * FROM chat_messages
      WHERE booking_type = ? AND booking_id = ?
      ORDER BY created_at ASC
      LIMIT 200
    `).all(bookingType, bookingId);

    const otherUser = ctx.otherUserId
      ? db.prepare('SELECT id, name, phone, rating_avg FROM users WHERE id = ?').get(ctx.otherUserId)
      : null;

    return {
      status: 200,
      payload: {
        ok: true,
        myRole: ctx.role,
        otherParty: otherUser
          ? {
              id: otherUser.id,
              name: otherUser.name || 'Chalo Go User',
              phone: otherUser.phone && !String(otherUser.phone).startsWith('pending:') ? otherUser.phone : null,
              ratingAvg: Number(otherUser.rating_avg || 5.0),
            }
          : null,
        messages: rows.map((r) => ({
          id: r.id,
          senderId: r.sender_id,
          senderRole: r.sender_role,
          senderName: r.sender_name,
          message: r.message,
          isSystem: Boolean(r.is_system),
          isMine: r.sender_id === user.id,
          createdAt: r.created_at,
        })),
      },
    };
  }

  // POST /api/chat/:bookingType/:bookingId
  if (method === 'POST') {
    const text = String(body.message || '').trim().slice(0, 1000);
    if (!text) {
      throw new HttpError(400, 'मैसेज खाली नहीं हो सकता।', 'empty_message');
    }
    const id = crypto.randomUUID();
    const now = new Date().toISOString();
    const senderName = user.name || (ctx.role === 'driver' ? 'Driver' : 'User');

    db.prepare(`
      INSERT INTO chat_messages (id, booking_type, booking_id, sender_id, sender_role, sender_name, message, is_system, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?)
    `).run(id, bookingType, bookingId, user.id, ctx.role, senderName, text, now);

    // Notify the other participant immediately so their phone buzzes/rings!
    if (ctx.otherUserId) {
      createNotification(db, {
        userId: ctx.otherUserId,
        type: 'chat_message',
        title: `${senderName} का नया मैसेज 💬`,
        body: text.length > 90 ? `${text.slice(0, 90)}...` : text,
        data: { bookingType, bookingId },
      });
    }

    return {
      status: 201,
      payload: {
        ok: true,
        message: {
          id,
          senderId: user.id,
          senderRole: ctx.role,
          senderName,
          message: text,
          isSystem: false,
          isMine: true,
          createdAt: now,
        },
      },
    };
  }

  return null;
}

module.exports = { handleChatRoutes, addSystemWelcomeMessage, getParticipantContext };
