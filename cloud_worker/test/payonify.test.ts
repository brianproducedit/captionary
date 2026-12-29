import { afterEach, beforeAll, describe, expect, it, vi } from 'vitest';
import worker from '../src/index';
import { verifyPayonifySignature } from '../src/payonify';
import type { EntitlementRow, Env, OrderRow } from '../src/types';

class PayonifyInMemoryD1 {
  orders: OrderRow[] = [];
  entitlements: EntitlementRow[] = [];
  webhookEvents: Array<{ id: string; type: string; received_at: number }> = [];

  prepare(query: string) {
    const db = this;
    let bound: unknown[] = [];

    return {
      bind(...args: unknown[]) {
        bound = args;
        return this;
      },
      async first<T>() {
        if (query.includes('FROM webhook_events WHERE id = ?')) {
          const id = bound[0] as string;
          return (db.webhookEvents.find((e) => e.id === id) ?? null) as T | null;
        }
        if (query.includes('FROM orders') && query.includes('WHERE id = ? OR payonify_ref = ?')) {
          const [id, ref] = bound as [string, string];
          return (db.orders.find((o) => o.id === id || o.payonify_ref === ref) ?? null) as T | null;
        }
        if (query.includes('SELECT status, issued_sync_code, issued_recovery_key FROM orders WHERE id = ?')) {
          const id = bound[0] as string;
          const o = db.orders.find((x) => x.id === id);
          return (o
            ? {
                status: o.status,
                issued_sync_code: o.issued_sync_code,
                issued_recovery_key: o.issued_recovery_key ?? null,
              }
            : null) as T | null;
        }
        if (query.includes('FROM orders') && query.includes('WHERE id = ?')) {
          const id = bound[0] as string;
          return (db.orders.find((o) => o.id === id) ?? null) as T | null;
        }
        if (query.includes('WHERE sync_code_hash = ?')) {
          const hash = bound[0] as string;
          return (db.entitlements.find((e) => e.sync_code_hash === hash) ?? null) as T | null;
        }
        return null;
      },
      async run() {
        if (query.includes('INSERT INTO orders')) {
          const [id, deviceId, tier, amountCents, currency, claimTokenHash, createdAt] =
            bound as [
              string,
              string,
              'pass24h' | 'pass30d' | 'pass365d' | 'creatorPro',
              number,
              string,
              string,
              number,
            ];
          db.orders.push({
            id,
            device_id: deviceId,
            tier,
            amount_cents: amountCents,
            currency,
            payonify_ref: null,
            status: 'pending',
            issued_sync_code: null,
            issued_recovery_key: null,
            claim_token_hash: claimTokenHash,
            created_at: createdAt,
            paid_at: null,
          });
          return { meta: { changes: 1 } };
        }
        if (query.includes('UPDATE orders SET payonify_ref = ?')) {
          const [ref, id] = bound as [string, string];
          const order = db.orders.find((o) => o.id === id);
          if (order) order.payonify_ref = ref;
          return { meta: { changes: order ? 1 : 0 } };
        }
        if (query.includes('UPDATE orders SET issued_recovery_key = NULL')) {
          const [id] = bound as [string];
          const order = db.orders.find((o) => o.id === id);
          if (order) order.issued_recovery_key = null;
          return { meta: { changes: order ? 1 : 0 } };
        }
        if (query.includes("SET status = 'paid'")) {
          const [paidAt, syncCode, recoveryKey, id] = bound as [
            number,
            string,
            string,
            string,
          ];
          const order = db.orders.find((o) => o.id === id && o.status !== 'paid');
          if (order) {
            order.status = 'paid';
            order.paid_at = paidAt;
            order.issued_sync_code = syncCode;
            order.issued_recovery_key = recoveryKey;
            return { meta: { changes: 1 } };
          }
          return { meta: { changes: 0 } };
        }
        if (query.includes("UPDATE orders SET status = 'failed'")) {
          const [id] = bound as [string];
          const order = db.orders.find((o) => o.id === id);
          if (order) order.status = 'failed';
          return { meta: { changes: order ? 1 : 0 } };
        }
        if (query.includes('INSERT INTO webhook_events')) {
          const [id, type, receivedAt] = bound as [string, string, number];
          db.webhookEvents.push({ id, type, received_at: receivedAt });
          return { meta: { changes: 1 } };
        }
        if (query.includes('INSERT OR IGNORE INTO entitlements')) {
          const [id, orderId, tier, syncCodeHash, recoveryKeyHash, createdAt] =
            bound as [
              string,
              string,
              'pass24h' | 'pass30d' | 'pass365d' | 'creatorPro',
              string,
              string,
              number,
            ];
          if (!db.entitlements.some((e) => e.sync_code_hash === syncCodeHash)) {
            db.entitlements.push({
              id,
              order_id: orderId,
              device_id: null,
              tier,
              sync_code_hash: syncCodeHash,
              recovery_key_hash: recoveryKeyHash,
              expires_at: null,
              created_at: createdAt,
              activated_at: null,
              revoked: 0,
            });
          }
          return { meta: { changes: 1 } };
        }
        if (query.includes('SET device_id = ?, activated_at = ?, expires_at = ?')) {
          const [deviceId, activatedAt, expiresAt, id] = bound as [
            string,
            number,
            number | null,
            string,
          ];
          const row = db.entitlements.find((e) => e.id === id && e.device_id === null);
          if (row) {
            row.device_id = deviceId;
            row.activated_at = activatedAt;
            row.expires_at = expiresAt;
            return { meta: { changes: 1 } };
          }
          return { meta: { changes: 0 } };
        }
        return { meta: { changes: 0 } };
      },
    };
  }
}

async function signPayonifyWebhook(
  rawBody: string,
  secret: string,
  timestampNs: string,
): Promise<string> {
  const key = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const mac = await crypto.subtle.sign(
    'HMAC',
    key,
    new TextEncoder().encode(`${timestampNs}.${rawBody}`),
  );
  const v1 = Array.from(new Uint8Array(mac))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
  return `t=${timestampNs}, v1=${v1}`;
}

describe('Payonify sandbox integration', () => {
  let privateKeyBase64: string;
  const webhookSecret = 'whsec_test_secret_123456';

  beforeAll(async () => {
    const keyPair = (await crypto.subtle.generateKey(
      { name: 'Ed25519' },
      true,
      ['sign', 'verify'],
    )) as CryptoKeyPair;
    privateKeyBase64 = Buffer.from(
      (await crypto.subtle.exportKey('pkcs8', keyPair.privateKey)) as ArrayBuffer,
    ).toString('base64');
  });

  afterEach(() => {
    vi.restoreAllMocks();
  });

  function makeEnv(db: PayonifyInMemoryD1): Env {
    return {
      DB: db as unknown as D1Database,
      AI: {} as Ai,
      ENTITLEMENT_SIGNING_KEY: privateKeyBase64,
      PAYONIFY_ENV: 'sandbox',
      PAYONIFY_PUBLISHABLE_KEY: 'pk_test_123',
      PAYONIFY_SECRET_KEY: 'sk_test_456',
      PAYONIFY_WEBHOOK_SECRET: webhookSecret,
    };
  }

  it('verifies nanosecond Payonify-Signature and rejects expired or tampered payloads', async () => {
    const nowMs = 1_760_000_000_000;
    const nowNs = String(BigInt(nowMs) * 1_000_000n);
    const body = '{"id":"evt_1","type":"checkout.succeeded"}';
    const sig = await signPayonifyWebhook(body, webhookSecret, nowNs);

    expect(await verifyPayonifySignature(body, sig, webhookSecret, nowMs)).toBe(true);
    expect(await verifyPayonifySignature(`${body} `, sig, webhookSecret, nowMs)).toBe(false);

    // 10 minutes old -> outside 5-minute tolerance
    const oldNs = String(BigInt(nowMs - 600_000) * 1_000_000n);
    const oldSig = await signPayonifyWebhook(body, webhookSecret, oldNs);
    expect(await verifyPayonifySignature(body, oldSig, webhookSecret, nowMs)).toBe(false);
  });

  it('creates checkout session with Basic auth, fulfills via webhook idempotently and activates Sync Code', async () => {
    const db = new PayonifyInMemoryD1();
    const env = makeEnv(db);

    const fetchMock = vi.spyOn(globalThis, 'fetch').mockResolvedValue(
      new Response(
        JSON.stringify({
          id: 'cs_test_abc',
          url: 'https://checkout.payonify.com/c/cs_test_abc',
        }),
        { status: 200, headers: { 'Content-Type': 'application/json' } },
      ),
    );

    const createRes = await worker.fetch(
      new Request('https://api.captionary.co.zw/api/checkout/create', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Origin: 'http://localhost:5173',
        },
        body: JSON.stringify({
          tier: 'pass365d',
          deviceId: 'device-uuid-9876',
          currency: 'USD',
        }),
      }),
      env,
    );

    expect(createRes.status).toBe(200);
    const created = (await createRes.json()) as {
      ok: boolean;
      orderRef: string;
      sessionId: string;
      checkoutUrl: string;
      claimToken: string;
    };
    expect(created.sessionId).toBe('cs_test_abc');
    expect(created.checkoutUrl).toBe('https://checkout.payonify.com/c/cs_test_abc');
    expect(fetchMock).toHaveBeenCalledTimes(1);

    const [, fetchInit] = fetchMock.mock.calls[0];
    const authHeader = (fetchInit?.headers as Record<string, string>).Authorization;
    expect(authHeader).toBe(`Basic ${btoa('pk_test_123:sk_test_456')}`);
    expect(db.orders[0]?.currency).toBe('USD');
    const checkoutRequest = JSON.parse(String(fetchInit?.body)) as {
      currency: string;
      success_url: string;
      cancel_url: string;
    };
    expect(checkoutRequest).toMatchObject({
      currency: 'usd',
    });
    expect(new URL(checkoutRequest.success_url).origin).toBe('http://localhost:5173');
    expect(new URL(checkoutRequest.cancel_url).origin).toBe('http://localhost:5173');

    // Simulate Payonify webhook
    const webhookPayload = JSON.stringify({
      id: 'evt_checkout_1',
      type: 'checkout.succeeded',
      data: {
        object: {
          id: 'cs_test_abc',
          status: 'succeeded',
          paid: true,
          metadata: { order_id: created.orderRef },
        },
      },
    });
    const nowNs = String(BigInt(Date.now()) * 1_000_000n);
    const sig = await signPayonifyWebhook(webhookPayload, webhookSecret, nowNs);

    const whRes = await worker.fetch(
      new Request('https://api.captionary.co.zw/api/webhooks/payonify', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Payonify-Signature': sig,
        },
        body: webhookPayload,
      }),
      env,
    );
    expect(whRes.status).toBe(200);
    expect(db.entitlements.length).toBe(1);

    // Duplicate webhook delivery must be idempotent
    const dupRes = await worker.fetch(
      new Request('https://api.captionary.co.zw/api/webhooks/payonify', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Payonify-Signature': sig,
        },
        body: webhookPayload,
      }),
      env,
    );
    expect(dupRes.status).toBe(200);
    expect(db.entitlements.length).toBe(1);

    // Status endpoint returns the issued Sync Code + Recovery Key with claimToken
    const statusRes = await worker.fetch(
      new Request(
        `https://api.captionary.co.zw/api/checkout/status?ref=${encodeURIComponent(created.orderRef)}&claim=${encodeURIComponent(created.claimToken)}`,
      ),
      env,
    );
    expect(statusRes.status).toBe(200);
    const statusData = (await statusRes.json()) as {
      status: string;
      syncCode: string;
      recoveryKey: string;
    };
    expect(statusData.status).toBe('paid');
    expect(statusData.syncCode).toMatch(/^CAP-/);
    expect(statusData.recoveryKey).toMatch(/^CAP-REC-/);

    // Activate Sync Code on Flutter device
    const actRes = await worker.fetch(
      new Request('https://api.captionary.co.zw/api/entitlements/activate', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          syncCode: statusData.syncCode,
          deviceId: 'device-uuid-9876',
        }),
      }),
      env,
    );
    expect(actRes.status).toBe(200);
    const actData = (await actRes.json()) as {
      ok: boolean;
      entitlement: { tier: string };
      token: string;
    };
    expect(actData.entitlement.tier).toBe('pass365d');
    expect(actData.token.split('.').length).toBe(2);
  });

  it('rejects non-USD checkout requests without creating an order', async () => {
    const db = new PayonifyInMemoryD1();
    const env = makeEnv(db);
    const fetchMock = vi.spyOn(globalThis, 'fetch');

    const response = await worker.fetch(
      new Request('https://api.captionary.co.zw/api/checkout/create', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          tier: 'pass30d',
          deviceId: 'device-uuid-9876',
          currency: 'ZWG',
        }),
      }),
      env,
    );

    expect(response.status).toBe(400);
    expect(await response.json()).toMatchObject({
      ok: false,
      code: 'UNSUPPORTED_CURRENCY',
    });
    expect(db.orders).toHaveLength(0);
    expect(fetchMock).not.toHaveBeenCalled();
  });
});

