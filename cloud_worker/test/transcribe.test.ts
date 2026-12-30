import { beforeAll, describe, expect, it, vi } from 'vitest';
import worker from '../src/index';
import { signEntitlementToken } from '../src/crypto';
import type { EntitlementRow, Env } from '../src/types';

class TranscribeInMemoryD1 {
  entitlements: EntitlementRow[] = [];
  dailyUsage: Array<{
    entitlement_id: string;
    day_utc: string;
    audio_seconds: number;
    reserved_seconds: number;
    requests_count: number;
  }> = [];
  monthlyUsage: Array<{
    entitlement_id: string;
    month_utc: string;
    audio_seconds: number;
    reserved_seconds: number;
    requests_count: number;
  }> = [];
  globalUsage: Array<{
    day_utc: string;
    audio_seconds: number;
    reserved_seconds: number;
    requests_count: number;
  }> = [];

  async batch(stmts: Array<{ run: () => Promise<unknown> }>) {
    const out = [];
    for (const s of stmts) {
      out.push(await s.run());
    }
    return out;
  }

  prepare(query: string) {
    const db = this;
    let bound: unknown[] = [];

    return {
      bind(...args: unknown[]) {
        bound = args;
        return this;
      },
      async first<T>() {
        if (query.includes('FROM entitlements WHERE id = ?')) {
          const id = bound[0] as string;
          return (db.entitlements.find((e) => e.id === id) ?? null) as T | null;
        }
        if (query.includes('FROM entitlement_usage_daily')) {
          const [entId, dayUtc] = bound as [string, string];
          return (db.dailyUsage.find(
            (u) => u.entitlement_id === entId && u.day_utc === dayUtc,
          ) ?? null) as T | null;
        }
        if (query.includes('FROM entitlement_usage_monthly')) {
          const [entId, monthUtc] = bound as [string, string];
          return (db.monthlyUsage.find(
            (u) => u.entitlement_id === entId && u.month_utc === monthUtc,
          ) ?? null) as T | null;
        }
        if (query.includes('FROM global_ai_usage')) {
          const [dayUtc] = bound as [string];
          return (db.globalUsage.find((u) => u.day_utc === dayUtc) ?? null) as T | null;
        }
        return null;
      },
      async run() {
        if (query.includes('INSERT OR IGNORE INTO entitlement_usage_daily')) {
          const [entId, dayUtc] = bound as [string, string];
          if (!db.dailyUsage.some((u) => u.entitlement_id === entId && u.day_utc === dayUtc)) {
            db.dailyUsage.push({
              entitlement_id: entId,
              day_utc: dayUtc,
              audio_seconds: 0,
              reserved_seconds: 0,
              requests_count: 0,
            });
          }
          return { meta: { changes: 1 } };
        }
        if (query.includes('INSERT OR IGNORE INTO entitlement_usage_monthly')) {
          const [entId, monthUtc] = bound as [string, string];
          if (!db.monthlyUsage.some((u) => u.entitlement_id === entId && u.month_utc === monthUtc)) {
            db.monthlyUsage.push({
              entitlement_id: entId,
              month_utc: monthUtc,
              audio_seconds: 0,
              reserved_seconds: 0,
              requests_count: 0,
            });
          }
          return { meta: { changes: 1 } };
        }
        if (query.includes('INSERT OR IGNORE INTO global_ai_usage')) {
          const [dayUtc] = bound as [string];
          if (!db.globalUsage.some((u) => u.day_utc === dayUtc)) {
            db.globalUsage.push({
              day_utc: dayUtc,
              audio_seconds: 0,
              reserved_seconds: 0,
              requests_count: 0,
            });
          }
          return { meta: { changes: 1 } };
        }
        if (query.includes('UPDATE entitlement_usage_daily')) {
          if (query.includes('audio_seconds + reserved_seconds + ? <=')) {
            const [resSec, entId, dayUtc, maxRequests, , maxSeconds] = bound as [
              number,
              string,
              string,
              number,
              number,
              number,
            ];
            const row = db.dailyUsage.find((u) => u.entitlement_id === entId && u.day_utc === dayUtc);
            if (
              row &&
              row.requests_count < maxRequests &&
              row.audio_seconds + row.reserved_seconds + resSec <= maxSeconds
            ) {
              row.reserved_seconds += resSec;
              row.requests_count += 1;
              return { meta: { changes: 1 } };
            }
            return { meta: { changes: 0 } };
          }
          if (query.includes('SET reserved_seconds = MAX(0, reserved_seconds - ?)')) {
            const [resSec, entId, dayUtc] = bound as [number, string, string];
            const row = db.dailyUsage.find((u) => u.entitlement_id === entId && u.day_utc === dayUtc);
            if (row) {
              row.reserved_seconds = Math.max(0, row.reserved_seconds - resSec);
              row.requests_count = Math.max(0, row.requests_count - 1);
            }
            return { meta: { changes: 1 } };
          }
          if (query.includes('SET audio_seconds = audio_seconds +')) {
            const [sec, resSec, entId, dayUtc] = bound as [number, number, string, string];
            const row = db.dailyUsage.find((u) => u.entitlement_id === entId && u.day_utc === dayUtc);
            if (row) {
              row.audio_seconds += sec;
              row.reserved_seconds = Math.max(0, row.reserved_seconds - resSec);
            }
          }
          return { meta: { changes: 1 } };
        }
        if (query.includes('UPDATE entitlement_usage_monthly')) {
          if (query.includes('audio_seconds + reserved_seconds + ? <=')) {
            const [resSec, entId, monthUtc, , maxSeconds] = bound as [
              number,
              string,
              string,
              number,
              number,
            ];
            const row = db.monthlyUsage.find(
              (u) => u.entitlement_id === entId && u.month_utc === monthUtc,
            );
            if (row && row.audio_seconds + row.reserved_seconds + resSec <= maxSeconds) {
              row.reserved_seconds += resSec;
              row.requests_count += 1;
              return { meta: { changes: 1 } };
            }
            return { meta: { changes: 0 } };
          }
          if (query.includes('SET reserved_seconds = MAX(0, reserved_seconds - ?)')) {
            const [resSec, entId, monthUtc] = bound as [number, string, string];
            const row = db.monthlyUsage.find(
              (u) => u.entitlement_id === entId && u.month_utc === monthUtc,
            );
            if (row) {
              row.reserved_seconds = Math.max(0, row.reserved_seconds - resSec);
              row.requests_count = Math.max(0, row.requests_count - 1);
            }
            return { meta: { changes: 1 } };
          }
          if (query.includes('SET audio_seconds = audio_seconds +')) {
            const [sec, resSec, entId, monthUtc] = bound as [number, number, string, string];
            const row = db.monthlyUsage.find(
              (u) => u.entitlement_id === entId && u.month_utc === monthUtc,
            );
            if (row) {
              row.audio_seconds += sec;
              row.reserved_seconds = Math.max(0, row.reserved_seconds - resSec);
            }
          }
          return { meta: { changes: 1 } };
        }
        if (query.includes('UPDATE global_ai_usage')) {
          if (query.includes('audio_seconds + reserved_seconds + ? <=')) {
            const [resSec, dayUtc, , maxSeconds] = bound as [number, string, number, number];
            const row = db.globalUsage.find((u) => u.day_utc === dayUtc);
            if (row && row.audio_seconds + row.reserved_seconds + resSec <= maxSeconds) {
              row.reserved_seconds += resSec;
              row.requests_count += 1;
              return { meta: { changes: 1 } };
            }
            return { meta: { changes: 0 } };
          }
          if (query.includes('SET reserved_seconds = MAX(0, reserved_seconds - ?)')) {
            const [resSec, dayUtc] = bound as [number, string];
            const row = db.globalUsage.find((u) => u.day_utc === dayUtc);
            if (row) {
              row.reserved_seconds = Math.max(0, row.reserved_seconds - resSec);
              row.requests_count = Math.max(0, row.requests_count - 1);
            }
            return { meta: { changes: 1 } };
          }
          if (query.includes('SET audio_seconds = audio_seconds +')) {
            const [sec, resSec, dayUtc] = bound as [number, number, string];
            const row = db.globalUsage.find((u) => u.day_utc === dayUtc);
            if (row) {
              row.audio_seconds += sec;
              row.reserved_seconds = Math.max(0, row.reserved_seconds - resSec);
            }
          }
          return { meta: { changes: 1 } };
        }
        return { meta: { changes: 0 } };
      },
    };
  }
}

describe('POST /api/transcribe (Workers AI Whisper Large v3 Turbo)', () => {
  let privateKeyBase64: string;
  let validToken: string;

  beforeAll(async () => {
    const keyPair = (await crypto.subtle.generateKey(
      { name: 'Ed25519' },
      true,
      ['sign', 'verify'],
    )) as CryptoKeyPair;
    privateKeyBase64 = Buffer.from(
      (await crypto.subtle.exportKey('pkcs8', keyPair.privateKey)) as ArrayBuffer,
    ).toString('base64');

    validToken = await signEntitlementToken(
      {
        v: 1,
        entitlementId: 'ent_pro_1',
        deviceId: 'device-pro-1111',
        tier: 'creatorPro',
        issuedAt: Date.now() - 1000,
        expiresAt: null,
      },
      privateKeyBase64,
    );
  });

  function makeEnv(
    db: TranscribeInMemoryD1,
    aiRun: ReturnType<typeof vi.fn> = vi.fn(),
  ): Env {
    return {
      DB: db as unknown as D1Database,
      AI: { run: aiRun } as unknown as Ai,
      ENTITLEMENT_SIGNING_KEY: privateKeyBase64,
    };
  }

  it('rejects missing or invalid bearer token with 401', async () => {
    const db = new TranscribeInMemoryD1();
    const res = await worker.fetch(
      new Request('https://api.captionary.co.zw/api/transcribe', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ audioBase64: 'AAAA' }),
      }),
      makeEnv(db),
    );
    expect(res.status).toBe(401);

    const badRes = await worker.fetch(
      new Request('https://api.captionary.co.zw/api/transcribe', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer invalid.token',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ audioBase64: 'AAAA' }),
      }),
      makeEnv(db),
    );
    expect(badRes.status).toBe(401);
  });

  it('rejects revoked entitlements with 403', async () => {
    const db = new TranscribeInMemoryD1();
    db.entitlements.push({
      id: 'ent_pro_1',
      order_id: null,
      device_id: 'device-pro-1111',
      tier: 'creatorPro',
      sync_code_hash: 'hash',
      expires_at: null,
      created_at: Date.now(),
      activated_at: Date.now(),
      revoked: 1,
    });

    const res = await worker.fetch(
      new Request('https://api.captionary.co.zw/api/transcribe', {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${validToken}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ audioBase64: btoa('fake-audio') }),
      }),
      makeEnv(db),
    );
    expect(res.status).toBe(403);
  });

  it('rejects audio chunks exceeding 20 MB with 413', async () => {
    const db = new TranscribeInMemoryD1();
    db.entitlements.push({
      id: 'ent_pro_1',
      order_id: null,
      device_id: 'device-pro-1111',
      tier: 'creatorPro',
      sync_code_hash: 'hash',
      expires_at: null,
      created_at: Date.now(),
      activated_at: Date.now(),
      revoked: 0,
    });

    const oversized = new File([new Uint8Array(20 * 1024 * 1024 + 10)], 'big.mp3', {
      type: 'audio/mpeg',
    });
    const form = new FormData();
    form.append('audio', oversized);

    const res = await worker.fetch(
      new Request('https://api.captionary.co.zw/api/transcribe', {
        method: 'POST',
        headers: { Authorization: `Bearer ${validToken}` },
        body: form,
      }),
      makeEnv(db),
    );
    expect(res.status).toBe(413);
  });

  it('enforces daily fair-use quota with 429', async () => {
    const db = new TranscribeInMemoryD1();
    db.entitlements.push({
      id: 'ent_pro_1',
      order_id: null,
      device_id: 'device-pro-1111',
      tier: 'creatorPro',
      sync_code_hash: 'hash',
      expires_at: null,
      created_at: Date.now(),
      activated_at: Date.now(),
      revoked: 0,
    });
    db.dailyUsage.push({
      entitlement_id: 'ent_pro_1',
      day_utc: new Date().toISOString().slice(0, 10),
      audio_seconds: 3600,
      reserved_seconds: 0,
      requests_count: 10,
    });

    const res = await worker.fetch(
      new Request('https://api.captionary.co.zw/api/transcribe', {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${validToken}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ audioBase64: btoa('fake-audio') }),
      }),
      makeEnv(db),
    );
    expect(res.status).toBe(429);
  });

  it('transcribes audio via @cf/openai/whisper-large-v3-turbo and records usage', async () => {
    const db = new TranscribeInMemoryD1();
    db.entitlements.push({
      id: 'ent_pro_1',
      order_id: null,
      device_id: 'device-pro-1111',
      tier: 'creatorPro',
      sync_code_hash: 'hash',
      expires_at: null,
      created_at: Date.now(),
      activated_at: Date.now(),
      revoked: 0,
    });

    const aiRun = vi.fn().mockResolvedValue({
      transcription_info: { language: 'sn', duration: 6.4 },
      segments: [
        { start: 0.2, end: 2.5, text: ' Makadii henyu ' },
        { start: 2.6, end: 6.2, text: 'Tiripo kana makadiiwo' },
      ],
    });

    const form = new FormData();
    form.append('audio', new File([new Uint8Array([1, 2, 3, 4])], 'clip.mp3'));
    form.append('language', 'sn');

    const res = await worker.fetch(
      new Request('https://api.captionary.co.zw/api/transcribe', {
        method: 'POST',
        headers: { Authorization: `Bearer ${validToken}` },
        body: form,
      }),
      makeEnv(db, aiRun),
    );

    expect(res.status).toBe(200);
    expect(aiRun).toHaveBeenCalledWith(
      '@cf/openai/whisper-large-v3-turbo',
      expect.objectContaining({ task: 'transcribe', language: 'sn' }),
    );

    const body = (await res.json()) as {
      ok: boolean;
      model: string;
      detectedLanguage: string;
      segments: Array<{ startMs: number; endMs: number; text: string }>;
    };
    expect(body.ok).toBe(true);
    expect(body.model).toBe('@cf/openai/whisper-large-v3-turbo');
    expect(body.detectedLanguage).toBe('sn');
    expect(body.segments).toEqual([
      { startMs: 200, endMs: 2500, text: 'Makadii henyu' },
      { startMs: 2600, endMs: 6200, text: 'Tiripo kana makadiiwo' },
    ]);
    expect(db.dailyUsage.length).toBe(1);
    expect(db.dailyUsage[0].requests_count).toBe(1);
    expect(db.dailyUsage[0].audio_seconds).toBe(7);
    expect(db.dailyUsage[0].reserved_seconds).toBe(0);
  });
});
