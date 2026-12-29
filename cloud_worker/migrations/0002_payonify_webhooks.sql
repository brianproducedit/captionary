-- Payonify checkout & webhook idempotency additions

ALTER TABLE orders ADD COLUMN issued_sync_code TEXT;

CREATE TABLE IF NOT EXISTS webhook_events (
  id TEXT PRIMARY KEY,
  type TEXT NOT NULL,
  received_at INTEGER NOT NULL
);

