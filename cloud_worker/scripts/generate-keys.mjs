/**
 * Generates an Ed25519 keypair for Captionary offline-verifiable Pro entitlements.
 *
 * Usage:
 *   npm run keygen
 */
const keyPair = await crypto.subtle.generateKey(
  { name: 'Ed25519' },
  true,
  ['sign', 'verify'],
);

const pkcs8 = new Uint8Array(
  await crypto.subtle.exportKey('pkcs8', keyPair.privateKey),
);
const spki = new Uint8Array(
  await crypto.subtle.exportKey('spki', keyPair.publicKey),
);

const toBase64 = (bytes) => Buffer.from(bytes).toString('base64');

console.log('=== Captionary Ed25519 Entitlement Keypair ===\n');
console.log('ENTITLEMENT_SIGNING_KEY (KEEP SECRET - Worker Secret / .dev.vars):');
console.log(toBase64(pkcs8));
console.log('\nENTITLEMENT_PUBLIC_KEY (Safe to embed in Flutter app):');
console.log(toBase64(spki));

