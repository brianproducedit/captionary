export type ProTier = 'pass24h' | 'pass30d' | 'pass365d' | 'creatorPro';

export interface Env {
  DB: D1Database;
  AI: Ai;
  ENTITLEMENT_SIGNING_KEY: string;
  ENTITLEMENT_PUBLIC_KEY?: string;
  CLOUD_AI_ENABLED?: string;
  GLOBAL_DAILY_MAX_AUDIO_SECONDS?: string;
  PAYONIFY_ENV?: string;
  PAYONIFY_PUBLISHABLE_KEY?: string;
  PAYONIFY_SECRET_KEY?: string;
  PAYONIFY_WEBHOOK_SECRET?: string;
}

export interface OrderRow {
  id: string;
  device_id: string;
  tier: ProTier;
  amount_cents: number;
  currency: string;
  payonify_ref: string | null;
  status: 'pending' | 'paid' | 'failed' | 'cancelled';
  issued_sync_code: string | null;
  issued_recovery_key?: string | null;
  claim_token_hash?: string | null;
  created_at: number;
  paid_at: number | null;
}

export interface EntitlementRow {
  id: string;
  order_id: string | null;
  device_id: string | null;
  tier: ProTier;
  sync_code_hash: string;
  recovery_key_hash?: string | null;
  expires_at: number | null;
  created_at: number;
  activated_at: number | null;
  revoked: number;
}

export interface EntitlementTokenPayload {
  v: 1;
  entitlementId: string;
  deviceId: string;
  tier: ProTier;
  issuedAt: number;
  expiresAt: number | null;
}
