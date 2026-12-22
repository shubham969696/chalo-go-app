-- Production PostgreSQL + PostGIS Schema for Chalo Go (Blueprint v1.0, Section 11 & 12)
-- Local pilot runs on SQLite (src/db.js). Migrate here when scaling to cloud deployment.

CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  phone VARCHAR(20) UNIQUE NOT NULL,
  name VARCHAR(120),
  email VARCHAR(160),
  photo_url TEXT,
  language VARCHAR(8) NOT NULL DEFAULT 'hi',
  role_flags TEXT NOT NULL DEFAULT 'rider,sender',
  is_admin BOOLEAN NOT NULL DEFAULT FALSE,
  status VARCHAR(20) NOT NULL DEFAULT 'active',
  terms_accepted_at TIMESTAMPTZ,
  privacy_accepted_at TIMESTAMPTZ,
  rating_avg NUMERIC(3,2) NOT NULL DEFAULT 5.00,
  rating_count INTEGER NOT NULL DEFAULT 0,
  wallet_balance NUMERIC(12,2) NOT NULL DEFAULT 0.00,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE documents (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  doc_type VARCHAR(40) NOT NULL,
  doc_number_masked VARCHAR(64),
  file_ref TEXT,
  status VARCHAR(20) NOT NULL DEFAULT 'pending',
  reviewer_note TEXT,
  reviewed_by UUID REFERENCES users(id),
  reviewed_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE vehicles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  vehicle_type VARCHAR(20) NOT NULL,
  brand_model VARCHAR(120) NOT NULL,
  registration_number VARCHAR(32) UNIQUE NOT NULL,
  seat_capacity SMALLINT NOT NULL,
  parcel_capacity_kg NUMERIC(6,2) NOT NULL DEFAULT 5.00,
  doc_status VARCHAR(20) NOT NULL DEFAULT 'pending',
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE rides (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  driver_id UUID NOT NULL REFERENCES users(id),
  vehicle_id UUID REFERENCES vehicles(id),
  vehicle_type VARCHAR(20) NOT NULL,
  origin_name TEXT NOT NULL,
  origin_geom GEOGRAPHY(POINT, 4326) NOT NULL,
  dest_name TEXT NOT NULL,
  dest_geom GEOGRAPHY(POINT, 4326) NOT NULL,
  route_geom GEOGRAPHY(LINESTRING, 4326),
  departure_time TIMESTAMPTZ NOT NULL,
  return_time TIMESTAMPTZ,
  expires_at TIMESTAMPTZ NOT NULL,
  total_seats SMALLINT NOT NULL,
  available_seats SMALLINT NOT NULL CHECK (available_seats >= 0),
  accepts_parcel BOOLEAN NOT NULL DEFAULT TRUE,
  parcel_capacity_kg NUMERIC(6,2) NOT NULL DEFAULT 10.00,
  distance_km NUMERIC(8,2) NOT NULL,
  estimated_duration_min INTEGER NOT NULL,
  suggested_fare NUMERIC(10,2) NOT NULL,
  commission_rate NUMERIC(5,4) NOT NULL,
  fare_version VARCHAR(32) NOT NULL,
  status VARCHAR(20) NOT NULL DEFAULT 'open',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_rides_route_gist ON rides USING GIST (route_geom);
CREATE INDEX idx_rides_origin_gist ON rides USING GIST (origin_geom);
CREATE INDEX idx_rides_dest_gist ON rides USING GIST (dest_geom);

CREATE TABLE ride_stops (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  ride_id UUID NOT NULL REFERENCES rides(id) ON DELETE CASCADE,
  stop_order SMALLINT NOT NULL,
  stop_name TEXT NOT NULL,
  location_geom GEOGRAPHY(POINT, 4326) NOT NULL,
  estimated_time TIMESTAMPTZ
);

CREATE TABLE ride_bookings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  ride_id UUID NOT NULL REFERENCES rides(id),
  rider_id UUID NOT NULL REFERENCES users(id),
  driver_id UUID NOT NULL REFERENCES users(id),
  pickup_name TEXT NOT NULL,
  pickup_geom GEOGRAPHY(POINT, 4326) NOT NULL,
  drop_name TEXT NOT NULL,
  drop_geom GEOGRAPHY(POINT, 4326) NOT NULL,
  seats_requested SMALLINT NOT NULL,
  route_distance_km NUMERIC(8,2) NOT NULL,
  detour_km NUMERIC(8,2) NOT NULL,
  detour_min INTEGER NOT NULL,
  match_score NUMERIC(5,2) NOT NULL,
  fare_breakdown_json JSONB NOT NULL,
  fare_version VARCHAR(32) NOT NULL,
  total_amount NUMERIC(10,2) NOT NULL,
  commission_amount NUMERIC(10,2) NOT NULL,
  provider_earning NUMERIC(10,2) NOT NULL,
  tax_amount NUMERIC(10,2) NOT NULL DEFAULT 0,
  gateway_fee NUMERIC(10,2) NOT NULL DEFAULT 0,
  start_otp VARCHAR(6) NOT NULL,
  status VARCHAR(24) NOT NULL DEFAULT 'requested',
  payment_status VARCHAR(20) NOT NULL DEFAULT 'unpaid',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE parcels (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  sender_id UUID NOT NULL REFERENCES users(id),
  carrier_id UUID REFERENCES users(id),
  matched_ride_id UUID REFERENCES rides(id),
  pickup_name TEXT NOT NULL,
  pickup_geom GEOGRAPHY(POINT, 4326) NOT NULL,
  drop_name TEXT NOT NULL,
  drop_geom GEOGRAPHY(POINT, 4326) NOT NULL,
  receiver_name VARCHAR(120) NOT NULL,
  receiver_phone VARCHAR(20) NOT NULL,
  parcel_type VARCHAR(32) NOT NULL,
  size VARCHAR(20) NOT NULL,
  weight_kg NUMERIC(6,2) NOT NULL,
  is_fragile BOOLEAN NOT NULL DEFAULT FALSE,
  prohibited_confirmed BOOLEAN NOT NULL DEFAULT FALSE,
  fare_breakdown_json JSONB NOT NULL,
  fare_version VARCHAR(32) NOT NULL,
  total_amount NUMERIC(10,2) NOT NULL,
  commission_amount NUMERIC(10,2) NOT NULL,
  provider_earning NUMERIC(10,2) NOT NULL,
  pickup_otp VARCHAR(6) NOT NULL,
  delivery_otp VARCHAR(6) NOT NULL,
  status VARCHAR(24) NOT NULL DEFAULT 'open',
  payment_status VARCHAR(20) NOT NULL DEFAULT 'unpaid',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE payments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_type VARCHAR(16) NOT NULL,
  booking_id UUID NOT NULL,
  payer_id UUID NOT NULL REFERENCES users(id),
  payee_id UUID NOT NULL REFERENCES users(id),
  method VARCHAR(24) NOT NULL,
  gateway_ref VARCHAR(128),
  amount NUMERIC(10,2) NOT NULL,
  commission_amount NUMERIC(10,2) NOT NULL,
  provider_earning NUMERIC(10,2) NOT NULL,
  status VARCHAR(20) NOT NULL DEFAULT 'pending',
  idempotency_key VARCHAR(128) UNIQUE,
  verified_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE wallet_ledger (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id),
  entry_type VARCHAR(12) NOT NULL CHECK (entry_type IN ('credit', 'debit')),
  category VARCHAR(32) NOT NULL,
  amount NUMERIC(10,2) NOT NULL CHECK (amount > 0),
  balance_after NUMERIC(12,2) NOT NULL CHECK (balance_after >= 0),
  reference_type VARCHAR(32) NOT NULL,
  reference_id UUID NOT NULL,
  description TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE audit_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id UUID,
  action VARCHAR(64) NOT NULL,
  entity_type VARCHAR(40) NOT NULL,
  entity_id TEXT NOT NULL,
  old_value_json JSONB,
  new_value_json JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
