'use strict';

const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const { URL } = require('node:url');
const config = require('./config');
const { getDb } = require('./db');
const { HttpError, sendJson, readRawBody } = require('./utils/http');
const { handleAuthRoutes } = require('./routes/auth');
const { handleRideRoutes } = require('./routes/rides');
const { handleParcelRoutes } = require('./routes/parcels');
const { handlePaymentRoutes } = require('./routes/payments');
const { handleLocationRoutes } = require('./routes/location');
const { handleMapsRoutes } = require('./routes/maps');
const { handleUtilsRoutes } = require('./routes/utils');
const { handleNotificationRoutes } = require('./routes/notifications');
const { handleChatRoutes } = require('./routes/chat');
const { handleCallRoutes } = require('./routes/calls');
const { handleAdminRoutes, applyStoredFareRules } = require('./routes/admin');
const { handleKycRoutes } = require('./routes/kyc');
const { handlePartnerRoutes } = require('./routes/partner');
const { getEmailOtpProvider } = require('./utils/mailer');
const supabaseSync = require('./utils/supabase_sync');

async function dispatchRequest(db, { method, urlPath, headers = {}, body = {}, rawBody = '' }) {
  const url = new URL(urlPath || '/', `http://${headers.host || 'localhost'}`);
  const pathname = url.pathname.replace(/\/+$/, '') || '/';
  const upperMethod = (method || 'GET').toUpperCase();

  // In-App Auto-Update check endpoint
  if (upperMethod === 'GET' && pathname === '/api/app/version') {
    return {
      status: 200,
      payload: {
        ok: true,
        latestVersion: config.appUpdate.latestVersion,
        latestBuild: config.appUpdate.latestBuild,
        forceUpdate: config.appUpdate.forceUpdate,
        apkUrl: config.appUpdate.apkUrl,
        releaseNotes: config.appUpdate.releaseNotes,
      },
    };
  }

  // Health & readiness check (Render.com healthCheckPath)
  if (upperMethod === 'GET' && (pathname === '/' || pathname === '/api/health')) {
    return {
      status: 200,
      payload: {
        ok: true,
        service: 'Chalo Go API (चलो साथ, आगे बढ़ें!)',
        version: '1.0.0',
        env: config.nodeEnv,
        authMode: config.authMode,
        firebaseConfigured: Boolean(config.firebaseProjectId),
        paymentMode: config.paymentMode,
        razorpayConfigured: Boolean(config.razorpay.keyId && config.razorpay.keySecret),
        googleMapsConfigured: Boolean(config.googleMapsApiKey),
        geoapifyConfigured: Boolean(config.geoapifyApiKey),
        broadcastNewRides: Boolean(config.broadcastNewRides),
        emailOtpConfigured: getEmailOtpProvider() !== 'none',
        emailOtpProvider: getEmailOtpProvider(),
        supabaseBackupConfigured: supabaseSync.isConfigured(),
        supabaseBackup: supabaseSync.getStatus(),
        fareVersion: config.fare.version,
        timestamp: new Date().toISOString(),
      },
    };
  }

  const req = { method: upperMethod, headers };
  const ctx = { db, method: upperMethod, pathname, req, body, rawBody, url };

  const result =
    (await handleAuthRoutes(ctx)) ||
    (await handleRideRoutes(ctx)) ||
    (await handleParcelRoutes(ctx)) ||
    (await handlePaymentRoutes(ctx)) ||
    (await handleLocationRoutes(ctx)) ||
    (await handleMapsRoutes(ctx)) ||
    (await handleUtilsRoutes(ctx)) ||
    (await handleNotificationRoutes(ctx)) ||
    (await handleChatRoutes(ctx)) ||
    (await handleCallRoutes(ctx)) ||
    (await handleKycRoutes(ctx)) ||
    (await handlePartnerRoutes(ctx)) ||
    (await handleAdminRoutes(ctx));

  if (!result) {
    throw new HttpError(404, `Route not found: ${upperMethod} ${pathname}`, 'not_found');
  }

  return result;
}

function createAppServer(customDb = null) {
  const db = customDb || getDb();
  applyStoredFareRules(db);

  const adminHtmlPath = path.join(__dirname, '..', 'public', 'admin', 'index.html');

  return http.createServer(async (req, res) => {
    // Serve Web Admin Dashboard SPA directly from Render at /admin
    const reqPath = (req.url || '/').split('?')[0];
    if (req.method === 'GET' && reqPath === '/admin/logo.png') {
      try {
        const png = fs.readFileSync(path.join(__dirname, '..', 'public', 'admin', 'logo.png'));
        res.writeHead(200, { 'Content-Type': 'image/png', 'Cache-Control': 'public, max-age=86400' });
        res.end(png);
        return;
      } catch (_) {
        res.writeHead(404);
        res.end();
        return;
      }
    }
    if (req.method === 'GET' && (reqPath === '/admin' || reqPath === '/admin/' || reqPath === '/admin/index.html')) {
      try {
        const html = fs.readFileSync(adminHtmlPath);
        res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store' });
        res.end(html);
        return;
      } catch (e) {
        res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
        res.end('Admin UI not found');
        return;
      }
    }
    // Handle CORS preflight
    if (req.method === 'OPTIONS') {
      res.writeHead(204, {
        'Access-Control-Allow-Origin': config.corsOrigin,
        'Access-Control-Allow-Methods': 'GET, POST, PUT, PATCH, DELETE, OPTIONS',
        'Access-Control-Allow-Headers': 'Content-Type, Authorization, Idempotency-Key, X-Razorpay-Signature',
      });
      res.end();
      return;
    }

    try {
      const method = (req.method || 'GET').toUpperCase();
      let rawBody = '';
      let body = {};
      if (['POST', 'PUT', 'PATCH'].includes(method)) {
        rawBody = await readRawBody(req);
        if (rawBody.trim()) {
          try {
            body = JSON.parse(rawBody);
          } catch {
            throw new HttpError(400, 'Invalid JSON body', 'invalid_json');
          }
        }
      }
      const result = await dispatchRequest(db, {
        method,
        urlPath: req.url || '/',
        headers: req.headers,
        body,
        rawBody,
      });
      // Automatically persist every successful write to permanent Supabase Storage!
      if (['POST', 'PUT', 'PATCH', 'DELETE'].includes(method) && result.status < 400) {
        const p = (req.url || '/').split('?')[0];
        if (!p.startsWith('/api/fares/quote') && !p.startsWith('/api/maps/') && !p.startsWith('/api/calls/')) {
          supabaseSync.scheduleBackup(db, 1500);
        }
      }
      sendJson(res, result.status, result.payload, config.corsOrigin);
    } catch (err) {
      if (err instanceof HttpError) {
        sendJson(res, err.status, {
          ok: false,
          error: { code: err.code, message: err.message, details: err.details },
        }, config.corsOrigin);
        return;
      }
      console.error('[Chalo Go API Error]', err);
      sendJson(res, 500, {
        ok: false,
        error: { code: 'internal_error', message: 'सर्वर में त्रुटि आई। कृपया पुनः प्रयास करें।' },
      }, config.corsOrigin);
    }
  });
}

if (require.main === module) {
  (async () => {
    // 1. Restore latest permanent SQLite snapshot from Supabase BEFORE opening the DB!
    await supabaseSync.restoreDatabaseFromSupabase(config.dbPath);

    const db = getDb();
    const server = createAppServer(db);
    server.listen(config.port, config.host, () => {
      console.log(`✅ Chalo Go API running at http://${config.host}:${config.port} (${config.nodeEnv})`);
      console.log(`   Database: ${config.dbPath}`);
      console.log(`   Supabase Cloud Backup: ${supabaseSync.isConfigured() ? 'ACTIVE' : 'NOT CONFIGURED'} (${supabaseSync.getStatus().restoreStatus})`);
      console.log(`   Auth Mode: ${config.authMode} (Dev OTP exposed: ${config.exposeDevOtp})`);
      console.log(`   Payment Mode: ${config.paymentMode} (Razorpay ready: ${Boolean(config.razorpay.keyId && config.razorpay.keySecret)})`);
    });

    // Periodic safety backup every 3 minutes while running
    if (supabaseSync.isConfigured()) {
      setInterval(() => supabaseSync.backupDatabaseToSupabase(db), 3 * 60 * 1000).unref();
    }

    // Graceful shutdown: flush final SQLite snapshot to Supabase before Render exits!
    const shutdown = async (signal) => {
      console.log(`\n${signal} received — flushing DB to Supabase & shutting down gracefully...`);
      try {
        await supabaseSync.flushBackupNow(db);
      } catch (_) {}
      server.close(() => {
        process.exit(0);
      });
      setTimeout(() => process.exit(1), 8000).unref();
    };
    process.on('SIGTERM', () => shutdown('SIGTERM'));
    process.on('SIGINT', () => shutdown('SIGINT'));
  })();
}

module.exports = { createAppServer, dispatchRequest };
