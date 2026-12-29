import { errorResponse, jsonResponse } from './cors';
import {
  generateRecoveryKey,
  hashSecretToken,
  hashSyncCode,
  normalizeSyncCode,
  signEntitlementToken,
} from './crypto';
import type {
  EntitlementRow,
  EntitlementTokenPayload,
  Env,
  ProTier,
} from './types';

const DAY_MS = 24 * 60 * 60 * 1000;

const PASS_DURATION_MS: Record<ProTier, number | null> = {
  pass24h: 1 * DAY_MS,
  pass30d: 30 * DAY_MS,
  pass365d: 365 * DAY_MS,
  creatorPro: null,
};

function isValidDeviceId(deviceId: unknown): deviceId is string {
  return (
    typeof deviceId === 'string' &&
    deviceId.trim().length >= 8 &&
    deviceId.trim().length <= 128
  );
}

function tierRank(tier: ProTier): number {
  switch (tier) {
    case 'creatorPro':
      return 4;
    case 'pass365d':
      return 3;
    case 'pass30d':
      return 2;
    case 'pass24h':
      return 1;
  }
}

export async function handleActivateEntitlement(
  request: Request,
  env: Env,
): Promise<Response> {
  let body: { syncCode?: unknown; deviceId?: unknown };
  try {
    body = (await request.json()) as { syncCode?: unknown; deviceId?: unknown };
  } catch {
    return errorResponse(request, 'Invalid JSON body.', 400, 'INVALID_JSON');
  }

  const rawSyncCode = typeof body.syncCode === 'string' ? body.syncCode : '';
  const normalizedCode = normalizeSyncCode(rawSyncCode);
  if (normalizedCode.length < 8) {
    return errorResponse(
      request,
      'Please enter a valid Sync Code (e.g. CAP-XXXX-XXXX).',
      400,
      'INVALID_SYNC_CODE',
    );
  }

  if (!isValidDeviceId(body.deviceId)) {
    return errorResponse(
      request,
      'Missing or invalid deviceId.',
      400,
      'INVALID_DEVICE_ID',
    );
  }
  const deviceId = body.deviceId.trim();

  if (!env.ENTITLEMENT_SIGNING_KEY) {
    return errorResponse(
      request,
      'Server signing key is not configured.',
      500,
      'SERVER_CONFIG_ERROR',
    );
  }

  const syncCodeHash = await hashSyncCode(normalizedCode);
  const row = await env.DB.prepare(
    `SELECT id, order_id, device_id, tier, sync_code_hash, recovery_key_hash, expires_at, created_at, activated_at, revoked
     FROM entitlements
     WHERE sync_code_hash = ?
     LIMIT 1`,
  )
    .bind(syncCodeHash)
    .first<EntitlementRow>();

  if (!row) {
    return errorResponse(
      request,
      'Sync Code not found. Check the code and try again.',
      404,
      'SYNC_CODE_NOT_FOUND',
    );
  }

  if (row.revoked === 1) {
    return errorResponse(
      request,
      'This Sync Code has been revoked.',
      403,
      'ENTITLEMENT_REVOKED',
    );
  }

  const now = Date.now();
  if (row.expires_at !== null && row.expires_at <= now) {
    return errorResponse(
      request,
      'This pass has expired.',
      403,
      'ENTITLEMENT_EXPIRED',
    );
  }

  if (row.device_id !== null && row.device_id !== deviceId) {
    return errorResponse(
      request,
      'This Sync Code is already activated on another device.',
      409,
      'DEVICE_MISMATCH',
    );
  }

  let effectiveExpiresAt = row.expires_at;

  if (row.device_id === null) {
    const durationMs = PASS_DURATION_MS[row.tier];
    if (durationMs !== null) {
      // If device already holds an active renewable pass of the same tier, extend from its expiry.
      const existingActive = await env.DB.prepare(
        `SELECT expires_at FROM entitlements
         WHERE device_id = ? AND tier = ? AND revoked = 0 AND expires_at IS NOT NULL AND expires_at > ?
         ORDER BY expires_at DESC LIMIT 1`,
      )
        .bind(deviceId, row.tier, now)
        .first<{ expires_at: number }>();

      const baseMs =
        existingActive && existingActive.expires_at > now
          ? existingActive.expires_at
          : now;
      effectiveExpiresAt = baseMs + durationMs;
    }

    const update = await env.DB.prepare(
      `UPDATE entitlements
       SET device_id = ?, activated_at = ?, expires_at = ?
       WHERE id = ? AND device_id IS NULL`,
    )
      .bind(deviceId, now, effectiveExpiresAt, row.id)
      .run();

    if ((update.meta?.changes ?? 0) === 0) {
      const latest = await env.DB.prepare(
        `SELECT device_id, expires_at FROM entitlements WHERE id = ? LIMIT 1`,
      )
        .bind(row.id)
        .first<{ device_id: string | null; expires_at: number | null }>();

      if (latest?.device_id !== deviceId) {
        return errorResponse(
          request,
          'This Sync Code is already activated on another device.',
          409,
          'DEVICE_MISMATCH',
        );
      }
      effectiveExpiresAt = latest.expires_at;
    }
  }

  const payload: EntitlementTokenPayload = {
    v: 1,
    entitlementId: row.id,
    deviceId,
    tier: row.tier,
    issuedAt: now,
    expiresAt: effectiveExpiresAt,
  };
  const token = await signEntitlementToken(
    payload,
    env.ENTITLEMENT_SIGNING_KEY,
  );

  return jsonResponse(request, {
    ok: true,
    entitlement: payload,
    token,
  });
}

export async function handleRecoverEntitlement(
  request: Request,
  env: Env,
): Promise<Response> {
  let body: { recoveryKey?: unknown; deviceId?: unknown };
  try {
    body = (await request.json()) as {
      recoveryKey?: unknown;
      deviceId?: unknown;
    };
  } catch {
    return errorResponse(request, 'Invalid JSON body.', 400, 'INVALID_JSON');
  }

  const rawKey = typeof body.recoveryKey === 'string' ? body.recoveryKey : '';
  const normalized = normalizeSyncCode(rawKey);
  if (normalized.length < 16) {
    return errorResponse(
      request,
      'Enter a valid Recovery Key (e.g. CAP-REC-XXXX-XXXX-XXXX-XXXX).',
      400,
      'INVALID_RECOVERY_KEY',
    );
  }

  if (!isValidDeviceId(body.deviceId)) {
    return errorResponse(
      request,
      'Missing or invalid deviceId.',
      400,
      'INVALID_DEVICE_ID',
    );
  }
  const newDeviceId = body.deviceId.trim();

  if (!env.ENTITLEMENT_SIGNING_KEY) {
    return errorResponse(
      request,
      'Server signing key is not configured.',
      500,
      'SERVER_CONFIG_ERROR',
    );
  }

  // Hash normalized key (and also support exact raw format with dashes)
  const hashedWithDashes = await hashSecretToken(rawKey.trim().toUpperCase());
  const row = await env.DB.prepare(
    `SELECT id, order_id, device_id, tier, sync_code_hash, recovery_key_hash, expires_at, created_at, activated_at, revoked
     FROM entitlements
     WHERE recovery_key_hash = ?
     LIMIT 1`,
  )
    .bind(hashedWithDashes)
    .first<EntitlementRow>();

  if (!row) {
    return errorResponse(
      request,
      'Recovery Key not found or already rotated.',
      404,
      'RECOVERY_KEY_NOT_FOUND',
    );
  }

  if (row.revoked === 1) {
    return errorResponse(
      request,
      'This license has been revoked.',
      403,
      'ENTITLEMENT_REVOKED',
    );
  }

  const now = Date.now();
  if (row.expires_at !== null && row.expires_at <= now) {
    return errorResponse(
      request,
      'This pass has expired.',
      403,
      'ENTITLEMENT_EXPIRED',
    );
  }

  const durationMs = PASS_DURATION_MS[row.tier];
  const effectiveExpiresAt =
    row.expires_at ?? (durationMs !== null ? now + durationMs : null);
  const newRecoveryKey = generateRecoveryKey();
  const newRecoveryHash = await hashSecretToken(newRecoveryKey);

  const update = await env.DB.prepare(
    `UPDATE entitlements
     SET device_id = ?, activated_at = COALESCE(activated_at, ?), expires_at = ?, recovery_key_hash = ?
     WHERE id = ? AND recovery_key_hash = ? AND revoked = 0`,
  )
    .bind(
      newDeviceId,
      now,
      effectiveExpiresAt,
      newRecoveryHash,
      row.id,
      hashedWithDashes,
    )
    .run();

  if ((update.meta?.changes ?? 0) === 0) {
    return errorResponse(
      request,
      'Recovery Key was already used concurrently. Try the new key.',
      409,
      'RECOVERY_CONFLICT',
    );
  }

  const payload: EntitlementTokenPayload = {
    v: 1,
    entitlementId: row.id,
    deviceId: newDeviceId,
    tier: row.tier,
    issuedAt: now,
    expiresAt: effectiveExpiresAt,
  };
  const token = await signEntitlementToken(
    payload,
    env.ENTITLEMENT_SIGNING_KEY,
  );

  return jsonResponse(request, {
    ok: true,
    entitlement: payload,
    token,
    newRecoveryKey,
  });
}

export async function handleEntitlementStatus(
  request: Request,
  env: Env,
): Promise<Response> {
  const url = new URL(request.url);
  const deviceId = url.searchParams.get('deviceId')?.trim();

  if (!isValidDeviceId(deviceId)) {
    return errorResponse(
      request,
      'Missing or invalid deviceId query parameter.',
      400,
      'INVALID_DEVICE_ID',
    );
  }

  if (!env.ENTITLEMENT_SIGNING_KEY) {
    return errorResponse(
      request,
      'Server signing key is not configured.',
      500,
      'SERVER_CONFIG_ERROR',
    );
  }

  const now = Date.now();
  const rows = await env.DB.prepare(
    `SELECT id, order_id, device_id, tier, sync_code_hash, recovery_key_hash, expires_at, created_at, activated_at, revoked
     FROM entitlements
     WHERE device_id = ?
       AND revoked = 0
       AND (expires_at IS NULL OR expires_at > ?)`,
  )
    .bind(deviceId, now)
    .all<EntitlementRow>();

  const activeRows = rows.results ?? [];
  if (activeRows.length === 0) {
    return jsonResponse(request, {
      ok: true,
      active: false,
      tier: 'free',
    });
  }

  activeRows.sort((a, b) => {
    const rankDiff = tierRank(b.tier) - tierRank(a.tier);
    if (rankDiff !== 0) return rankDiff;
    return (b.expires_at ?? Number.MAX_SAFE_INTEGER) - (a.expires_at ?? Number.MAX_SAFE_INTEGER);
  });
  const row = activeRows[0];

  const payload: EntitlementTokenPayload = {
    v: 1,
    entitlementId: row.id,
    deviceId,
    tier: row.tier,
    issuedAt: now,
    expiresAt: row.expires_at,
  };
  const token = await signEntitlementToken(
    payload,
    env.ENTITLEMENT_SIGNING_KEY,
  );

  return jsonResponse(request, {
    ok: true,
    active: true,
    tier: row.tier,
    entitlement: payload,
    token,
  });
}
