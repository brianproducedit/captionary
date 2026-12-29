-- Migration 0003: Profitable tiers (pass30d, pass365d), claim-token protection,
-- hashed recovery keys and license-bound + global quota reservation tables.

CREATE TABLE IF NOT EXISTS orders_v2 (
  id TEXT PRIMARY KEY,
  device_id TEXT NOT NULL,
  tier TEXT NOT NULL CHECK (tier IN ('pass24h', 'pass30d', 'pass365d', 'creatorPro')),
  amount_cents INTEGER NOT NULL,
  currency TEXT NOT NULL DEFAULT 'USD',
  payonify_ref TEXT UNIQUE,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'paid', 'failed', 'cancelled')),
  issued_sync_code TEXT,
  issued_recovery_key TEXT,
  claim_token_hash TEXT,
  created_at INTEGER NOT NULL,
  paid_at INTEGER
);

INSERT INTO orders_v2 (id, device_id, tier, amount_cents, currency, payonify_ref, status, issued_sync_code, created_at, paid_at)
SELECT id, device_id, tier, amount_cents, currency, payonify_ref, status, issued_sync_code, created_at, paid_at FROM orders;

CREATE TABLE entitlements_v2_data (
  id TEXT PRIMARY KEY,
  order_id TEXT,
  device_id TEXT,
  tier TEXT NOT NULL CHECK (tier IN ('pass24h', 'pass30d', 'pass365d', 'creatorPro')),
  sync_code_hash TEXT NOT NULL UNIQUE,
  expires_at INTEGER,
  created_at INTEGER NOT NULL,
  activated_at INTEGER,
  revoked INTEGER NOT NULL DEFAULT 0 CHECK (revoked IN (0, 1))
);

INSERT INTO entitlements_v2_data (id, order_id, device_id, tier, sync_code_hash, expires_at, created_at, activated_at, revoked)
SELECT id, order_id, device_id, tier, sync_code_hash, expires_at, created_at, activated_at, revoked FROM entitlements;

DROP TABLE entitlements;
DROP TABLE orders;
ALTER TABLE orders_v2 RENAME TO orders;

CREATE INDEX IF NOT EXISTS idx_orders_device_id ON orders (device_id);
CREATE INDEX IF NOT EXISTS idx_orders_payonify_ref ON orders (payonify_ref);

CREATE TABLE entitlements (
  id TEXT PRIMARY KEY,
  order_id TEXT REFERENCES orders(id),
  device_id TEXT,
  tier TEXT NOT NULL CHECK (tier IN ('pass24h', 'pass30d', 'pass365d', 'creatorPro')),
  sync_code_hash TEXT NOT NULL UNIQUE,
  recovery_key_hash TEXT UNIQUE,
  expires_at INTEGER,
  created_at INTEGER NOT NULL,
  activated_at INTEGER,
  revoked INTEGER NOT NULL DEFAULT 0 CHECK (revoked IN (0, 1))
);

INSERT INTO entitlements (id, order_id, device_id, tier, sync_code_hash, expires_at, created_at, activated_at, revoked)
SELECT id, order_id, device_id, tier, sync_code_hash, expires_at, created_at, activated_at, revoked FROM entitlements_v2_data;

DROP TABLE entitlements_v2_data;

CREATE INDEX IF NOT EXISTS idx_entitlements_device_id ON entitlements (device_id);
CREATE INDEX IF NOT EXISTS idx_entitlements_sync_code_hash ON entitlements (sync_code_hash);
CREATE INDEX IF NOT EXISTS idx_entitlements_recovery_key_hash ON entitlements (recovery_key_hash);

CREATE TABLE IF NOT EXISTS entitlement_usage_daily (
  entitlement_id TEXT NOT NULL,
  day_utc TEXT NOT NULL,
  audio_seconds INTEGER NOT NULL DEFAULT 0,
  reserved_seconds INTEGER NOT NULL DEFAULT 0,
  requests_count INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (entitlement_id, day_utc)
);

CREATE TABLE IF NOT EXISTS entitlement_usage_monthly (
  entitlement_id TEXT NOT NULL,
  month_utc TEXT NOT NULL,
  audio_seconds INTEGER NOT NULL DEFAULT 0,
  reserved_seconds INTEGER NOT NULL DEFAULT 0,
  requests_count INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (entitlement_id, month_utc)
);

CREATE TABLE IF NOT EXISTS global_ai_usage (
  day_utc TEXT PRIMARY KEY,
  audio_seconds INTEGER NOT NULL DEFAULT 0,
  reserved_seconds INTEGER NOT NULL DEFAULT 0,
  requests_count INTEGER NOT NULL DEFAULT 0
);

