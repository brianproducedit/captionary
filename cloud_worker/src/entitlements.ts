import { errorResponse, jsonResponse } from './cors';
import {
  hashSyncCode,
  normalizeSyncCode,
  signEntitlementToken,
} from './crypto';
import type { EntitlementRow, EntitlementTokenPayload, Env } from './types';

function isValidDeviceId(deviceId: unknown): deviceId is string {
  return (
    typeof deviceId === 'string' &&
    deviceId.trim().length >= 8 &&
    deviceId.trim().length <= 128
  );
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
    `SELECT id, order_id, device_id, tier, sync_code_hash, expires_at, created_at, activated_at, revoked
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
      'This 24-Hour Pass has expired.',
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

  if (row.device_id === null) {
    const update = await env.DB.prepare(
      `UPDATE entitlements
       SET device_id = ?, activated_at = ?
       WHERE id = ? AND device_id IS NULL`,
    )
      .bind(deviceId, now, row.id)
      .run();

    if ((update.meta?.changes ?? 0) === 0) {
      // Another concurrent request bound it first; re-read to verify device
      const latest = await env.DB.prepare(
        `SELECT device_id FROM entitlements WHERE id = ? LIMIT 1`,
      )
        .bind(row.id)
        .first<{ device_id: string | null }>();

      if (latest?.device_id !== deviceId) {
        return errorResponse(
          request,
          'This Sync Code is already activated on another device.',
          409,
          'DEVICE_MISMATCH',
        );
      }
    }
  }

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
    entitlement: payload,
    token,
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
  const row = await env.DB.prepare(
    `SELECT id, order_id, device_id, tier, sync_code_hash, expires_at, created_at, activated_at, revoked
     FROM entitlements
     WHERE device_id = ?
       AND revoked = 0
       AND (expires_at IS NULL OR expires_at > ?)
     ORDER BY CASE WHEN tier = 'creatorPro' THEN 0 ELSE 1 END, created_at DESC
     LIMIT 1`,
  )
    .bind(deviceId, now)
    .first<EntitlementRow>();

  if (!row) {
    return jsonResponse(request, {
      ok: true,
      active: false,
      tier: 'free',
    });
  }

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

