-- Captionary Cloud Worker D1 Initial Schema

CREATE TABLE IF NOT EXISTS orders (
  id TEXT PRIMARY KEY,
  device_id TEXT NOT NULL,
  tier TEXT NOT NULL CHECK (tier IN ('pass24h', 'creatorPro')),
  amount_cents INTEGER NOT NULL,
  currency TEXT NOT NULL DEFAULT 'USD',
  payonify_ref TEXT UNIQUE,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'paid', 'failed', 'cancelled')),
  created_at INTEGER NOT NULL,
  paid_at INTEGER
);

CREATE INDEX IF NOT EXISTS idx_orders_device_id ON orders (device_id);
CREATE INDEX IF NOT EXISTS idx_orders_payonify_ref ON orders (payonify_ref);

CREATE TABLE IF NOT EXISTS entitlements (
  id TEXT PRIMARY KEY,
  order_id TEXT REFERENCES orders(id),
  device_id TEXT,
  tier TEXT NOT NULL CHECK (tier IN ('pass24h', 'creatorPro')),
  sync_code_hash TEXT NOT NULL UNIQUE,
  expires_at INTEGER,
  created_at INTEGER NOT NULL,
  activated_at INTEGER,
  revoked INTEGER NOT NULL DEFAULT 0 CHECK (revoked IN (0, 1))
);

CREATE INDEX IF NOT EXISTS idx_entitlements_device_id ON entitlements (device_id);
CREATE INDEX IF NOT EXISTS idx_entitlements_sync_code_hash ON entitlements (sync_code_hash);

CREATE TABLE IF NOT EXISTS ai_usage (
  device_id TEXT NOT NULL,
  day_utc TEXT NOT NULL,
  audio_seconds INTEGER NOT NULL DEFAULT 0,
  requests_count INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (device_id, day_utc)
);

