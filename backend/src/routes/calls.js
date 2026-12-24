'use strict';

const crypto = require('node:crypto');
const { requireAuth, HttpError } = require('../utils/http');
const { getParticipantContext } = require('./chat');
const { createNotification } = require('./notifications');

const RING_TTL_MS = 55 * 1000;

async function handleCallRoutes({ db, method, pathname, req, body, url }) {
  // POST /api/calls/start — Initiate a WhatsApp-style WebRTC in-app voice call
  if (method === 'POST' && pathname === '/api/calls/start') {
    const user = requireAuth(db, req);
    const bookingType = body.bookingType === 'parcel' ? 'parcel' : 'ride';
    const bookingId = String(body.bookingId || '').trim();
    const offerSdp = body.offerSdp ? String(body.offerSdp) : null;
    if (!bookingId) throw new HttpError(400, 'bookingId आवश्यक है।', 'missing_booking_id');
    if (!offerSdp) throw new HttpError(400, 'WebRTC offerSdp आवश्यक है।', 'missing_offer');

    const ctx = getParticipantContext(db, user, bookingType, bookingId);
    if (!ctx.otherUserId) {
      throw new HttpError(409, 'अभी दूसरी पार्टी जुड़ी नहीं है।', 'no_callee');
    }

    const otherUser = db.prepare('SELECT id, name FROM users WHERE id = ?').get(ctx.otherUserId);
    const now = new Date().toISOString();

    // End any stale ringing/active calls for this same booking to keep signaling clean
    db.prepare(`
      UPDATE voice_calls
      SET status = 'cancelled', ended_at = ?, updated_at = ?
      WHERE booking_type = ? AND booking_id = ? AND status IN ('ringing', 'active')
    `).run(now, now, bookingType, bookingId);

    const callId = crypto.randomUUID();
    const callerName = user.name || 'Chalo Go User';
    const calleeName = otherUser?.name || 'Chalo Go User';

    db.prepare(`
      INSERT INTO voice_calls (
        id, booking_type, booking_id, caller_id, callee_id, caller_name, callee_name,
        offer_sdp, status, created_at, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'ringing', ?, ?)
    `).run(callId, bookingType, bookingId, user.id, ctx.otherUserId, callerName, calleeName, offerSdp, now, now);

    createNotification(db, {
      userId: ctx.otherUserId,
      type: 'incoming_call',
      title: `📞 ${callerName} कॉल कर रहे हैं...`,
      body: 'Chalo Go में इन-ऐप वॉइस कॉल आ रही है — उठाने के लिए खोलें!',
      data: { callId, bookingType, bookingId, callerName },
    });

    return {
      status: 201,
      payload: {
        ok: true,
        call: {
          id: callId,
          bookingType,
          bookingId,
          callerId: user.id,
          calleeId: ctx.otherUserId,
          callerName,
          calleeName,
          status: 'ringing',
          createdAt: now,
        },
      },
    };
  }

  // GET /api/calls/incoming — Poll for active incoming ringing call for logged-in user
  if (method === 'GET' && pathname === '/api/calls/incoming') {
    const user = requireAuth(db, req);
    const cutoffIso = new Date(Date.now() - RING_TTL_MS).toISOString();

    // Auto-expire stale ringing calls
    db.prepare(`
      UPDATE voice_calls SET status = 'missed', ended_at = ?, updated_at = ?
      WHERE callee_id = ? AND status = 'ringing' AND created_at < ?
    `).run(new Date().toISOString(), new Date().toISOString(), user.id, cutoffIso);

    const row = db.prepare(`
      SELECT * FROM voice_calls
      WHERE callee_id = ? AND status = 'ringing' AND created_at >= ?
      ORDER BY created_at DESC LIMIT 1
    `).get(user.id, cutoffIso);

    return {
      status: 200,
      payload: {
        ok: true,
        call: row
          ? {
              id: row.id,
              bookingType: row.booking_type,
              bookingId: row.booking_id,
              callerId: row.caller_id,
              calleeId: row.callee_id,
              callerName: row.caller_name,
              calleeName: row.callee_name,
              offerSdp: row.offer_sdp,
              status: row.status,
              createdAt: row.created_at,
            }
          : null,
      },
    };
  }

  // GET /api/calls/:id/state?since=<seq> — Poll SDP & ICE candidates from other party
  const stateMatch = pathname.match(/^\/api\/calls\/([^/]+)\/state$/);
  if (method === 'GET' && stateMatch) {
    const user = requireAuth(db, req);
    const callId = stateMatch[1];
    const since = Math.max(0, Number(url.searchParams.get('since') || 0));

    const call = db.prepare('SELECT * FROM voice_calls WHERE id = ?').get(callId);
    if (!call) throw new HttpError(404, 'कॉल नहीं मिली।', 'call_not_found');
    if (call.caller_id !== user.id && call.callee_id !== user.id) {
      throw new HttpError(403, 'इस कॉल को देखने की अनुमति नहीं है।', 'forbidden');
    }

    // Expire stale ringing call
    if (call.status === 'ringing' && Date.now() - Date.parse(call.created_at) > RING_TTL_MS) {
      const now = new Date().toISOString();
      db.prepare("UPDATE voice_calls SET status = 'missed', ended_at = ?, updated_at = ? WHERE id = ?").run(now, now, callId);
      call.status = 'missed';
    }

    const candidates = db.prepare(`
      SELECT seq, candidate_json FROM call_ice_candidates
      WHERE call_id = ? AND sender_id != ? AND seq > ?
      ORDER BY seq ASC
    `).all(callId, user.id, since);

    return {
      status: 200,
      payload: {
        ok: true,
        status: call.status,
        offerSdp: call.offer_sdp,
        answerSdp: call.answer_sdp,
        callerName: call.caller_name,
        calleeName: call.callee_name,
        candidates: candidates.map((c) => ({ seq: c.seq, candidate: JSON.parse(c.candidate_json) })),
        lastSeq: candidates.length ? candidates[candidates.length - 1].seq : since,
      },
    };
  }

  // POST /api/calls/:id/answer — Callee accepts with WebRTC answerSdp
  const answerMatch = pathname.match(/^\/api\/calls\/([^/]+)\/answer$/);
  if (method === 'POST' && answerMatch) {
    const user = requireAuth(db, req);
    const callId = answerMatch[1];
    const answerSdp = body.answerSdp ? String(body.answerSdp) : null;
    if (!answerSdp) throw new HttpError(400, 'answerSdp आवश्यक है।', 'missing_answer');

    const call = db.prepare('SELECT * FROM voice_calls WHERE id = ?').get(callId);
    if (!call) throw new HttpError(404, 'कॉल नहीं मिली।', 'call_not_found');
    if (call.callee_id !== user.id) {
      throw new HttpError(403, 'केवल रिसीवर इस कॉल को उठा सकता है।', 'forbidden');
    }
    if (call.status !== 'ringing') {
      throw new HttpError(409, 'यह कॉल अब उपलब्ध नहीं है।', 'call_not_ringing');
    }

    const now = new Date().toISOString();
    db.prepare("UPDATE voice_calls SET answer_sdp = ?, status = 'active', updated_at = ? WHERE id = ?")
      .run(answerSdp, now, callId);

    return { status: 200, payload: { ok: true, status: 'active' } };
  }

  // POST /api/calls/:id/ice — Exchange WebRTC ICE candidates
  const iceMatch = pathname.match(/^\/api\/calls\/([^/]+)\/ice$/);
  if (method === 'POST' && iceMatch) {
    const user = requireAuth(db, req);
    const callId = iceMatch[1];
    const call = db.prepare('SELECT * FROM voice_calls WHERE id = ?').get(callId);
    if (!call) throw new HttpError(404, 'कॉल नहीं मिली।', 'call_not_found');
    if (call.caller_id !== user.id && call.callee_id !== user.id) {
      throw new HttpError(403, 'अनुमति नहीं है।', 'forbidden');
    }

    const list = Array.isArray(body.candidates)
      ? body.candidates
      : body.candidate
        ? [body.candidate]
        : [];
    const now = new Date().toISOString();
    const stmt = db.prepare(`
      INSERT INTO call_ice_candidates (call_id, sender_id, candidate_json, created_at)
      VALUES (?, ?, ?, ?)
    `);
    for (const c of list.slice(0, 50)) {
      if (c && typeof c === 'object') {
        stmt.run(callId, user.id, JSON.stringify(c), now);
      }
    }
    return { status: 200, payload: { ok: true, added: list.length } };
  }

  // POST /api/calls/:id/end — End, decline or cancel call
  const endMatch = pathname.match(/^\/api\/calls\/([^/]+)\/end$/);
  if (method === 'POST' && endMatch) {
    const user = requireAuth(db, req);
    const callId = endMatch[1];
    const call = db.prepare('SELECT * FROM voice_calls WHERE id = ?').get(callId);
    if (!call) throw new HttpError(404, 'कॉल नहीं मिली।', 'call_not_found');
    if (call.caller_id !== user.id && call.callee_id !== user.id) {
      throw new HttpError(403, 'अनुमति नहीं है।', 'forbidden');
    }

    const nextStatus = call.status === 'ringing'
      ? (call.callee_id === user.id ? 'rejected' : 'cancelled')
      : 'ended';
    const now = new Date().toISOString();
    db.prepare('UPDATE voice_calls SET status = ?, ended_at = ?, updated_at = ? WHERE id = ?')
      .run(nextStatus, now, now, callId);

    return { status: 200, payload: { ok: true, status: nextStatus } };
  }

  return null;
}

module.exports = { handleCallRoutes };
