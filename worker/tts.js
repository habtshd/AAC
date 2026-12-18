// Male Amharic / Oromo / Tigrinya voice through Addis AI. The API key stays on the
// server (secret ADDIS_API_KEY); the app never sees it. Audio is cached by
// text so a repeated word costs nothing, and each installation has a daily cap.
import { ensureConversionSchema, proveInstallation } from './conversion.js';

const ADDIS = 'https://api.addisassistant.com/api/v1/voice/generations';
const VOICES = { am: 'am-hamen', om: 'om-bikila', ti: 'ti-berhane' };
const MAX_TEXT = 160;
const DAILY_CAP = 300;

async function sha256Hex(s) {
  const d = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(s));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

export async function handleTts(request, env, headers, sql, json, readJson) {
  try {
    return await run(request, env, headers, sql, json, readJson);
  } catch (err) {
    console.error('tts error', String(err));
    return json({ error: 'tts failed', detail: String(err).slice(0, 200) }, 500, headers);
  }
}

async function run(request, env, headers, sql, json, readJson) {
  if (request.method !== 'POST') return json({ error: 'not found' }, 404, headers);
  if (!env.ADDIS_API_KEY) return json({ error: 'Male voice is not set up on the server.' }, 503, headers);

  await ensureConversionSchema(env, sql);
  const proof = await proveInstallation(request, env, sql, { bindIfNew: false });
  if (!proof.ok) return json({ error: proof.error }, proof.status, headers);

  const body = (await readJson(request)) || {};
  const text = String(body.text || '').trim();
  const language = String(body.language || '');
  const voice = VOICES[language];
  if (!voice) return json({ error: 'Server male voice is available for Amharic, Oromo and Tigrinya.' }, 400, headers);
  if (!text || text.length > MAX_TEXT) return json({ error: 'Text is empty or too long.' }, 400, headers);

  const key = new Request(`https://tts.cache/${voice}/${await sha256Hex(text)}`);
  const cache = typeof caches !== 'undefined' ? caches.default : null;
  const hit = cache ? await cache.match(key) : null;
  if (hit) return new Response(hit.body, { status: 200, headers: { ...headers, 'Content-Type': 'audio/mpeg' } });

  const day = Math.floor(Date.now() / 86400000);
  await sql(env.DATABASE_URL, `CREATE TABLE IF NOT EXISTS aac_tts_usage (
    install_hash text NOT NULL, day bigint NOT NULL, n integer NOT NULL DEFAULT 0, PRIMARY KEY (install_hash, day));`);
  const used = (
    await sql(
      env.DATABASE_URL,
      `INSERT INTO aac_tts_usage (install_hash, day, n) VALUES ($1, $2, 1)
       ON CONFLICT (install_hash, day) DO UPDATE SET n = aac_tts_usage.n + 1 RETURNING n;`,
      [proof.installHash, day],
    )
  ).rows?.[0];
  if (Number(used?.n ?? 0) > DAILY_CAP) return json({ error: 'Daily voice limit reached.' }, 429, headers);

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
    return json({ error: `Voice service failed (${gen.status}).`, detail }, 502, headers);
  }
  const reply = await gen.json();
  const meta = reply.data || reply;
  let bytes;
  if (typeof meta.audio === 'string' && meta.audio.includes('base64,')) {
    const bin = atob(meta.audio.slice(meta.audio.indexOf('base64,') + 7));
    bytes = Uint8Array.from(bin, (c) => c.charCodeAt(0)).buffer;
  } else if (meta.audio_url) {
    const audio = await fetch(meta.audio_url);
    if (!audio.ok) return json({ error: 'Voice audio could not be fetched.' }, 502, headers);
    bytes = await audio.arrayBuffer();
  } else {
    console.error('addis tts no audio', Object.keys(meta).join(','));
    return json({ error: 'Voice service returned no audio.' }, 502, headers);
  }
  const res = new Response(bytes, {
    status: 200,
    headers: { ...headers, 'Content-Type': 'audio/mpeg', 'Cache-Control': 'public, max-age=31536000' },
  });
  if (cache) await cache.put(key, res.clone());
  return res;
}
