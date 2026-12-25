'use strict';

const crypto = require('node:crypto');
const { requireAuth, HttpError } = require('../utils/http');

/**
 * Persists a notification. Pass `userId: '*'` to broadcast to EVERY installed user
 * (used during pilot when someone offers a new ride; controlled by BROADCAST_NEW_RIDES).
 */
function createNotification(db, { userId = '*', type = 'system', title, body, data = null }) {
  const id = crypto.randomUUID();
  const now = new Date().toISOString();
  db.prepare(`
    INSERT INTO notifications (id, user_id, type, title, body, data_json, created_at)
    VALUES (?, ?, ?, ?, ?, ?, ?)
  `).run(id, userId, type, String(title || ''), String(body || ''), data ? JSON.stringify(data) : null, now);
  return { id, userId, type, title, body, data, createdAt: now };
}

async function handleNotificationRoutes({ db, method, pathname, req, body, url }) {
  // GET /api/notifications?since=...
  if (method === 'GET' && pathname === '/api/notifications') {
    const user = requireAuth(db, req);
    const since = url.searchParams.get('since') || '';
    let rows;
    if (since && !Number.isNaN(Date.parse(since))) {
      rows = db.prepare(`
        SELECT n.*, nr.read_at
        FROM notifications n
        LEFT JOIN notification_reads nr ON nr.notification_id = n.id AND nr.user_id = ?
        LEFT JOIN notification_dismissals nd ON nd.notification_id = n.id AND nd.user_id = ?
        WHERE (n.user_id = ? OR n.user_id = '*') AND nd.notification_id IS NULL AND n.created_at > ?
        ORDER BY n.created_at DESC
        LIMIT 50
      `).all(user.id, user.id, user.id, since);
    } else {
      rows = db.prepare(`
        SELECT n.*, nr.read_at
        FROM notifications n
        LEFT JOIN notification_reads nr ON nr.notification_id = n.id AND nr.user_id = ?
        LEFT JOIN notification_dismissals nd ON nd.notification_id = n.id AND nd.user_id = ?
        WHERE (n.user_id = ? OR n.user_id = '*') AND nd.notification_id IS NULL
        ORDER BY n.created_at DESC
        LIMIT 50
      `).all(user.id, user.id, user.id);
    }

    const unreadCount = db.prepare(`
      SELECT COUNT(*) AS c
      FROM notifications n
      LEFT JOIN notification_reads nr ON nr.notification_id = n.id AND nr.user_id = ?
      LEFT JOIN notification_dismissals nd ON nd.notification_id = n.id AND nd.user_id = ?
      WHERE (n.user_id = ? OR n.user_id = '*') AND nd.notification_id IS NULL AND nr.read_at IS NULL
    `).get(user.id, user.id, user.id).c;

    return {
      status: 200,
      payload: {
        ok: true,
        unreadCount: Number(unreadCount || 0),
        notifications: rows.map((r) => ({
          id: r.id,
          type: r.type,
          title: r.title,
          body: r.body,
          isBroadcast: r.user_id === '*',
          isRead: Boolean(r.read_at),
          data: r.data_json ? JSON.parse(r.data_json) : null,
          createdAt: r.created_at,
        })),
      },
    };
  }

  // POST /api/notifications/read
  if (method === 'POST' && pathname === '/api/notifications/read') {
    const user = requireAuth(db, req);
    const now = new Date().toISOString();
    const ids = Array.isArray(body.ids) ? body.ids : [];
    const insertRead = db.prepare(`
      INSERT OR IGNORE INTO notification_reads (notification_id, user_id, read_at)
      VALUES (?, ?, ?)
    `);

    if (ids.length > 0) {
      for (const id of ids) {
        insertRead.run(String(id), user.id, now);
      }
    } else {
      const all = db.prepare(`
        SELECT id FROM notifications WHERE user_id = ? OR user_id = '*'
      `).all(user.id);
      for (const row of all) {
        insertRead.run(row.id, user.id, now);
      }
    }
    return { status: 200, payload: { ok: true } };
  }

  // DELETE /api/notifications — Clear all notifications for current user
  if (method === 'DELETE' && pathname === '/api/notifications') {
    const user = requireAuth(db, req);
    const now = new Date().toISOString();
    const broadcasts = db.prepare("SELECT id FROM notifications WHERE user_id = '*'").all();
    const ins = db.prepare(`
      INSERT OR IGNORE INTO notification_dismissals (notification_id, user_id, dismissed_at)
      VALUES (?, ?, ?)
    `);
    for (const row of broadcasts) {
      ins.run(row.id, user.id, now);
    }
    db.prepare('DELETE FROM notifications WHERE user_id = ?').run(user.id);
    return { status: 200, payload: { ok: true, cleared: true } };
  }

  // DELETE /api/notifications/:id — Dismiss broadcast or delete own notification
  const delMatch = pathname.match(/^\/api\/notifications\/([^/]+)$/);
  if (method === 'DELETE' && delMatch) {
    const user = requireAuth(db, req);
    const id = delMatch[1];
    const row = db.prepare('SELECT id, user_id FROM notifications WHERE id = ?').get(id);
    if (!row) {
      return { status: 200, payload: { ok: true, deleted: id } };
    }
    if (row.user_id === user.id) {
      db.prepare('DELETE FROM notifications WHERE id = ? AND user_id = ?').run(id, user.id);
    } else if (row.user_id === '*') {
      db.prepare(`
        INSERT OR IGNORE INTO notification_dismissals (notification_id, user_id, dismissed_at)
        VALUES (?, ?, ?)
      `).run(id, user.id, new Date().toISOString());
    } else {
      throw new HttpError(403, 'यह सूचना हटाने की अनुमति नहीं है।', 'forbidden');
    }
    return { status: 200, payload: { ok: true, deleted: id } };
  }

  // POST /api/notifications/register-token
  if (method === 'POST' && pathname === '/api/notifications/register-token') {
    const user = requireAuth(db, req);
    const token = String(body.token || '').trim();
    if (!token) {
      throw new HttpError(400, 'Device token आवश्यक है।', 'missing_token');
    }
    const now = new Date().toISOString();
    db.prepare(`
      INSERT INTO device_tokens (token, user_id, platform, updated_at)
      VALUES (?, ?, ?, ?)
      ON CONFLICT(token) DO UPDATE SET user_id = excluded.user_id, platform = excluded.platform, updated_at = excluded.updated_at
    `).run(token, user.id, String(body.platform || 'android'), now);
    return { status: 200, payload: { ok: true } };
  }

  return null;
}

module.exports = { handleNotificationRoutes, createNotification };
