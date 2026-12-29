import { beforeAll, describe, expect, it } from 'vitest';
import worker from '../src/index';
import {
  generateSyncCode,
  hashSyncCode,
  normalizeSyncCode,
  verifyEntitlementToken,
} from '../src/crypto';
import type { EntitlementRow, Env } from '../src/types';

function toBase64(buffer: ArrayBuffer): string {
  return Buffer.from(buffer).toString('base64');
}

class InMemoryD1 {
  entitlements: EntitlementRow[] = [];

  prepare(query: string) {
    const db = this;
    let bound: unknown[] = [];

    return {
      bind(...args: unknown[]) {
        bound = args;
        return this;
      },
      async all<T>() {
        if (query.includes('FROM entitlements') && query.includes('WHERE device_id = ?')) {
          const [deviceId, now] = bound as [string, number];
          const matches = db.entitlements.filter(
            (e) =>
              e.device_id === deviceId &&
              e.revoked === 0 &&
              (e.expires_at === null || e.expires_at > now),
          );
          return { results: matches as T[] };
        }
        return { results: [] as T[] };
      },
      async first<T>() {
        if (query.includes('WHERE sync_code_hash = ?')) {
          const hash = bound[0] as string;
          return (db.entitlements.find((e) => e.sync_code_hash === hash) ??
            null) as T | null;
        }
        if (query.includes('WHERE recovery_key_hash = ?')) {
          const hash = bound[0] as string;
          return (db.entitlements.find((e) => e.recovery_key_hash === hash) ??
            null) as T | null;
        }
        if (query.includes('SELECT expires_at FROM entitlements')) {
          const [deviceId, tier, now] = bound as [string, string, number];
          const match = db.entitlements
            .filter(
              (e) =>
                e.device_id === deviceId &&
                e.tier === tier &&
                e.revoked === 0 &&
                e.expires_at !== null &&
                e.expires_at > now,
            )
            .sort((a, b) => (b.expires_at ?? 0) - (a.expires_at ?? 0))[0];
          return (match ? { expires_at: match.expires_at } : null) as T | null;
        }
        if (query.includes('SELECT device_id, expires_at FROM entitlements WHERE id = ?')) {
          const id = bound[0] as string;
          const row = db.entitlements.find((e) => e.id === id);
          return (row
            ? { device_id: row.device_id, expires_at: row.expires_at }
            : null) as T | null;
        }
        return null;
      },
      async run() {
        if (query.includes('SET device_id = ?, activated_at = ?, expires_at = ?')) {
          const [deviceId, activatedAt, expiresAt, id] = bound as [
            string,
            number,
            number | null,
            string,
          ];
          const row = db.entitlements.find(
            (e) => e.id === id && e.device_id === null,
          );
          if (row) {
            row.device_id = deviceId;
            row.activated_at = activatedAt;
            row.expires_at = expiresAt;
            return { meta: { changes: 1 } };
          }
          return { meta: { changes: 0 } };
        }
        if (query.includes('recovery_key_hash = ?') && query.includes('WHERE id = ? AND recovery_key_hash = ?')) {
          const [newDeviceId, now, expiresAt, newRecoveryHash, id, oldRecoveryHash] = bound as [
            string,
            number,
            number | null,
            string,
            string,
            string,
          ];
          const row = db.entitlements.find(
            (e) =>
              e.id === id &&
              e.recovery_key_hash === oldRecoveryHash &&
              e.revoked === 0,
          );
          if (row) {
            row.device_id = newDeviceId;
            row.activated_at = row.activated_at ?? now;
            row.expires_at = expiresAt;
            row.recovery_key_hash = newRecoveryHash;
            return { meta: { changes: 1 } };
          }
          return { meta: { changes: 0 } };
        }
        return { meta: { changes: 0 } };
      },
    };
  }
}

describe('cloud_worker entitlements & crypto', () => {
  let privateKeyBase64: string;
  let publicKeyBase64: string;

  beforeAll(async () => {
    const keyPair = (await crypto.subtle.generateKey(
      { name: 'Ed25519' },
      true,
      ['sign', 'verify'],
    )) as CryptoKeyPair;
    privateKeyBase64 = toBase64(
      (await crypto.subtle.exportKey('pkcs8', keyPair.privateKey)) as ArrayBuffer,
    );
    publicKeyBase64 = toBase64(
      (await crypto.subtle.exportKey('spki', keyPair.publicKey)) as ArrayBuffer,
    );
  });

  function makeEnv(db: InMemoryD1): Env {
    return {
      DB: db as unknown as D1Database,
      AI: {} as Ai,
      ENTITLEMENT_SIGNING_KEY: privateKeyBase64,
      ENTITLEMENT_PUBLIC_KEY: publicKeyBase64,
    };
  }

  it('generates and normalizes sync codes consistently', () => {
    const code = generateSyncCode();
    expect(code).toMatch(/^CAP-[2-9A-HJ-KM-NP-Z]{4}-[2-9A-HJ-KM-NP-Z]{4}$/);
    expect(normalizeSyncCode(` ${code.toLowerCase()} `)).toBe(
      normalizeSyncCode(code),
    );
  });

  it('responds 200 on GET /health with CORS headers', async () => {
    const db = new InMemoryD1();
    const res = await worker.fetch(
      new Request('https://api.captionary.co.zw/health', {
        headers: { Origin: 'https://captionary.co.zw' },
      }),
      makeEnv(db),
    );
    expect(res.status).toBe(200);
    expect(res.headers.get('Access-Control-Allow-Origin')).toBe(
      'https://captionary.co.zw',
    );
    const body = (await res.json()) as { ok: boolean; service: string };
    expect(body.ok).toBe(true);
    expect(body.service).toBe('captionary-api');
  });

  it('activates a valid sync code, binds deviceId, and signs Ed25519 token', async () => {
    const db = new InMemoryD1();
    const code = generateSyncCode();
    db.entitlements.push({
      id: 'ent_1',
      order_id: 'ord_1',
      device_id: null,
      tier: 'creatorPro',
      sync_code_hash: await hashSyncCode(code),
      expires_at: null,
      created_at: Date.now() - 1000,
      activated_at: null,
      revoked: 0,
    });

    const res = await worker.fetch(
      new Request('https://api.captionary.co.zw/api/entitlements/activate', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          syncCode: code.toLowerCase().replace(/-/g, ' '),
          deviceId: 'device-uuid-1234',
        }),
      }),
      makeEnv(db),
    );

    expect(res.status).toBe(200);
    const data = (await res.json()) as {
      ok: boolean;
      token: string;
      entitlement: { tier: string; deviceId: string };
    };
    expect(data.ok).toBe(true);
    expect(data.entitlement.tier).toBe('creatorPro');
    expect(data.entitlement.deviceId).toBe('device-uuid-1234');

    const verified = await verifyEntitlementToken(data.token, publicKeyBase64);
    expect(verified).not.toBeNull();
    expect(verified?.deviceId).toBe('device-uuid-1234');
    expect(verified?.tier).toBe('creatorPro');

    // Tampered token must fail verification
    const tampered = `${data.token.slice(0, -4)}AAAA`;
    expect(await verifyEntitlementToken(tampered, publicKeyBase64)).toBeNull();
  });

  it('rejects activation on a different device with 409', async () => {
    const db = new InMemoryD1();
    const code = generateSyncCode();
    db.entitlements.push({
      id: 'ent_2',
      order_id: 'ord_2',
      device_id: 'device-owner-1111',
      tier: 'creatorPro',
      sync_code_hash: await hashSyncCode(code),
      expires_at: null,
      created_at: Date.now(),
      activated_at: Date.now(),
      revoked: 0,
    });

    const res = await worker.fetch(
      new Request('https://api.captionary.co.zw/api/entitlements/activate', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          syncCode: code,
          deviceId: 'device-other-2222',
        }),
      }),
      makeEnv(db),
    );
    expect(res.status).toBe(409);
  });

  it('rejects revoked or expired entitlements with 403', async () => {
    const db = new InMemoryD1();
    const revokedCode = generateSyncCode();
    const expiredCode = generateSyncCode();
    db.entitlements.push(
      {
        id: 'ent_rev',
        order_id: null,
        device_id: null,
        tier: 'creatorPro',
        sync_code_hash: await hashSyncCode(revokedCode),
        expires_at: null,
        created_at: Date.now(),
        activated_at: null,
        revoked: 1,
      },
      {
        id: 'ent_exp',
        order_id: null,
        device_id: null,
        tier: 'pass24h',
        sync_code_hash: await hashSyncCode(expiredCode),
        expires_at: Date.now() - 5000,
        created_at: Date.now() - 10000,
        activated_at: null,
        revoked: 0,
      },
    );

    const revRes = await worker.fetch(
      new Request('https://api.captionary.co.zw/api/entitlements/activate', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          syncCode: revokedCode,
          deviceId: 'device-uuid-1234',
        }),
      }),
      makeEnv(db),
    );
    expect(revRes.status).toBe(403);

    const expRes = await worker.fetch(
      new Request('https://api.captionary.co.zw/api/entitlements/activate', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          syncCode: expiredCode,
          deviceId: 'device-uuid-1234',
        }),
      }),
      makeEnv(db),
    );
    expect(expRes.status).toBe(403);
  });

  it('restores active entitlement via GET /api/entitlements/status', async () => {
    const db = new InMemoryD1();
    const code = generateSyncCode();
    db.entitlements.push({
      id: 'ent_restore',
      order_id: 'ord_r',
      device_id: 'device-uuid-9999',
      tier: 'pass24h',
      sync_code_hash: await hashSyncCode(code),
      expires_at: Date.now() + 60_000,
      created_at: Date.now(),
      activated_at: Date.now(),
      revoked: 0,
    });

    const activeRes = await worker.fetch(
      new Request(
        'https://api.captionary.co.zw/api/entitlements/status?deviceId=device-uuid-9999',
      ),
      makeEnv(db),
    );
    expect(activeRes.status).toBe(200);
    const activeData = (await activeRes.json()) as {
      active: boolean;
      tier: string;
      token: string;
    };
    expect(activeData.active).toBe(true);
    expect(activeData.tier).toBe('pass24h');
    expect(
      await verifyEntitlementToken(activeData.token, publicKeyBase64),
    ).not.toBeNull();

    const freeRes = await worker.fetch(
      new Request(
        'https://api.captionary.co.zw/api/entitlements/status?deviceId=device-unknown-000',
      ),
      makeEnv(db),
    );
    expect(freeRes.status).toBe(200);
    const freeData = (await freeRes.json()) as { active: boolean; tier: string };
    expect(freeData.active).toBe(false);
    expect(freeData.tier).toBe('free');
  });
});

