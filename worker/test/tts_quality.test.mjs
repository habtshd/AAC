// Male voice: texts are sent as finished sentences, and clips whose length
// doesn't fit the text (rambling or cut short) are regenerated.
import worker from '../index.js';
import { env, db } from './harness.mjs';
import { spokenText, mp3Seconds, lengthMiss } from '../tts.js';

let bad = 0;
const ok = (n, c, x = '') => { console.log(`${c ? 'PASS' : 'FAIL'} ${n}`, c ? '' : x); if (!c) bad++; };

// A constant-bitrate MP3 (192 kbps, 44.1 kHz, mono) with an ID3 tag; each
// frame is 1152 samples, about 26 ms.
function fakeMp3(frames) {
  const id3 = [0x49, 0x44, 0x33, 4, 0, 0, 0, 0, 0, 5, 1, 2, 3, 4, 5];
  const frame = new Uint8Array(626);
  frame.set([0xff, 0xfb, 0xb0, 0xc4]);
  const out = new Uint8Array(id3.length + frames * 626);
  out.set(id3);
  for (let f = 0; f < frames; f++) out.set(frame, id3.length + f * 626);
  return out;
}
const seconds = (frames) => (frames * 1152) / 44100;

ok('Amharic word gets a full stop', spokenText('አዎ', 'am') === 'አዎ።');
ok('Oromo word gets a period', spokenText('Eeyyee', 'om') === 'Eeyyee.');
ok('text that already ends a sentence is unchanged', spokenText('ምን?', 'am') === 'ምን?' && spokenText('ደህና ነኝ።', 'ti') === 'ደህና ነኝ።');
ok('MP3 length is read from frames', Math.abs(mp3Seconds(fakeMp3(40).buffer) - seconds(40)) < 1e-9);
ok('a normal one-word clip fits', lengthMiss(0.8, 'አዎ', 'am') === 0);
ok('a rambling one-word clip does not fit', lengthMiss(2.5, 'አዎ', 'am') > 0);
ok('a clipped long word does not fit', lengthMiss(0.4, 'እንፈልጋለን', 'am') > 0);

// Drive the real endpoint with Addis AI replaced by a queue of clips.
const dbFetch = globalThis.fetch;
let queue = [];
const sent = [];
globalThis.fetch = async (url, init) => {
  if (String(url).includes('addisassistant.com')) {
    sent.push(JSON.parse(init.body));
    const clip = queue.shift();
    if (clip === 'limit') throw new Error('Too many subrequests by single Worker invocation.');
    const b64 = Buffer.from(clip).toString('base64');
    return new Response(JSON.stringify({ data: { audio: `data:audio/mpeg;base64,${b64}` } }), { status: 200 });
  }
  return dbFetch(url, init);
};
env.ADDIS_API_KEY = 'test-key';

await db.query('CREATE TABLE IF NOT EXISTS aac_settings (owner_id text, key text, value text)');
await worker.fetch(new Request('https://t.test/api/auth/me'), env, {});
const reg = await (await worker.fetch(new Request('https://t.test/api/auth/register', {
  method: 'POST',
  headers: { 'content-type': 'application/json' },
  body: JSON.stringify({ phone: '0911223344', pin: 'carepin22', display_name: 'TTS Test' }),
}), env, {})).json();
const id = (await (await worker.fetch(new Request('https://t.test/api/user/new', { method: 'POST' }), env, {})).json()).id;
const install = 'd'.repeat(32);
const headers = {
  'content-type': 'application/json',
  Authorization: `Bearer ${reg.token}`,
  'X-AAC-User-Id': id,
  'X-AAC-Install-Id': install,
};
await worker.fetch(new Request('https://t.test/api/sync/ops', { method: 'POST', headers, body: JSON.stringify({ ops: [] }) }), env, {});
const tts = async (text) => {
  const res = await worker.fetch(new Request('https://t.test/api/device/tts', { method: 'POST', headers, body: JSON.stringify({ text, language: 'am' }) }), env, {});
  return { status: res.status, bytes: new Uint8Array(await res.arrayBuffer()) };
};

queue = [fakeMp3(30)];
sent.length = 0;
let r = await tts('አዎ');
ok('a good first clip is used as is', r.status === 200 && sent.length === 1 && r.bytes.length === fakeMp3(30).length, `${r.status} ${sent.length}`);
ok('the voice service receives a finished sentence', sent[0]?.text === 'አዎ።', sent[0]?.text);

queue = [fakeMp3(100), fakeMp3(30)];
sent.length = 0;
r = await tts('አይ');
ok('a rambling clip is regenerated', r.status === 200 && sent.length === 2 && r.bytes.length === fakeMp3(30).length, `${r.status} ${sent.length}`);

queue = [fakeMp3(140), fakeMp3(70), fakeMp3(120)];
sent.length = 0;
r = await tts('ጠጣ');
ok('after 3 bad clips the closest one is kept', r.status === 200 && sent.length === 3 && r.bytes.length === fakeMp3(70).length, `${r.status} ${sent.length}`);

queue = [fakeMp3(100), 'limit'];
sent.length = 0;
r = await tts('ጠጪ');
ok('hitting the request limit on a retry still returns the first clip', r.status === 200 && r.bytes.length === fakeMp3(100).length, `${r.status}`);

queue = ['limit'];
r = await tts('ምን');
ok('hitting the limit with no clip at all reports an error', r.status === 500, `${r.status}`);

// The device check is remembered for speed, but only for that exact installation.
const other = { ...headers, 'X-AAC-Install-Id': 'e'.repeat(32) };
const stranger = await worker.fetch(new Request('https://t.test/api/device/tts', { method: 'POST', headers: other, body: JSON.stringify({ text: 'ሰላም', language: 'am' }) }), env, {});
ok('a remembered device does not let another installation in', stranger.status === 403, `${stranger.status}`);

console.log(bad ? `${bad} FAILED` : 'ALL PASSED');
process.exit(bad ? 1 : 0);
