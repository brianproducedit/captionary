import { errorResponse, jsonResponse } from './cors';
import { generateSyncCode, hashSyncCode } from './crypto';
import type { Env, OrderRow, ProTier } from './types';

const PAYONIFY_API_BASE = 'https://api.payonify.com/v1';
const WEBHOOK_TOLERANCE_SECONDS = 300; // 5 minutes per Payonify docs
const PASS_24H_MS = 24 * 60 * 60 * 1000;

const TIER_CATALOG: Record<
  ProTier,
  { unitAmountCents: number; name: string }
> = {
  pass24h: {
    unitAmountCents: 99,
    name: 'Captionary 24-Hour Pass',
  },
  creatorPro: {
    unitAmountCents: 799,
    name: 'Captionary Creator Pro (Lifetime)',
  },
};

function isValidTier(tier: unknown): tier is ProTier {
  return tier === 'pass24h' || tier === 'creatorPro';
}

function isValidDeviceId(deviceId: unknown): deviceId is string {
  return (
    typeof deviceId === 'string' &&
    deviceId.trim().length >= 8 &&
    deviceId.trim().length <= 128
  );
}

function buildBasicAuthHeader(publishableKey: string, secretKey: string): string {
  return `Basic ${btoa(`${publishableKey}:${secretKey}`)}`;
}

function constantTimeEqualHex(a: string, b: string): boolean {
  const normA = a.trim().toLowerCase();
  const normB = b.trim().toLowerCase();
  if (normA.length === 0 || normA.length !== normB.length) return false;
  let diff = 0;
  for (let i = 0; i < normA.length; i++) {
    diff |= normA.charCodeAt(i) ^ normB.charCodeAt(i);
  }
  return diff === 0;
}

/**
 * Verifies Payonify's `Payonify-Signature: t=<nanoseconds>, v1=<hmac_sha256_hex>` header.
 */
export async function verifyPayonifySignature(
  rawBody: string,
  signatureHeader: string | null,
  webhookSecret: string,
  nowMs = Date.now(),
): Promise<boolean> {
  if (!signatureHeader || !webhookSecret) return false;

  const parts = new Map<string, string>();
  for (const segment of signatureHeader.split(',')) {
    const eq = segment.indexOf('=');
    if (eq <= 0) continue;
    const k = segment.slice(0, eq).trim();
    const v = segment.slice(eq + 1).trim();
    if (k && v) parts.set(k, v);
  }

  const timestampStr = parts.get('t');
  const receivedV1 = parts.get('v1');
  if (!timestampStr || !receivedV1) return false;

  // Payonify sends `t` in nanoseconds; convert to seconds for tolerance check.
  const timestampNs = Number(timestampStr);
  if (!Number.isFinite(timestampNs) || timestampNs <= 0) return false;
  const timestampSec = Math.floor(timestampNs / 1e9);
  const nowSec = Math.floor(nowMs / 1000);
  if (Math.abs(nowSec - timestampSec) > WEBHOOK_TOLERANCE_SECONDS) {
    return false;
  }

  const signedPayload = `${timestampStr}.${rawBody}`;
  const key = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(webhookSecret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const mac = await crypto.subtle.sign(
    'HMAC',
    key,
    new TextEncoder().encode(signedPayload),
  );
  const expectedHex = Array.from(new Uint8Array(mac))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');

  return constantTimeEqualHex(expectedHex, receivedV1);
}

async function fulfillPaidOrder(
  db: D1Database,
  order: OrderRow,
  now: number,
): Promise<string> {
  if (order.status === 'paid' && order.issued_sync_code) {
    return order.issued_sync_code;
  }

  const syncCode = generateSyncCode();
  const syncCodeHash = await hashSyncCode(syncCode);
  const entitlementId = `ent_${crypto.randomUUID()}`;
  const expiresAt = order.tier === 'pass24h' ? now + PASS_24H_MS : null;

  await db
    .prepare(
      `UPDATE orders
       SET status = 'paid', paid_at = ?, issued_sync_code = ?
       WHERE id = ? AND status != 'paid'`,
    )
    .bind(now, syncCode, order.id)
    .run();

  // Re-read in case a concurrent webhook/poll fulfilled first
  const refreshed = await db
    .prepare(`SELECT status, issued_sync_code FROM orders WHERE id = ? LIMIT 1`)
    .bind(order.id)
    .first<{ status: string; issued_sync_code: string | null }>();

  if (refreshed?.status === 'paid' && refreshed.issued_sync_code !== syncCode) {
    return refreshed.issued_sync_code ?? syncCode;
  }

  await db
    .prepare(
      `INSERT OR IGNORE INTO entitlements
       (id, order_id, device_id, tier, sync_code_hash, expires_at, created_at, activated_at, revoked)
       VALUES (?, ?, NULL, ?, ?, ?, ?, NULL, 0)`,
    )
    .bind(
      entitlementId,
      order.id,
      order.tier,
      syncCodeHash,
      expiresAt,
      now,
    )
    .run();

  return syncCode;
}

export async function handleCreateCheckout(
  request: Request,
  env: Env,
): Promise<Response> {
  let body: { tier?: unknown; deviceId?: unknown; currency?: unknown };
  try {
    body = (await request.json()) as {
      tier?: unknown;
      deviceId?: unknown;
      currency?: unknown;
    };
  } catch {
    return errorResponse(request, 'Invalid JSON body.', 400, 'INVALID_JSON');
  }

  if (!isValidTier(body.tier)) {
    return errorResponse(
      request,
      'Invalid tier. Must be "pass24h" or "creatorPro".',
      400,
      'INVALID_TIER',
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

  const pubKey = env.PAYONIFY_PUBLISHABLE_KEY;
  const secKey = env.PAYONIFY_SECRET_KEY;
  if (!pubKey || !secKey) {
    return errorResponse(
      request,
      'Payonify credentials are not configured on the server.',
      500,
      'PAYONIFY_NOT_CONFIGURED',
    );
  }

  const tier = body.tier;
  const deviceId = body.deviceId.trim();
  const currency =
    typeof body.currency === 'string' && body.currency.trim().toLowerCase() === 'zwg'
      ? 'zwg'
      : 'usd';
  const catalogItem = TIER_CATALOG[tier];
  const orderId = `ord_${crypto.randomUUID()}`;
  const now = Date.now();

  await env.DB.prepare(
    `INSERT INTO orders (id, device_id, tier, amount_cents, currency, payonify_ref, status, created_at, paid_at)
     VALUES (?, ?, ?, ?, ?, NULL, 'pending', ?, NULL)`,
  )
    .bind(orderId, deviceId, tier, catalogItem.unitAmountCents, currency.toUpperCase(), now)
    .run();

  const successUrl = `https://captionary.co.zw/payment-confirmation?ref=${encodeURIComponent(orderId)}&session_id={CHECKOUT_SESSION_ID}`;
  const cancelUrl = `https://captionary.co.zw/upgrade?cancelled=1`;

  let payonifyRes: Response;
  try {
    payonifyRes = await fetch(`${PAYONIFY_API_BASE}/checkout/sessions`, {
      method: 'POST',
      headers: {
        Authorization: buildBasicAuthHeader(pubKey, secKey),
        'Content-Type': 'application/json',
        Accept: 'application/json',
      },
      body: JSON.stringify({
        line_items: [
          {
            unit_amount: catalogItem.unitAmountCents,
            name: catalogItem.name,
            quantity: 1,
          },
        ],
        mode: 'payment',
        currency,
        success_url: successUrl,
        cancel_url: cancelUrl,
        metadata: {
          order_id: orderId,
          device_id: deviceId,
          tier,
        },
      }),
    });
  } catch (err) {
    console.error('Payonify checkout fetch error:', err);
    return errorResponse(
      request,
      'Failed to reach Payonify checkout service.',
      502,
      'PAYONIFY_UNREACHABLE',
    );
  }

  if (!payonifyRes.ok) {
    const errText = await payonifyRes.text().catch(() => '');
    console.error('Payonify checkout error:', payonifyRes.status, errText);
    await env.DB.prepare(`UPDATE orders SET status = 'failed' WHERE id = ?`)
      .bind(orderId)
      .run();
    return errorResponse(
      request,
      'Could not create Payonify checkout session.',
      502,
      'PAYONIFY_ERROR',
    );
  }

  const session = (await payonifyRes.json()) as {
    id?: string;
    url?: string;
  };
  if (!session.id || !session.url) {
    return errorResponse(
      request,
      'Invalid response from Payonify checkout.',
      502,
      'PAYONIFY_INVALID_RESPONSE',
    );
  }

  await env.DB.prepare(`UPDATE orders SET payonify_ref = ? WHERE id = ?`)
    .bind(session.id, orderId)
    .run();

  return jsonResponse(request, {
    ok: true,
    orderRef: orderId,
    sessionId: session.id,
    checkoutUrl: session.url,
  });
}

interface PayonifyWebhookEvent {
  id?: string;
  type?: string;
  data?: {
    object?: {
      id?: string;
      status?: string;
      payment_status?: string;
      paid?: boolean;
      metadata?: {
        order_id?: string;
      } | null;
    };
  };
}

export async function handlePayonifyWebhook(
  request: Request,
  env: Env,
): Promise<Response> {
  const webhookSecret = env.PAYONIFY_WEBHOOK_SECRET;
  if (!webhookSecret) {
    return errorResponse(
      request,
      'Webhook secret not configured.',
      500,
      'SERVER_CONFIG_ERROR',
    );
  }

  const rawBody = await request.text();
  const sigHeader = request.headers.get('Payonify-Signature');
  const valid = await verifyPayonifySignature(rawBody, sigHeader, webhookSecret);
  if (!valid) {
    return errorResponse(
      request,
      'Invalid webhook signature.',
      401,
      'INVALID_SIGNATURE',
    );
  }

  let event: PayonifyWebhookEvent;
  try {
    event = JSON.parse(rawBody) as PayonifyWebhookEvent;
  } catch {
    return errorResponse(request, 'Invalid JSON payload.', 400, 'INVALID_JSON');
  }

  if (!event.id || !event.type) {
    return errorResponse(request, 'Missing event id or type.', 400, 'INVALID_EVENT');
  }

  // Idempotency guard
  const existingEvent = await env.DB.prepare(
    `SELECT id FROM webhook_events WHERE id = ? LIMIT 1`,
  )
    .bind(event.id)
    .first<{ id: string }>();

  if (existingEvent) {
    return jsonResponse(request, { ok: true, duplicate: true });
  }

  const now = Date.now();
  await env.DB.prepare(
    `INSERT INTO webhook_events (id, type, received_at) VALUES (?, ?, ?)`,
  )
    .bind(event.id, event.type, now)
    .run();

  const sessionObj = event.data?.object;
  const sessionId = sessionObj?.id;
  const metaOrderId = sessionObj?.metadata?.order_id;

  if (event.type === 'checkout.succeeded' || event.type === 'checkout.failed') {
    const order = await env.DB.prepare(
      `SELECT id, device_id, tier, amount_cents, currency, payonify_ref, status, issued_sync_code, created_at, paid_at
       FROM orders
       WHERE id = ? OR payonify_ref = ?
       LIMIT 1`,
    )
      .bind(metaOrderId ?? '', sessionId ?? '')
      .first<OrderRow>();

    if (order) {
      if (event.type === 'checkout.succeeded') {
        await fulfillPaidOrder(env.DB, order, now);
      } else if (order.status === 'pending') {
        await env.DB.prepare(`UPDATE orders SET status = 'failed' WHERE id = ?`)
          .bind(order.id)
          .run();
      }
    }
  }

  return jsonResponse(request, { ok: true });
}

export async function handleCheckoutStatus(
  request: Request,
  env: Env,
): Promise<Response> {
  const url = new URL(request.url);
  const orderRef = url.searchParams.get('ref')?.trim();
  if (!orderRef) {
    return errorResponse(request, 'Missing ref query parameter.', 400, 'MISSING_REF');
  }

  let order = await env.DB.prepare(
    `SELECT id, device_id, tier, amount_cents, currency, payonify_ref, status, issued_sync_code, created_at, paid_at
     FROM orders
     WHERE id = ?
     LIMIT 1`,
  )
    .bind(orderRef)
    .first<OrderRow>();

  if (!order) {
    return errorResponse(request, 'Order not found.', 404, 'ORDER_NOT_FOUND');
  }

  // If webhook hasn't arrived yet, fall back to Payonify session status API.
  if (
    order.status === 'pending' &&
    order.payonify_ref &&
    env.PAYONIFY_PUBLISHABLE_KEY &&
    env.PAYONIFY_SECRET_KEY
  ) {
    try {
      const res = await fetch(
        `${PAYONIFY_API_BASE}/checkout/sessions/${encodeURIComponent(order.payonify_ref)}`,
        {
          headers: {
            Authorization: buildBasicAuthHeader(
              env.PAYONIFY_PUBLISHABLE_KEY,
              env.PAYONIFY_SECRET_KEY,
            ),
            Accept: 'application/json',
          },
        },
      );
      if (res.ok) {
        const session = (await res.json()) as {
          payment_status?: string;
          status?: string;
          paid?: boolean;
        };
        const isPaid =
          session.paid === true ||
          session.payment_status === 'succeeded' ||
          session.status === 'succeeded';
        const isFailed =
          session.payment_status === 'failed' || session.status === 'failed';

        if (isPaid) {
          const syncCode = await fulfillPaidOrder(env.DB, order, Date.now());
          order = {
            ...order,
            status: 'paid',
            issued_sync_code: syncCode,
          };
        } else if (isFailed) {
          await env.DB.prepare(`UPDATE orders SET status = 'failed' WHERE id = ?`)
            .bind(order.id)
            .run();
          order = { ...order, status: 'failed' };
        }
      }
    } catch (err) {
      console.warn('Payonify session fallback check failed:', err);
    }
  }

  return jsonResponse(request, {
    ok: true,
    orderRef: order.id,
    status: order.status,
    tier: order.tier,
    ...(order.status === 'paid' && order.issued_sync_code
      ? { syncCode: order.issued_sync_code }
      : {}),
  });
}

