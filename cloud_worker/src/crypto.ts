import type { EntitlementTokenPayload } from './types';

// Alphabet excluding ambiguous characters (0, O, 1, I, L)
const SYNC_CODE_ALPHABET = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';

export function toBase64Url(bytes: Uint8Array): string {
  let binary = '';
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

export function fromBase64Url(input: string): Uint8Array {
  const normalized = input.replace(/-/g, '+').replace(/_/g, '/');
  const padLen = (4 - (normalized.length % 4)) % 4;
  const padded = normalized + '='.repeat(padLen);
  const binary = atob(padded);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

function stripPemHeaders(keyStr: string): string {
  return keyStr
    .replace(/-----BEGIN [A-Z0-9 ]+-----/g, '')
    .replace(/-----END [A-Z0-9 ]+-----/g, '')
    .replace(/\s+/g, '');
}

export function normalizeSyncCode(raw: string): string {
  return raw.replace(/[^a-zA-Z0-9]/g, '').toUpperCase();
}

export function generateSyncCode(): string {
  const randomBytes = new Uint8Array(8);
  crypto.getRandomValues(randomBytes);
  let chars = '';
  for (let i = 0; i < 8; i++) {
    chars += SYNC_CODE_ALPHABET[randomBytes[i] % SYNC_CODE_ALPHABET.length];
  }
  return `CAP-${chars.slice(0, 4)}-${chars.slice(4, 8)}`;
}

export function generateRecoveryKey(): string {
  const randomBytes = new Uint8Array(16);
  crypto.getRandomValues(randomBytes);
  let chars = '';
  for (let i = 0; i < 16; i++) {
    chars += SYNC_CODE_ALPHABET[randomBytes[i] % SYNC_CODE_ALPHABET.length];
  }
  return `CAP-REC-${chars.slice(0, 4)}-${chars.slice(4, 8)}-${chars.slice(8, 12)}-${chars.slice(12, 16)}`;
}

export function generateClaimToken(): string {
  const bytes = new Uint8Array(24);
  crypto.getRandomValues(bytes);
  return toBase64Url(bytes);
}

export async function hashSecretToken(rawToken: string): Promise<string> {
  const encoded = new TextEncoder().encode(rawToken.trim());
  const digest = await crypto.subtle.digest('SHA-256', encoded);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

export async function hashSyncCode(rawSyncCode: string): Promise<string> {
  const normalized = normalizeSyncCode(rawSyncCode);
  const encoded = new TextEncoder().encode(normalized);
  const digest = await crypto.subtle.digest('SHA-256', encoded);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

export async function importEd25519PrivateKey(
  pkcs8Base64OrPem: string,
): Promise<CryptoKey> {
  const rawBytes = fromBase64Url(stripPemHeaders(pkcs8Base64OrPem));
  return crypto.subtle.importKey(
    'pkcs8',
    rawBytes,
    { name: 'Ed25519' },
    false,
    ['sign'],
  );
}

export async function importEd25519PublicKey(
  spkiBase64OrPem: string,
): Promise<CryptoKey> {
  const rawBytes = fromBase64Url(stripPemHeaders(spkiBase64OrPem));
  return crypto.subtle.importKey(
    'spki',
    rawBytes,
    { name: 'Ed25519' },
    false,
    ['verify'],
  );
}

export async function signEntitlementToken(
  payload: EntitlementTokenPayload,
  privateKeyBase64: string,
): Promise<string> {
  const key = await importEd25519PrivateKey(privateKeyBase64);
  const payloadBytes = new TextEncoder().encode(JSON.stringify(payload));
  const payloadB64 = toBase64Url(payloadBytes);
  const signatureBuffer = await crypto.subtle.sign(
    'Ed25519',
    key,
    new TextEncoder().encode(payloadB64),
  );
  const sigB64 = toBase64Url(new Uint8Array(signatureBuffer));
  return `${payloadB64}.${sigB64}`;
}

export async function verifyEntitlementToken(
  token: string,
  publicKeyBase64: string,
): Promise<EntitlementTokenPayload | null> {
  const parts = token.split('.');
  if (parts.length !== 2) return null;
  const [payloadB64, sigB64] = parts;
  if (!payloadB64 || !sigB64) return null;

  try {
    const key = await importEd25519PublicKey(publicKeyBase64);
    const sigBytes = fromBase64Url(sigB64);
    const valid = await crypto.subtle.verify(
      'Ed25519',
      key,
      sigBytes,
      new TextEncoder().encode(payloadB64),
    );
    if (!valid) return null;

    const json = new TextDecoder().decode(fromBase64Url(payloadB64));
    const parsed = JSON.parse(json) as EntitlementTokenPayload;
    if (parsed.v !== 1 || !parsed.deviceId || !parsed.tier) {
      return null;
    }
    return parsed;
  } catch {
    return null;
  }
}

