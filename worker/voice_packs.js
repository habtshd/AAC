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
  for (let attempt = 1; attempt <= 2; attempt++) {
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
    const auth = await requireProAccount(request, env, sql, deps, headers);
    if (!auth.ok) return auth.response;
    const { resp: upstream, status } = await fetchS3Object(env, `voice_packs/${packId}/${filename}`, url.searchParams.has('v'));
    if (!upstream) {
      return status === 404
        ? json({ error: 'Voice clip not found.' }, 404, headers)
        : json({ error: 'Voice clip storage is temporarily unavailable.' }, status, headers);
    }
    return new Response(upstream.body, {
      status: 200,
      headers: {
        ...headers,
        'Content-Type': 'audio/mpeg',
        'Cache-Control': 'private, max-age=31536000, immutable',
      },
    });
  }

  return json({ error: 'Not Found' }, 404, headers);
}
