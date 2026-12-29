// Male Amharic / Oromo / Tigrinya voice through Addis AI. The API key stays on the
// server (secret ADDIS_API_KEY); the app never sees it. Audio is cached by
// text so a repeated word costs nothing, and each installation has a daily cap.
import { ensureConversionSchema, proveInstallation } from './conversion.js';
import { planStatus } from './personal.js';

const ADDIS = 'https://api.addisassistant.com/api/v1/voice/generations';
// Male voices from the Addis catalog (am-hamen, used before, is a female voice).
const VOICES = { am: 'am-nahom', om: 'om-bikila', ti: 'ti-berhane' };
const MAX_TEXT = 160;
const DAILY_CAP = 300;

// Bumped when generation changes so clips made the old way are not served again.
const CACHE_VERSION = 'v2';
const MAX_ATTEMPTS = 3;
let usageTableReady = false;

// A bare word without an end mark makes the voice model ramble on or stop
// mid-word, so each text is sent as a finished sentence.
export function spokenText(text, language) {
  if (/[።፧!?.፨]$/.test(text)) return text;
  return text + (language === 'om' ? '.' : '።');
}

const MP3_BITRATES = [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320];
const MP3_RATES = [44100, 48000, 32000];

// Length in seconds of an MPEG-1 Layer III file, counted from its frame headers.
export function mp3Seconds(buffer) {
  const b = new Uint8Array(buffer);
  let i = 0;
  if (b[0] === 0x49 && b[1] === 0x44 && b[2] === 0x33) {
    i = 10 + ((b[6] & 0x7f) << 21 | (b[7] & 0x7f) << 14 | (b[8] & 0x7f) << 7 | (b[9] & 0x7f));
  }
  let frames = 0;
  let rate = 44100;
  while (i + 4 <= b.length) {
    if (b[i] !== 0xff || (b[i + 1] & 0xfe) !== 0xfa) { i++; continue; }
    const kbps = MP3_BITRATES[b[i + 2] >> 4];
    rate = MP3_RATES[(b[i + 2] >> 2) & 3];
    if (!kbps || !rate) { i++; continue; }
    const size = Math.floor((144000 * kbps) / rate) + ((b[i + 2] >> 1) & 1);
    frames++;
    i += size;
  }
  return (frames * 1152) / rate;
}

// Seconds of speech per written unit: an Ethiopic letter is a syllable, while
// Oromo uses roughly two Latin letters per syllable.
function speechUnits(text, language) {
  const letters = [...text.replace(/[\s\p{P}]/gu, '')].length;
  return Math.max(1, language === 'om' ? letters / 2 : letters);
}

// How far a clip's length is from what the text should take; 0 = plausible.
// Healthy clips run about 0.12–0.5 s per syllable on top of ~0.2 s of padding.
export function lengthMiss(seconds, text, language) {
  const units = speechUnits(text, language);
  const min = Math.max(0.45, 0.2 + 0.12 * units);
  const max = Math.max(1.2, 0.2 + 0.5 * units);
  if (seconds < min) return min - seconds;
  if (seconds > max) return seconds - max;
  return 0;
}

async function sha256Hex(s) {
  const d = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(s));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

export async function handleTts(request, env, headers, sql, json, readJson, authenticate = null) {
  try {
    return await run(request, env, headers, sql, json, readJson, authenticate);
  } catch (err) {
    console.error('tts error', String(err));
    return json({ error: 'tts failed', detail: String(err).slice(0, 200) }, 500, headers);
  }
}

// A board tap must speak at once, and checking the device costs several
// database round trips (~0.5 s). A device that proved its installation is
// remembered by this server instance for a few minutes.
const PROOF_TTL_MS = 10 * 60 * 1000;
const PROOF_MAX = 2000;
const provenDevices = new Map();

async function provenDevice(request, env, sql) {
  const key = `${request.headers.get('X-AAC-User-Id') || ''}|${request.headers.get('X-AAC-Install-Id') || ''}`;
  const known = provenDevices.get(key);
  if (known && known.until > Date.now()) return known.proof;
  await ensureConversionSchema(env, sql);
  const proof = await proveInstallation(request, env, sql, { bindIfNew: false });
  if (proof.ok) {
    if (provenDevices.size >= PROOF_MAX) provenDevices.delete(provenDevices.keys().next().value);
    provenDevices.set(key, { proof, until: Date.now() + PROOF_TTL_MS });
  }
  return proof;
}

async function run(request, env, headers, sql, json, readJson, authenticate) {
  if (request.method !== 'POST') return json({ error: 'not found' }, 404, headers);
  if (!env.ADDIS_API_KEY) return json({ error: 'Male voice is not set up on the server.' }, 503, headers);

  const proof = await provenDevice(request, env, sql);
  if (!proof.ok) return json({ error: proof.error }, proof.status, headers);

  if (authenticate) {
    const acct = await authenticate(request, env, sql);
    if (!acct) {
      return json({ error: 'Please sign in to use server male voice.' }, 401, headers);
    }
    const { plan } = await planStatus(env, sql, acct);
    if (!['admin', 'pro', 'clinic', 'free'].includes(plan)) {
      return json({ error: 'An active PRO subscription is required for server male voice.' }, 403, headers);
    }
  }

  const body = (await readJson(request)) || {};
  const text = String(body.text || '').trim();
  const language = String(body.language || '');
  const voice = VOICES[language];
  if (!voice) return json({ error: 'Server male voice is available for Amharic, Oromo and Tigrinya.' }, 400, headers);
  if (!text || text.length > MAX_TEXT) return json({ error: 'Text is empty or too long.' }, 400, headers);

  const key = new Request(`https://tts.cache/${voice}/${CACHE_VERSION}/${await sha256Hex(text)}`);
  const cache = typeof caches !== 'undefined' ? caches.default : null;
  const hit = cache ? await cache.match(key) : null;
  if (hit) return new Response(hit.body, { status: 200, headers: { ...headers, 'Content-Type': 'audio/mpeg' } });

  const day = Math.floor(Date.now() / 86400000);
  if (!usageTableReady) {
    await sql(env.DATABASE_URL, `CREATE TABLE IF NOT EXISTS aac_tts_usage (
      install_hash text NOT NULL, day bigint NOT NULL, n integer NOT NULL DEFAULT 0, PRIMARY KEY (install_hash, day));`);
    usageTableReady = true;
  }
  // Atomic cap check: only increment when under DAILY_CAP so rejected 429
  // requests do not inflate `n` past 300 (e.g. 305).
  const used = (
    await sql(
      env.DATABASE_URL,
      `INSERT INTO aac_tts_usage (install_hash, day, n) VALUES ($1, $2, 1)
       ON CONFLICT (install_hash, day) DO UPDATE
         SET n = aac_tts_usage.n + 1
         WHERE aac_tts_usage.n < $3::int
       RETURNING n;`,
      [proof.installHash, day, DAILY_CAP],
    )
  ).rows?.[0];
  if (!used) return json({ error: 'Daily voice limit reached.' }, 429, headers);

  // The voice model is random: it sometimes rambles past the word or stops
  // early. Regenerate clips whose length doesn't fit the text, keep the best.
  const spoken = spokenText(text, language);
  let best = null;
  let triesLeft = true;
  for (let attempt = 1; attempt <= MAX_ATTEMPTS; attempt++) {
    let out;
    try {
      out = await generate(env, spoken, voice, language);
    } catch (err) {
      // A retry can hit the Worker's outbound request limit; keep what we have.
      if (!best) throw err;
      triesLeft = false;
      break;
    }
    if (out.error) {
      if (!best) return json(out.error, out.status, headers);
      triesLeft = false;
      break;
    }
    const miss = lengthMiss(mp3Seconds(out.bytes), text, language);
    if (!best || miss < best.miss) best = { bytes: out.bytes, miss };
    if (miss === 0) break;
  }
  const res = new Response(best.bytes, {
    status: 200,
    headers: { ...headers, 'Content-Type': 'audio/mpeg', 'Cache-Control': 'public, max-age=31536000' },
  });
  // A bad clip whose retries were cut short is not cached, so the next
  // request gets another chance at a good one.
  if (cache && (best.miss === 0 || triesLeft)) await cache.put(key, res.clone());
  return res;
}

async function generate(env, text, voice, language) {
  const gen = await fetch(ADDIS, {
    method: 'POST',
    headers: { 'x-api-key': env.ADDIS_API_KEY, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      text,
      voice_id: voice,
      language,
      output_format: 'mp3_44100',
      client_request_id: crypto.randomUUID(),
    }),
  });
  if (!gen.ok) {
    const detail = (await gen.text().catch(() => '')).slice(0, 200);
    console.error('addis tts', gen.status, detail);
    return { error: { error: `Voice service failed (${gen.status}).`, detail }, status: 502 };
  }
  const reply = await gen.json();
  const meta = reply.data || reply;
  if (typeof meta.audio === 'string' && meta.audio.includes('base64,')) {
    const bin = atob(meta.audio.slice(meta.audio.indexOf('base64,') + 7));
    return { bytes: Uint8Array.from(bin, (c) => c.charCodeAt(0)).buffer };
  }
  if (meta.audio_url) {
    const audio = await fetch(meta.audio_url);
    if (!audio.ok) return { error: { error: 'Voice audio could not be fetched.' }, status: 502 };
    return { bytes: await audio.arrayBuffer() };
  }
  console.error('addis tts no audio', Object.keys(meta).join(','));
  return { error: { error: 'Voice service returned no audio.' }, status: 502 };
}
