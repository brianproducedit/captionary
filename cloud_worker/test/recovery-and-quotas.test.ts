import { beforeAll, describe, expect, it } from 'vitest';
import worker from '../src/index';
import { hashSecretToken, hashSyncCode, signEntitlementToken } from '../src/crypto';
import type { EntitlementRow, Env, OrderRow } from '../src/types';

class RecoveryD1 {
  orders: OrderRow[] = [];
  entitlements: EntitlementRow[] = [];

  prepare(query: string) {
    const db = this;
    let bound: unknown[] = [];
    return {
      bind(...args: unknown[]) {
        bound = args;
        return this;
      },
      async first<T>() {
        if (query.includes('FROM orders') && query.includes('WHERE id = ?')) {
          const id = bound[0] as string;
          return (db.orders.find((o) => o.id === id) ?? null) as T | null;
        }
        if (query.includes('WHERE sync_code_hash = ?')) {
          const hash = bound[0] as string;
          return (db.entitlements.find((e) => e.sync_code_hash === hash) ?? null) as T | null;
        }
        if (query.includes('WHERE recovery_key_hash = ?')) {
          const hash = bound[0] as string;
          return (db.entitlements.find((e) => e.recovery_key_hash === hash) ?? null) as T | null;
        }
        if (query.includes('FROM entitlements WHERE id = ?')) {
          const id = bound[0] as string;
          return (db.entitlements.find((e) => e.id === id) ?? null) as T | null;
        }
        return null;
      },
      async run() {
        if (query.includes('UPDATE orders SET issued_recovery_key = NULL')) {
          const id = bound[0] as string;
          const o = db.orders.find((x) => x.id === id);
          if (o) o.issued_recovery_key = null;
          return { meta: { changes: 1 } };
        }
        if (query.includes('WHERE id = ? AND recovery_key_hash = ?')) {
          const [newDev, now, exp, newHash, id, oldHash] = bound as [
            string,
            number,
            number | null,
            string,
            string,
            string,
          ];
          const row = db.entitlements.find(
            (e) => e.id === id && e.recovery_key_hash === oldHash && e.revoked === 0,
          );
          if (row) {
            row.device_id = newDev;
            row.activated_at = row.activated_at ?? now;
            row.expires_at = exp;
            row.recovery_key_hash = newHash;
            return { meta: { changes: 1 } };
          }
          return { meta: { changes: 0 } };
        }
        return { meta: { changes: 0 } };
      },
    };
  }
}

describe('recovery keys, claim token protection, and kill switch', () => {
  let privateKeyBase64: string;

  beforeAll(async () => {
    const kp = (await crypto.subtle.generateKey({ name: 'Ed25519' }, true, [
      'sign',
      'verify',
    ])) as CryptoKeyPair;
    privateKeyBase64 = Buffer.from(
      (await crypto.subtle.exportKey('pkcs8', kp.privateKey)) as ArrayBuffer,
    ).toString('base64');
  });

  function makeEnv(db: RecoveryD1, overrides: Partial<Env> = {}): Env {
    return {
      DB: db as unknown as D1Database,
      AI: {} as Ai,
      ENTITLEMENT_SIGNING_KEY: privateKeyBase64,
      ...overrides,
    };
  }

  it('hides syncCode & recoveryKey without matching claimToken and clears recoveryKey after claim', async () => {
    const db = new RecoveryD1();
    const claimToken = 'secret-claim-token-123';
    db.orders.push({
      id: 'ord_claim_1',
      device_id: 'dev_11111111',
      tier: 'pass30d',
      amount_cents: 399,
      currency: 'USD',
      payonify_ref: 'cs_1',
      status: 'paid',
      issued_sync_code: 'CAP-AAAA-BBBB',
      issued_recovery_key: 'CAP-REC-1111-2222-3333-4444',
      claim_token_hash: await hashSecretToken(claimToken),
      created_at: Date.now(),
      paid_at: Date.now(),
    });

    const unauthRes = await worker.fetch(
      new Request('https://api.captionary.co.zw/api/checkout/status?ref=ord_claim_1'),
      makeEnv(db),
    );
    const unauthBody = (await unauthRes.json()) as {
      status: string;
      syncCode?: string;
      recoveryKey?: string;
    };
    expect(unauthBody.status).toBe('paid');
    expect(unauthBody.syncCode).toBeUndefined();
    expect(unauthBody.recoveryKey).toBeUndefined();

    const authRes = await worker.fetch(
      new Request(
        `https://api.captionary.co.zw/api/checkout/status?ref=ord_claim_1&claim=${claimToken}`,
      ),
      makeEnv(db),
    );
    const authBody = (await authRes.json()) as {
      syncCode?: string;
      recoveryKey?: string;
    };
    expect(authBody.syncCode).toBe('CAP-AAAA-BBBB');
    expect(authBody.recoveryKey).toBe('CAP-REC-1111-2222-3333-4444');
    expect(db.orders[0].issued_recovery_key).toBeNull();
  });

  it('recovers license onto new device, rotates recovery key, and blocks old device on /api/transcribe', async () => {
    const db = new RecoveryD1();
    const initialRecKey = 'CAP-REC-AAAA-BBBB-CCCC-DDDD';
    db.entitlements.push({
      id: 'ent_rec_1',
      order_id: 'ord_1',
      device_id: 'old-device-1111',
      tier: 'pass365d',
      sync_code_hash: await hashSyncCode('CAP-XXXX-YYYY'),
      recovery_key_hash: await hashSecretToken(initialRecKey),
      expires_at: Date.now() + 86400000,
      created_at: Date.now(),
      activated_at: Date.now(),
      revoked: 0,
    });

    const oldToken = await signEntitlementToken(
      {
        v: 1,
        entitlementId: 'ent_rec_1',
        deviceId: 'old-device-1111',
        tier: 'pass365d',
        issuedAt: Date.now(),
        expiresAt: Date.now() + 86400000,
      },
      privateKeyBase64,
    );

    const recoverRes = await worker.fetch(
      new Request('https://api.captionary.co.zw/api/entitlements/recover', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          recoveryKey: initialRecKey,
          deviceId: 'new-device-2222',
        }),
      }),
      makeEnv(db),
    );
    expect(recoverRes.status).toBe(200);
    const recoverBody = (await recoverRes.json()) as {
      ok: boolean;
      newRecoveryKey: string;
      entitlement: { deviceId: string; tier: string };
    };
    expect(recoverBody.ok).toBe(true);
    expect(recoverBody.entitlement.deviceId).toBe('new-device-2222');
    expect(recoverBody.newRecoveryKey).toMatch(/^CAP-REC-/);
    expect(recoverBody.newRecoveryKey).not.toBe(initialRecKey);

    // Old device token is now rejected with 403 DEVICE_TRANSFERRED
    const transcribeRes = await worker.fetch(
      new Request('https://api.captionary.co.zw/api/transcribe', {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${oldToken}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ audioBase64: btoa('fake') }),
      }),
      makeEnv(db),
    );
    expect(transcribeRes.status).toBe(403);
  });

  it('respects CLOUD_AI_ENABLED=false kill switch with 503', async () => {
    const db = new RecoveryD1();
    const token = await signEntitlementToken(
      {
        v: 1,
        entitlementId: 'ent_ks',
        deviceId: 'dev-kill-1111',
        tier: 'pass30d',
        issuedAt: Date.now(),
        expiresAt: Date.now() + 86400000,
      },
      privateKeyBase64,
    );
    const res = await worker.fetch(
      new Request('https://api.captionary.co.zw/api/transcribe', {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${token}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ audioBase64: btoa('fake') }),
      }),
      makeEnv(db, { CLOUD_AI_ENABLED: 'false' }),
    );
    expect(res.status).toBe(503);
  });
});

