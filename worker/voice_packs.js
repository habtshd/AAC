// Downloadable PRO voice packs served from Neon S3 object storage.
//
// Amharic female stays bundled in the app (free tier). All other packs are
// unlocked for active PRO subscribers (or admins) and cached offline on the
// device (app folder on APK/desktop, Cache Storage on Web):
//   GET /api/voice-packs                         -> public catalog (names + sizes)
//   GET /api/voice-packs/:packId/manifest        -> PRO-only file list + SHA-256
//   GET /api/voice-packs/:packId/file/:filename  -> PRO-only MP3 stream

import { planStatus } from './personal.js';

const VALID_PACKS = new Set([
  'am_male',
  'en_female',
  'en_male',
  'om_female',
  'om_male',
  'ti_female',
  'ti_male',
]);

const SAFE_MP3 = /^[a-zA-Z0-9_.-]+\.mp3$/;
const SHA256_HEX = /^[0-9a-f]{64}$/;

// Waits before the 2nd and 3rd storage attempt.
const RETRY_DELAYS_MS = [150, 400];
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

// One pack is ~1250 clip requests, so a successful PRO check is remembered
// briefly in this isolate. Only a hash of the credentials is kept.
const AUTH_TTL_MS = 60_000;
const AUTH_MAX_ENTRIES = 500;
const authorizedUntil = new Map();

async function sha256Hex(data) {
  const bytes = typeof data === 'string' ? new TextEncoder().encode(data) : data;
  const digest = await crypto.subtle.digest('SHA-256', bytes);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

function s3Base(env) {
  const endpoint = String(env.NEON_S3_ENDPOINT || '').replace(/\/+$/, '');
  const bucket = String(env.NEON_S3_BUCKET || 'aac-media');
  return `${endpoint}/${bucket}`;
}

// `fresh` skips Cloudflare's copy, which can be an older recording.
// Returns { resp, status } so callers can distinguish missing objects (404)
// from transient upstream storage errors (429 / 5xx).
async function fetchS3Object(env, objectKey, fresh = false) {
  if (!env.NEON_S3_ENDPOINT) return { resp: null, status: 503 };
  const url = `${s3Base(env)}/${objectKey}`;
  const init = fresh ? { cache: 'no-store' } : undefined;
  let lastStatus = 502;
  for (let attempt = 1; attempt <= RETRY_DELAYS_MS.length + 1; attempt++) {
    if (attempt > 1) await sleep(RETRY_DELAYS_MS[attempt - 2]);
    try {
      const resp = await fetch(url, init);
      if (resp.ok) return { resp, status: 200 };
      lastStatus = resp.status;
      if (resp.status === 404) return { resp: null, status: 404 };
      if (resp.status !== 429 && resp.status < 500) {
        return { resp: null, status: resp.status };
      }
    } catch {
      lastStatus = 502;
    }
  }
  return { resp: null, status: lastStatus };
}

async function requireProAccount(request, env, sql, { authenticate, json }, headers) {
  const acct = await authenticate(request, env, sql);
  if (!acct) {
    return { ok: false, response: json({ error: 'Please sign in to download voice packs.' }, 401, headers) };
  }
  // Admins, paying caregivers, clinic seats and active 30-day trials ('free'):
  // expired accounts ('free_ended') are blocked.
  const { plan } = await planStatus(env, sql, acct);
  if (!['admin', 'pro', 'clinic', 'free'].includes(plan)) {
    return {
      ok: false,
      response: json({ error: 'An active PRO subscription is required to download this voice pack.' }, 403, headers),
    };
  }
  return { ok: true, acct };
}

/**
 * requireProAccount for the clip route, remembering successes for a minute.
 * The key covers what authenticate() and the device limit identify a caller
 * by: the token and the installation. Refusals are never remembered.
 */
async function requireProForClip(request, env, sql, deps, headers) {
  const token = request.headers.get('Authorization') || '';
  if (!token) return requireProAccount(request, env, sql, deps, headers);
  const installId = request.headers.get('X-AAC-Install-Id') || '';
  const key = await sha256Hex(JSON.stringify([token, installId]));
  const now = Date.now();
  if ((authorizedUntil.get(key) ?? 0) > now) return { ok: true };
  authorizedUntil.delete(key);

  const auth = await requireProAccount(request, env, sql, deps, headers);
  if (auth.ok) {
    // Insertion order is age order, so the first key is the oldest.
    if (authorizedUntil.size >= AUTH_MAX_ENTRIES) {
      authorizedUntil.delete(authorizedUntil.keys().next().value);
    }
    authorizedUntil.set(key, now + AUTH_TTL_MS);
  }
  return auth;
}

/**
 * Downloads a clip and checks it against its expected SHA-256, fetching once
 * more if it differs or the transfer breaks.
 * Returns { bytes, verified } or { bytes: null, status }.
 */
async function fetchVerifiedClip(env, objectKey, sha256) {
  let bytes = null;
  let status = 502;
  for (let attempt = 1; attempt <= 2; attempt++) {
    const got = await fetchS3Object(env, objectKey, true);
    if (!got.resp) {
      status = got.status;
      break; // fetchS3Object already retried.
    }
    try {
      bytes = await got.resp.arrayBuffer();
    } catch {
      continue;
    }
    if ((await sha256Hex(bytes)) === sha256) return { bytes, verified: true };
  }
  return { bytes, verified: false, status };
}

export async function handleVoicePackRoutes(request, env, url, headers, sql, deps) {
  const path = url.pathname;
  if (path !== '/api/voice-packs' && !path.startsWith('/api/voice-packs/')) return null;

  const { json } = deps;
  if (request.method !== 'GET') {
    return json({ error: 'Method Not Allowed' }, 405, headers);
  }
  if (!env.NEON_S3_ENDPOINT) {
    return json({ error: 'Voice pack storage is not configured on the server.' }, 503, headers);
  }

  // 1. Public catalog: pack IDs, labels, file counts, and sizes.
  if (path === '/api/voice-packs') {
    const { resp: upstream, status } = await fetchS3Object(env, 'voice_packs/manifest.json', true);
    if (!upstream) {
      return status === 404
        ? json({ error: 'Voice pack catalog not uploaded yet.' }, 404, headers)
        : json({ error: 'Voice pack storage is temporarily unavailable.' }, status, headers);
    }
    const text = await upstream.text();
    return new Response(text, {
      status: 200,
      headers: { ...headers, 'Content-Type': 'application/json', 'Cache-Control': 'public, max-age=300' },
    });
  }

  const rest = path.slice('/api/voice-packs/'.length).split('/');
  const packId = rest[0] || '';
  if (!VALID_PACKS.has(packId)) {
    return json({ error: 'Unknown voice pack.' }, 404, headers);
  }

  // 2. PRO-only per-pack manifest (file list, sizes, SHA-256 hashes).
  if (rest.length === 2 && rest[1] === 'manifest') {
    const auth = await requireProAccount(request, env, sql, deps, headers);
    if (!auth.ok) return auth.response;
    const { resp: upstream, status } = await fetchS3Object(env, `voice_packs/${packId}.manifest.json`, true);
    if (!upstream) {
      return status === 404
        ? json({ error: 'Voice pack manifest not found.' }, 404, headers)
        : json({ error: 'Voice pack storage is temporarily unavailable.' }, status, headers);
    }
    const text = await upstream.text();
    return new Response(text, {
      status: 200,
      headers: { ...headers, 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
    });
  }

  // 3. PRO-only individual MP3 file stream.
  if (rest.length === 3 && rest[1] === 'file') {
    const filename = rest[2] || '';
    if (!SAFE_MP3.test(filename) || filename.includes('..')) {
      return json({ error: 'Invalid filename.' }, 400, headers);
    }
    const auth = await requireProForClip(request, env, sql, deps, headers);
    if (!auth.ok) return auth.response;

    const objectKey = `voice_packs/${packId}/${filename}`;
    const clipHeaders = {
      ...headers,
      'Content-Type': 'audio/mpeg',
      'Cache-Control': 'private, max-age=31536000, immutable',
    };
    const clipError = (status) =>
      status === 404
        ? json({ error: 'Voice clip not found.' }, 404, headers)
        : json({ error: 'Voice clip storage is temporarily unavailable.' }, status, headers);

    const version = (url.searchParams.get('v') || '').toLowerCase();
    // Any extra parameter (the app retries with r=1) asks for a new copy.
    const bypass = [...url.searchParams.keys()].some((name) => name !== 'v');

    if (SHA256_HEX.test(version)) {
      // Only reached after authorization; the key's host is not a public URL.
      const cache = typeof caches !== 'undefined' ? caches.default : null;
      const cacheKey = new Request(`https://voice-packs.cache/${packId}/${filename}/${version}`);
      if (cache && !bypass) {
        const hit = await cache.match(cacheKey).catch(() => null);
        if (hit) return new Response(hit.body, { status: 200, headers: clipHeaders });
      }

      const clip = await fetchVerifiedClip(env, objectKey, version);
      if (!clip.bytes) return clipError(clip.status);
      if (!clip.verified) {
        // Never let a wrong copy be kept for a year; the app checks and retries.
        return new Response(clip.bytes, {
          status: 200,
          headers: { ...clipHeaders, 'Cache-Control': 'no-store' },
        });
      }
      if (cache) {
        const stored = cache
          .put(
            cacheKey,
            new Response(clip.bytes, {
              headers: { 'Content-Type': 'audio/mpeg', 'Cache-Control': 'public, max-age=31536000, immutable' },
            }),
          )
          .catch(() => {});
        // Without an execution context the write must finish before replying.
        if (typeof deps.ctx?.waitUntil === 'function') deps.ctx.waitUntil(stored);
        else await stored;
      }
      return new Response(clip.bytes, { status: 200, headers: clipHeaders });
    }

    const fresh = url.searchParams.has('v') || bypass;
    const { resp: upstream, status } = await fetchS3Object(env, objectKey, fresh);
    if (!upstream) return clipError(status);
    return new Response(upstream.body, { status: 200, headers: clipHeaders });
  }

  return json({ error: 'Not Found' }, 404, headers);
}
