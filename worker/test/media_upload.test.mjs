import { api, env, db } from './harness.mjs';
import worker from '../index.js';

// Object storage is faked in memory; database calls go to the harness.
const store = new Map();
const dbFetch = globalThis.fetch;
globalThis.fetch = async (url, init = {}) => {
  const u = String(url);
  if (!u.startsWith('https://s3.test/')) return dbFetch(url, init);
  if (init.method === 'PUT') {
    store.set(u, { bytes: init.body, type: new Headers(init.headers).get('content-type') });
    return new Response('', { status: 200 });
  }
  const f = store.get(u);
  return f ? new Response(f.bytes, { headers: { 'content-type': f.type } }) : new Response('', { status: 404 });
};
Object.assign(env, {
  NEON_S3_ENDPOINT: 'https://s3.test',
  NEON_S3_ACCESS_KEY_ID: 'k',
  NEON_S3_SECRET_ACCESS_KEY: 's',
});

let failed = 0;
const check = (name, ok) => { console.log(ok ? 'ok  ' : 'FAIL', name); if (!ok) failed++; };

async function upload(headers, type, folder = 'images') {
  const res = await worker.fetch(new Request(`https://t.test/api/media?folder=${folder}`, {
    method: 'POST', headers: { ...headers, 'content-type': type }, body: new Uint8Array([1, 2, 3]),
  }), env, {});
  return { status: res.status, body: await res.json() };
}
const get = (path) => worker.fetch(new Request('https://t.test' + path), env, {});

// The accounts table exists on any real database.
await api('POST', '/api/auth/register', { phone: '0911000000', pin: '123456', display_name: 'T' });
const id = (await api('POST', '/api/user/new')).body.id;
const me = { 'X-AAC-User-Id': id, 'X-AAC-Install-Id': 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' };

check('no identity is refused', (await upload({}, 'image/png')).status === 401);
check('id without installation is refused', (await upload({ 'X-AAC-User-Id': id }, 'image/png')).status === 400);

const good = await upload(me, 'image/png');
check('a picture uploads', good.status === 200);
const owner = (await db.query('SELECT owner_id FROM aac_media_assets;')).rows[0]?.owner_id;
check('owner is recorded', owner === id);
const served = await get(good.body.url);
check('served as a picture, never sniffed', served.headers.get('content-type') === 'image/png'
  && served.headers.get('x-content-type-options') === 'nosniff');

check('another installation is refused', (await upload({ ...me, 'X-AAC-Install-Id': 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb' }, 'image/png')).status === 403);
for (const type of ['text/html', 'image/svg+xml', 'application/javascript', 'constructor', '']) {
  check(`refused type "${type}"`, (await upload(me, type)).status === 415);
}
for (const type of ['audio/mpeg', 'audio/webm;codecs=opus', 'video/webm', 'audio/x-m4a']) {
  check(`sound type ${type}`, (await upload(me, type, 'audio')).status === 200);
}

// A web page stored before this check existed.
store.set('https://s3.test/aac-media/images/old.png', { bytes: new Uint8Array([60]), type: 'text/html' });
const old = await get('/api/media/images/old.png');
check('an old web page is only downloadable', old.headers.get('content-type') === 'application/octet-stream'
  && old.headers.get('content-disposition') === 'attachment');
check('odd paths are not fetched', (await get('/api/media/images/..%2Fother')).status === 404);

await db.query('INSERT INTO aac_upload_log (key, at) SELECT $1, $2 FROM generate_series(1, 200);', [`user:${id}`, Date.now()]);
check('daily limit per device', (await upload(me, 'image/png')).status === 429);

console.log(failed ? `${failed} FAILED` : 'ALL PASSED');
process.exit(failed ? 1 : 0);
