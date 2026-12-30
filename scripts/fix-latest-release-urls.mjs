/**
 * Rewrites download URLs in an R2 latest-release.json payload to the public
 * models.captionary.co.zw host (away from *.r2.dev).
 *
 * Usage:
 *   node scripts/fix-latest-release-urls.mjs
 *   node scripts/fix-latest-release-urls.mjs --upload
 *
 * --upload requires R2_ACCOUNT_ID, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY,
 * and optional R2_BUCKET (default captionary-models) in the environment.
 */
import { writeFileSync, readFileSync, existsSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const PUBLIC_BASE = 'https://models.captionary.co.zw';
const FALLBACK_PATH = join(ROOT, 'react_frontend', 'public', 'latest-release.json');
const shouldUpload = process.argv.includes('--upload');

async function fetchLive() {
  const res = await fetch(`${PUBLIC_BASE}/apks/latest-release.json`);
  if (!res.ok) throw new Error(`Live fetch failed: HTTP ${res.status}`);
  return res.json();
}

function rewrite(meta) {
  const version = meta.version || '1.0.3';
  const tag = meta.tagName || `v${version}`;
  const assets = (meta.assets || []).map((asset) => {
    const name = asset.name;
    return {
      ...asset,
      downloadUrl: `${PUBLIC_BASE}/apks/${tag}/${name}`,
    };
  });
  return {
    ...meta,
    version,
    tagName: tag,
    name: meta.name || `Captionary ${tag}`,
    htmlUrl: `${PUBLIC_BASE}/apks/${tag}`,
    assets,
  };
}

const live = await fetchLive().catch(() =>
  existsSync(FALLBACK_PATH)
    ? JSON.parse(readFileSync(FALLBACK_PATH, 'utf8'))
    : null,
);
if (!live) {
  console.error('No live or local latest-release.json available.');
  process.exit(1);
}

const fixed = rewrite(live);
writeFileSync(FALLBACK_PATH, `${JSON.stringify(fixed, null, 2)}\n`);
console.log(`Wrote ${FALLBACK_PATH}`);

if (!shouldUpload) {
  console.log('Pass --upload to push to R2 when credentials are configured.');
  process.exit(0);
}

const accountId = process.env.R2_ACCOUNT_ID;
const accessKey = process.env.R2_ACCESS_KEY_ID;
const secretKey = process.env.R2_SECRET_ACCESS_KEY;
const bucket = process.env.R2_BUCKET || 'captionary-models';
if (!accountId || !accessKey || !secretKey) {
  console.error('Missing R2_* credentials for --upload.');
  process.exit(1);
}

const tmp = join(ROOT, 'latest-release.fixed.json');
writeFileSync(tmp, `${JSON.stringify(fixed, null, 2)}\n`);
const endpoint = `https://${accountId}.r2.cloudflarestorage.com`;
const result = spawnSync(
  'aws',
  [
    's3',
    'cp',
    tmp,
    `s3://${bucket}/apks/latest-release.json`,
    '--endpoint-url',
    endpoint,
    '--content-type',
    'application/json',
  ],
  {
    env: {
      ...process.env,
      AWS_ACCESS_KEY_ID: accessKey,
      AWS_SECRET_ACCESS_KEY: secretKey,
    },
    encoding: 'utf8',
  },
);
if (result.status !== 0) {
  console.error(result.stderr || result.stdout);
  process.exit(result.status ?? 1);
}
console.log('Uploaded fixed latest-release.json to R2.');
