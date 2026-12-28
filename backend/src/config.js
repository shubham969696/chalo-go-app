'use strict';

/**
 * Central configuration for Chalo Go backend.
 * Reads environment variables with safe pilot/development defaults.
 * Example rates match blueprint v1.0 (22 Dec 2026) — NOT final legal/commercial rates.
 */
const path = require('node:path');

module.exports = {
  port: Number(process.env.PORT || 4000),
  host: process.env.HOST || '0.0.0.0',
  nodeEnv: process.env.NODE_ENV || 'development',
  corsOrigin: process.env.CORS_ORIGIN || '*',
  dbPath: process.env.DB_PATH || path.join(__dirname, '..', 'data', 'chalo_go.sqlite'),
  // Auth mode: 'dev' (local/pilot OTP) | 'firebase' (real Firebase Phone Auth ID token)
  authMode: process.env.AUTH_MODE || 'dev',
  firebaseProjectId: process.env.FIREBASE_PROJECT_ID || '',
  exposeDevOtp: process.env.EXPOSE_DEV_OTP !== 'false',
  otpTtlMinutes: Number(process.env.OTP_TTL_MINUTES || 5),
  otpMaxAttempts: Number(process.env.OTP_MAX_ATTEMPTS || 5),
  sessionTtlDays: Number(process.env.SESSION_TTL_DAYS || 30),

  // Route Matching defaults (PDF Section 5: 8-10 km initial search radius, configurable)
  matching: {
    maxPickupRadiusKm: Number(process.env.MAX_PICKUP_DETOUR_KM || 10),
    maxDropRadiusKm: Number(process.env.MAX_DROP_DETOUR_KM || 10),
    maxTotalDetourKm: Number(process.env.MAX_TOTAL_DETOUR_KM || 12),
    maxTimeDiffMinutes: Number(process.env.MAX_TIME_DIFF_MINUTES || 90),
    avgSpeedKmh: Number(process.env.AVG_ROAD_SPEED_KMH || 38),
    roadFactor: 1.28, // Converts straight-line haversine distance to realistic road estimate
  },

  // Configurable Fare & Commission Rules (PDF Section 7: 10% example, not final)
  fare: {
    version: 'pilot-v1.0',
    commissionRate: Number(process.env.DEFAULT_COMMISSION_RATE || 0.10),
    gstRate: Number(process.env.GST_RATE || 0.00),
    paymentGatewayFeeRate: Number(process.env.GATEWAY_FEE_RATE || 0.00),
    ride: {
      baseFare: 20,
      perKmByVehicle: {
        bike: 3.5,
        bike_plus: 4.8,
        auto: 5.5,
        mini: 6.5,
        car: 6.5,
        sedan: 8.0,
        suv: 9.5,
        xl: 9.5,
        van: 10.5,
        premium: 12.5,
      },
      perDetourKm: 4.0,
      minFare: 30,
      maxFare: 2500,
    },
    parcel: {
      baseFare: 30,
      perKm: 4.0,
      perDetourKm: 4.5,
      sizeAddon: {
        small: 0,
        medium: 25,
        large: 60,
        extra_large: 100,
      },
      perKgRate: 6.0,
      fragileAddon: 20,
      minFare: 40,
      maxFare: 3000,
    },
  },

  // Payment mode: 'mock' (local testing & pilot) | 'razorpay' (real Razorpay Orders + Webhook verified)
  paymentMode: process.env.PAYMENT_MODE || 'mock',
  razorpay: {
    keyId: process.env.RAZORPAY_KEY_ID || '',
    keySecret: process.env.RAZORPAY_KEY_SECRET || '',
    webhookSecret: process.env.RAZORPAY_WEBHOOK_SECRET || '',
  },

  // Google Maps Platform API Key (kept strictly on server — NEVER exposed in APK!)
  googleMapsApiKey: process.env.GOOGLE_MAPS_API_KEY || '',

  // Optional Geoapify API Key (free tier from public-apis — better autocomplete than Nominatim!)
  geoapifyApiKey: process.env.GEOAPIFY_API_KEY || '',

  // Pilot Broadcast: notify ALL users when someone offers a new ride (turn 'false' later!)
  broadcastNewRides: process.env.BROADCAST_NEW_RIDES !== 'false',

  // Email OTP delivery — supports:
  //  1. Google Apps Script HTTPS Webhook (port 443 — bypasses Render SMTP block, FREE, sends from YOUR Gmail!)
  //  2. Brevo HTTP API (`BREVO_API_KEY`, port 443 — 300 free emails/day)
  //  3. Resend HTTP API (`RESEND_API_KEY`, port 443)
  //  4. Direct Gmail SMTP (`GMAIL_USER` + `GMAIL_APP_PASSWORD`, port 465 — works on paid/non-firewalled hosts)
  emailOtp: {
    appsScriptUrl: process.env.GMAIL_APPS_SCRIPT_URL || '',
    appsScriptSecret: process.env.GMAIL_APPS_SCRIPT_SECRET || '',
    brevoApiKey: process.env.BREVO_API_KEY || '',
    gmailUser: process.env.GMAIL_USER || '',
    gmailAppPassword: process.env.GMAIL_APP_PASSWORD || '',
    resendApiKey: process.env.RESEND_API_KEY || '',
    fromEmail: process.env.EMAIL_FROM || 'Chalo Go <onboarding@resend.dev>',
  },

  // In-App Auto-Update Metadata (configure in Render Environment whenever releasing a new APK)
  appUpdate: {
    latestVersion: process.env.APP_LATEST_VERSION || '1.0.0',
    latestBuild: Number(process.env.APP_LATEST_BUILD || 1),
    forceUpdate: process.env.APP_FORCE_UPDATE === 'true',
    apkUrl: process.env.APP_APK_URL || '',
    releaseNotes: process.env.APP_RELEASE_NOTES || 'बग फ़िक्स और प्रदर्शन सुधार।',
  },

  // Web Admin Panel Credentials (set ADMIN_EMAIL & ADMIN_PASSWORD in Render Environment!)
  admin: {
    email: process.env.ADMIN_EMAIL || '',
    password: process.env.ADMIN_PASSWORD || '',
  },

  // Permanent Cloud Persistence via Private Supabase Storage Bucket (survives Render restarts/deploys!)
  supabase: {
    url: (process.env.SUPABASE_URL || '').replace(/\/+$/, ''),
    serviceRoleKey: process.env.SUPABASE_SERVICE_ROLE_KEY || '',
    bucket: process.env.SUPABASE_DB_BUCKET || 'chalogo-db',
    objectPath: process.env.SUPABASE_DB_OBJECT || 'chalo_go.sqlite',
  },

  // Official DigiLocker Partner OAuth2 Credentials (https://partners.digitallocker.gov.in/)
  digilocker: {
    clientId: process.env.DIGILOCKER_CLIENT_ID || '',
    clientSecret: process.env.DIGILOCKER_CLIENT_SECRET || '',
    redirectUri: process.env.DIGILOCKER_REDIRECT_URI || '',
  },

  // OpenWA-OTP WhatsApp OTP Service (secondary number: 916388186946)
  openwa: {
    baseUrl: (process.env.OPENWA_BASE_URL || '').replace(/\/+$/, ''),
    appSlug: process.env.OPENWA_APP_SLUG || 'chalogo',
    apiKey: process.env.OPENWA_API_KEY || '',
    senderNumber: process.env.OPENWA_SENDER_NUMBER || '916388186946',
  },

  // Fast2SMS Official Indian SMS OTP Gateway (https://www.fast2sms.com/)
  fast2sms: {
    apiKey: process.env.FAST2SMS_API_KEY || '',
  },

  // Prohibited parcel items (PDF Section 6 & 13)
  prohibitedItems: [
    'weapons_explosives',
    'illegal_drugs',
    'flammable_chemicals',
    'live_animals',
    'cash_jewelry_uninsured',
    'hazardous_bio_waste',
  ],
};
