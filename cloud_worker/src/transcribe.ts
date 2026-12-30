import { errorResponse, jsonResponse } from './cors';
import { toBase64Url, verifyEntitlementToken } from './crypto';
import type { EntitlementRow, Env, ProTier } from './types';

const WHISPER_CLOUD_MODEL = '@cf/openai/whisper-large-v3-turbo' as const;
const MAX_AUDIO_BYTES = 20 * 1024 * 1024; // 20 MB (safely under 25 MB Workers AI limit)
const DEFAULT_GLOBAL_DAILY_MAX_AUDIO_SECONDS = 12000; // 200 min/day account-wide circuit breaker

const TIER_QUOTAS: Record<
  ProTier,
  { dailySeconds: number; monthlySeconds: number; dailyRequests: number }
> = {
  pass24h: {
    dailySeconds: 90 * 60,
    monthlySeconds: 90 * 60,
    dailyRequests: 60,
  },
  pass30d: {
    dailySeconds: 45 * 60,
    monthlySeconds: 300 * 60,
    dailyRequests: 90,
  },
  pass365d: {
    dailySeconds: 60 * 60,
    monthlySeconds: 600 * 60,
    dailyRequests: 120,
  },
  creatorPro: {
    dailySeconds: 60 * 60,
    monthlySeconds: 600 * 60,
    dailyRequests: 120,
  },
};

export interface TranscribedSegment {
  startMs: number;
  endMs: number;
  text: string;
}

interface UsageRow {
  audio_seconds: number;
  reserved_seconds: number;
  requests_count: number;
}

interface WhisperAiSegment {
  start?: number;
  end?: number;
  text?: string;
}

interface WhisperAiResponse {
  text?: string;
  vtt?: string;
  segments?: WhisperAiSegment[];
  transcription_info?: {
    language?: string;
    duration?: number;
  };
}

/**
 * Derives an SPKI base64url public key from a PKCS8 Ed25519 private key
 * when ENTITLEMENT_PUBLIC_KEY is not explicitly provided.
 */
async function resolvePublicKey(env: Env): Promise<string> {
  if (env.ENTITLEMENT_PUBLIC_KEY && env.ENTITLEMENT_PUBLIC_KEY.trim().length > 0) {
    return env.ENTITLEMENT_PUBLIC_KEY.trim();
  }
  const clean = env.ENTITLEMENT_SIGNING_KEY
    .replace(/-----BEGIN [A-Z0-9 ]+-----/g, '')
    .replace(/-----END [A-Z0-9 ]+-----/g, '')
    .replace(/\s+/g, '');
  const normalized = clean.replace(/-/g, '+').replace(/_/g, '/');
  const padded = normalized + '='.repeat((4 - (normalized.length % 4)) % 4);
  const bin = atob(padded);
  const pkcs8Bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) pkcs8Bytes[i] = bin.charCodeAt(i);

  const privateKey = await crypto.subtle.importKey(
    'pkcs8',
    pkcs8Bytes,
    { name: 'Ed25519' },
    true,
    ['sign'],
  );
  const jwk = (await crypto.subtle.exportKey('jwk', privateKey)) as JsonWebKey;
  if (!jwk.x) {
    throw new Error('Could not derive Ed25519 public key from signing key.');
  }
  const pubKey = await crypto.subtle.importKey(
    'jwk',
    { kty: 'OKP', crv: 'Ed25519', x: jwk.x },
    { name: 'Ed25519' },
    true,
    ['verify'],
  );
  const spki = new Uint8Array(
    (await crypto.subtle.exportKey('spki', pubKey)) as ArrayBuffer,
  );
  return toBase64Url(spki);
}

function uint8ArrayToBase64(bytes: Uint8Array): string {
  const chunkSize = 0x8000;
  const parts: string[] = [];
  for (let i = 0; i < bytes.length; i += chunkSize) {
    const slice = bytes.subarray(i, i + chunkSize);
    parts.push(String.fromCharCode(...slice));
  }
  return btoa(parts.join(''));
}

function base64ToUint8Array(base64: string): Uint8Array {
  const clean = base64.replace(/^data:[^;]+;base64,/, '').trim();
  const bin = atob(clean);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) {
    bytes[i] = bin.charCodeAt(i);
  }
  return bytes;
}

export function normalizeWhisperSegments(
  aiResult: WhisperAiResponse,
): TranscribedSegment[] {
  if (Array.isArray(aiResult.segments) && aiResult.segments.length > 0) {
    const out: TranscribedSegment[] = [];
    for (const seg of aiResult.segments) {
      const text = (seg.text ?? '').trim();
      if (!text) continue;
      const startMs = Math.max(0, Math.round((seg.start ?? 0) * 1000));
      const endMs = Math.max(startMs + 100, Math.round((seg.end ?? 0) * 1000));
      out.push({ startMs, endMs, text });
    }
    if (out.length > 0) return out;
  }

  const fallbackText = (aiResult.text ?? '').trim();
  if (fallbackText.length > 0) {
    const durationMs = Math.max(
      1000,
      Math.round((aiResult.transcription_info?.duration ?? 5) * 1000),
    );
    return [{ startMs: 0, endMs: durationMs, text: fallbackText }];
  }

  return [];
}

export async function handleCloudTranscribe(
  request: Request,
  env: Env,
): Promise<Response> {
  if (!env.ENTITLEMENT_SIGNING_KEY) {
    return errorResponse(
      request,
      'Server signing key is not configured.',
      500,
      'SERVER_CONFIG_ERROR',
    );
  }

  const authHeader = request.headers.get('Authorization') ?? '';
  const bearerMatch = authHeader.match(/^Bearer\s+(.+)$/i);
  if (!bearerMatch) {
    return errorResponse(
      request,
      'Pro subscription token required for Cloud AI transcription.',
      401,
      'UNAUTHORIZED',
    );
  }

  const token = bearerMatch[1].trim();
  const publicKey = await resolvePublicKey(env);
  const payload = await verifyEntitlementToken(token, publicKey);
  if (!payload) {
    return errorResponse(
      request,
      'Invalid Pro entitlement token.',
      401,
      'INVALID_TOKEN',
    );
  }

  const now = Date.now();
  if (env.CLOUD_AI_ENABLED === 'false') {
    return errorResponse(
      request,
      'Cloud AI is temporarily paused. Please use on-device Whisper.',
      503,
      'CLOUD_AI_DISABLED',
    );
  }

  if (payload.expiresAt !== null && payload.expiresAt <= now) {
    return errorResponse(
      request,
      'Your Pro pass has expired. Renew to continue using Cloud AI.',
      403,
      'ENTITLEMENT_EXPIRED',
    );
  }

  // Verify against D1 that entitlement is active, unrevoked and still bound to this deviceId.
  const entRow = await env.DB.prepare(
    `SELECT id, device_id, tier, revoked, expires_at FROM entitlements WHERE id = ? LIMIT 1`,
  )
    .bind(payload.entitlementId)
    .first<Pick<EntitlementRow, 'id' | 'device_id' | 'tier' | 'revoked' | 'expires_at'>>();

  if (!entRow || entRow.revoked === 1) {
    return errorResponse(
      request,
      'This Pro entitlement is no longer active.',
      403,
      'ENTITLEMENT_REVOKED',
    );
  }
  if (entRow.device_id !== payload.deviceId) {
    return errorResponse(
      request,
      'This license was transferred to another device.',
      403,
      'DEVICE_TRANSFERRED',
    );
  }
  if (entRow.expires_at !== null && entRow.expires_at <= now) {
    return errorResponse(
      request,
      'Your Pro pass has expired.',
      403,
      'ENTITLEMENT_EXPIRED',
    );
  }

  const dayUtc = new Date(now).toISOString().slice(0, 10);
  const monthUtc = dayUtc.slice(0, 7);
  const quota = TIER_QUOTAS[entRow.tier];
  const globalDailyCap = Math.max(
    60,
    Number(env.GLOBAL_DAILY_MAX_AUDIO_SECONDS) || DEFAULT_GLOBAL_DAILY_MAX_AUDIO_SECONDS,
  );

  // Parse audio payload (multipart/form-data or JSON)
  const contentType = (request.headers.get('Content-Type') ?? '').toLowerCase();
  let audioBytes: Uint8Array | null = null;
  let language = 'auto';
  let task: 'transcribe' | 'translate' = 'transcribe';
  let reportedDurationSec = 0;

  if (contentType.includes('multipart/form-data')) {
    let form: FormData;
    try {
      form = await request.formData();
    } catch {
      return errorResponse(request, 'Invalid multipart form data.', 400, 'INVALID_FORM');
    }
    const audioEntry = form.get('audio');
    if (
      audioEntry === null ||
      typeof audioEntry === 'string' ||
      typeof (audioEntry as Blob).arrayBuffer !== 'function'
    ) {
      return errorResponse(request, 'Missing "audio" file field.', 400, 'MISSING_AUDIO');
    }
    const audioFile = audioEntry as Blob;
    if (audioFile.size <= 0) {
      return errorResponse(request, 'Audio file is empty.', 400, 'EMPTY_AUDIO');
    }
    if (audioFile.size > MAX_AUDIO_BYTES) {
      return errorResponse(
        request,
        'Audio chunk exceeds 20 MB limit. Split into smaller chunks.',
        413,
        'PAYLOAD_TOO_LARGE',
      );
    }
    audioBytes = new Uint8Array(await audioFile.arrayBuffer());
    const langVal = form.get('language');
    if (typeof langVal === 'string' && langVal.trim()) {
      language = langVal.trim();
    }
    if (form.get('task') === 'translate') {
      task = 'translate';
    }
    const durVal = form.get('durationSec');
    if (typeof durVal === 'string') {
      reportedDurationSec = Math.max(0, Math.round(Number(durVal) || 0));
    }
  } else {
    let jsonBody: {
      audioBase64?: unknown;
      language?: unknown;
      task?: unknown;
      durationSec?: unknown;
    };
    try {
      jsonBody = (await request.json()) as {
        audioBase64?: unknown;
        language?: unknown;
        task?: unknown;
        durationSec?: unknown;
      };
    } catch {
      return errorResponse(request, 'Invalid JSON body.', 400, 'INVALID_JSON');
    }
    if (typeof jsonBody.audioBase64 !== 'string' || !jsonBody.audioBase64.trim()) {
      return errorResponse(request, 'Missing "audioBase64" field.', 400, 'MISSING_AUDIO');
    }
    try {
      audioBytes = base64ToUint8Array(jsonBody.audioBase64);
    } catch {
      return errorResponse(request, 'Invalid base64 audio data.', 400, 'INVALID_AUDIO');
    }
    if (audioBytes.byteLength === 0) {
      return errorResponse(request, 'Audio payload is empty.', 400, 'EMPTY_AUDIO');
    }
    if (audioBytes.byteLength > MAX_AUDIO_BYTES) {
      return errorResponse(
        request,
        'Audio chunk exceeds 20 MB limit.',
        413,
        'PAYLOAD_TOO_LARGE',
      );
    }
    if (typeof jsonBody.language === 'string' && jsonBody.language.trim()) {
      language = jsonBody.language.trim();
    }
    if (jsonBody.task === 'translate') {
      task = 'translate';
    }
    if (typeof jsonBody.durationSec === 'number' && Number.isFinite(jsonBody.durationSec)) {
      reportedDurationSec = Math.max(0, Math.round(jsonBody.durationSec));
    }
  }

  // Conservative server-side reservation before inference (never trust client duration alone).
  const conservativeMinSec = Math.ceil(audioBytes.byteLength / 8000);
  const reservedSec = Math.max(reportedDurationSec, conservativeMinSec, 15);

  // Ensure rows exist, then reserve with conditional UPDATEs so concurrent
  // requests cannot both pass a read-then-write race.
  await env.DB.batch([
    env.DB.prepare(
      `INSERT OR IGNORE INTO entitlement_usage_daily (entitlement_id, day_utc, audio_seconds, reserved_seconds, requests_count)
       VALUES (?, ?, 0, 0, 0)`,
    ).bind(entRow.id, dayUtc),
    env.DB.prepare(
      `INSERT OR IGNORE INTO entitlement_usage_monthly (entitlement_id, month_utc, audio_seconds, reserved_seconds, requests_count)
       VALUES (?, ?, 0, 0, 0)`,
    ).bind(entRow.id, monthUtc),
    env.DB.prepare(
      `INSERT OR IGNORE INTO global_ai_usage (day_utc, audio_seconds, reserved_seconds, requests_count)
       VALUES (?, 0, 0, 0)`,
    ).bind(dayUtc),
  ]);

  const dailyReserve = await env.DB.prepare(
    `UPDATE entitlement_usage_daily
     SET reserved_seconds = reserved_seconds + ?, requests_count = requests_count + 1
     WHERE entitlement_id = ? AND day_utc = ?
       AND requests_count < ?
       AND audio_seconds + reserved_seconds + ? <= ?`,
  )
    .bind(
      reservedSec,
      entRow.id,
      dayUtc,
      quota.dailyRequests,
      reservedSec,
      quota.dailySeconds,
    )
    .run();

  if ((dailyReserve.meta?.changes ?? 0) < 1) {
    return errorResponse(
      request,
      'Daily Cloud AI burst limit reached. Try again after 00:00 UTC or use on-device Whisper.',
      429,
      'DAILY_QUOTA_EXCEEDED',
    );
  }

  const monthlyReserve = await env.DB.prepare(
    `UPDATE entitlement_usage_monthly
     SET reserved_seconds = reserved_seconds + ?, requests_count = requests_count + 1
     WHERE entitlement_id = ? AND month_utc = ?
       AND audio_seconds + reserved_seconds + ? <= ?`,
  )
    .bind(reservedSec, entRow.id, monthUtc, reservedSec, quota.monthlySeconds)
    .run();

  if ((monthlyReserve.meta?.changes ?? 0) < 1) {
    await env.DB.prepare(
      `UPDATE entitlement_usage_daily
       SET reserved_seconds = MAX(0, reserved_seconds - ?), requests_count = MAX(0, requests_count - 1)
       WHERE entitlement_id = ? AND day_utc = ?`,
    )
      .bind(reservedSec, entRow.id, dayUtc)
      .run();
    return errorResponse(
      request,
      'Monthly Cloud AI allowance reached. Use on-device Whisper or renew your pass.',
      429,
      'MONTHLY_QUOTA_EXCEEDED',
    );
  }

  const globalReserve = await env.DB.prepare(
    `UPDATE global_ai_usage
     SET reserved_seconds = reserved_seconds + ?, requests_count = requests_count + 1
     WHERE day_utc = ?
       AND audio_seconds + reserved_seconds + ? <= ?`,
  )
    .bind(reservedSec, dayUtc, reservedSec, globalDailyCap)
    .run();

  if ((globalReserve.meta?.changes ?? 0) < 1) {
    await env.DB.batch([
      env.DB.prepare(
        `UPDATE entitlement_usage_daily
         SET reserved_seconds = MAX(0, reserved_seconds - ?), requests_count = MAX(0, requests_count - 1)
         WHERE entitlement_id = ? AND day_utc = ?`,
      ).bind(reservedSec, entRow.id, dayUtc),
      env.DB.prepare(
        `UPDATE entitlement_usage_monthly
         SET reserved_seconds = MAX(0, reserved_seconds - ?), requests_count = MAX(0, requests_count - 1)
         WHERE entitlement_id = ? AND month_utc = ?`,
      ).bind(reservedSec, entRow.id, monthUtc),
    ]);
    return errorResponse(
      request,
      'Cloud AI daily capacity reached. Please try again later or use on-device Whisper.',
      429,
      'GLOBAL_QUOTA_EXCEEDED',
    );
  }

  // Run Workers AI Whisper Large v3 Turbo (nothing stored to R2/KV)
  let aiResult: WhisperAiResponse;
  try {
    const base64Audio = uint8ArrayToBase64(audioBytes);
    audioBytes = null; // allow GC before awaiting inference

    const input: Record<string, unknown> = {
      audio: base64Audio,
      task,
    };
    if (language && language !== 'auto') {
      input.language = language;
    }

    aiResult = (await env.AI.run(
      WHISPER_CLOUD_MODEL as keyof AiModels,
      input as never,
    )) as WhisperAiResponse;
  } catch (err) {
    await env.DB.batch([
      env.DB.prepare(
        `UPDATE entitlement_usage_daily SET reserved_seconds = MAX(0, reserved_seconds - ?) WHERE entitlement_id = ? AND day_utc = ?`,
      ).bind(reservedSec, entRow.id, dayUtc),
      env.DB.prepare(
        `UPDATE entitlement_usage_monthly SET reserved_seconds = MAX(0, reserved_seconds - ?) WHERE entitlement_id = ? AND month_utc = ?`,
      ).bind(reservedSec, entRow.id, monthUtc),
      env.DB.prepare(
        `UPDATE global_ai_usage SET reserved_seconds = MAX(0, reserved_seconds - ?) WHERE day_utc = ?`,
      ).bind(reservedSec, dayUtc),
    ]);
    const msg = err instanceof Error ? err.message : String(err);
    console.error('Workers AI transcription error:', msg);
    if (/quota|rate|neuron|429|limit/i.test(msg)) {
      return errorResponse(
        request,
        'Cloud AI daily capacity reached. Please try again later or use on-device Whisper.',
        429,
        'AI_QUOTA_EXCEEDED',
      );
    }
    return errorResponse(
      request,
      'Cloud AI transcription failed.',
      502,
      'AI_INFERENCE_ERROR',
    );
  }

  const segments = normalizeWhisperSegments(aiResult);
  const measuredDurationSec = Math.max(
    reportedDurationSec,
    Math.round(aiResult.transcription_info?.duration ?? 0),
    segments.length > 0 ? Math.ceil(segments[segments.length - 1].endMs / 1000) : 0,
  );

  await env.DB.batch([
    env.DB.prepare(
      `UPDATE entitlement_usage_daily
       SET audio_seconds = audio_seconds + ?, reserved_seconds = MAX(0, reserved_seconds - ?)
       WHERE entitlement_id = ? AND day_utc = ?`,
    ).bind(measuredDurationSec, reservedSec, entRow.id, dayUtc),
    env.DB.prepare(
      `UPDATE entitlement_usage_monthly
       SET audio_seconds = audio_seconds + ?, reserved_seconds = MAX(0, reserved_seconds - ?)
       WHERE entitlement_id = ? AND month_utc = ?`,
    ).bind(measuredDurationSec, reservedSec, entRow.id, monthUtc),
    env.DB.prepare(
      `UPDATE global_ai_usage
       SET audio_seconds = audio_seconds + ?, reserved_seconds = MAX(0, reserved_seconds - ?)
       WHERE day_utc = ?`,
    ).bind(measuredDurationSec, reservedSec, dayUtc),
  ]);

  return jsonResponse(request, {
    ok: true,
    model: WHISPER_CLOUD_MODEL,
    detectedLanguage: aiResult.transcription_info?.language ?? (language === 'auto' ? 'en' : language),
    segments,
  });
}
