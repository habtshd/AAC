// Clip downloads: authorization memory, edge cache and hash checks.
import { createHash } from 'node:crypto';
import { api, db, env } from './harness.mjs';
import worker from '../index.js';

let fails = 0;
const ok = (name, cond, extra) => { if (cond) console.log('PASS', name); else { fails++; console.log('FAIL', name, extra ?? ''); } };
const DAY = 86400000;
const sha = (text) => createHash('sha256').update(text).digest('hex');

// ---- fakes: storage, edge cache and a movable clock
env.NEON_S3_ENDPOINT = 'https://s3.fake';
const database = globalThis.fetch;
let dbCalls = 0;
let s3Calls = [];
let s3Replies = []; // queued one-off replies, then `s3Body`
let s3Body = 'good clip';
globalThis.fetch = async (url, init) => {
  if (!String(url).startsWith('https://s3.fake')) { dbCalls++; return database(url, init); }
  s3Calls.push(init?.cache);
  const next = s3Replies.shift();
  return next ? next() : new Response(s3Body);
};
const store = new Map();
let cacheReads = 0;
globalThis.caches = { default: {
  match: async (req) => { cacheReads++; return store.get(req.url)?.clone(); },
  put: async (req, resp) => { store.set(req.url, resp); },
} };
const realNow = Date.now;
let skew = 0;
Date.now = () => realNow() + skew;

const clip = async (token, query = '', { name = 'a.mp3', install = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' } = {}) => {
  const headers = { 'X-AAC-Install-Id': install };
  if (token) headers.Authorization = `Bearer ${token}`;
  dbCalls = 0; s3Calls = []; cacheReads = 0;
  const resp = await worker.fetch(new Request(`https://x.test/api/voice-packs/en_female/file/${name}${query}`, { headers }), env);
  return { status: resp.status, text: await resp.text(), cc: resp.headers.get('Cache-Control'), cors: resp.headers.get('Access-Control-Allow-Origin') };
};

const signUp = async (phone) => (await api('POST', '/api/auth/register', { phone, pin: 'carepin22', display_name: 'User' })).body;
const good = await signUp('0922000002');
const ended = await signUp('0933000003');
const late = await signUp('0944000004');
const endTrial = (id) => db.query('UPDATE aac_accounts SET created_at = $1 WHERE id = $2', [Date.now() - 60 * DAY, id]);
await endTrial(ended.account.id);
const V = `?v=${sha('good clip')}`;

// ---- hash match is cached at the edge
let r = await clip(good.token, V);
ok('first request is served', r.status === 200 && r.text === 'good clip', JSON.stringify(r));
ok('first request checks the account', dbCalls > 0);
ok('storage is read with no-store', s3Calls.length === 1 && s3Calls[0] === 'no-store', JSON.stringify(s3Calls));
ok('verified clip is stored', store.size === 1);
ok('client copy is private, CORS kept', /^private/.test(r.cc) && r.cors === '*', JSON.stringify(r));
r = await clip(good.token, V);
ok('second request: no database, no storage', r.text === 'good clip' && dbCalls === 0 && s3Calls.length === 0, `${dbCalls} ${s3Calls.length}`);
ok('edge hit stays private with CORS', /^private/.test(r.cc) && r.cors === '*', JSON.stringify(r));

// ---- refused users never see the cached copy and are never remembered
ok('signed out is 401 despite cached clip', (await clip(null, V)).status === 401 && cacheReads === 0);
ok('bad token is 401', (await clip('nonsense', V)).status === 401 && cacheReads === 0);
ok('ended trial is 403', (await clip(ended.token, V)).status === 403 && cacheReads === 0);
await db.query('UPDATE aac_accounts SET created_at = $1 WHERE id = $2', [Date.now(), ended.account.id]);
ok('a refusal is not remembered', (await clip(ended.token, V)).status === 200);

// ---- another device with the same token is checked on its own
await clip(good.token, V, { install: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb' });
ok('a new device is authorized separately', dbCalls > 0);

// ---- the authorization expires
ok('late: allowed', (await clip(late.token, V)).status === 200);
await endTrial(late.account.id);
skew = 55_000;
ok('late: still remembered after 55s', (await clip(late.token, V)).status === 200 && dbCalls === 0);
skew = 61_000;
ok('late: refused after 61s', (await clip(late.token, V)).status === 403 && dbCalls > 0);
ok('the manifest is never remembered', (await api('GET', '/api/voice-packs/en_female/manifest', null, late.token)).status === 403);

// ---- hash mismatch
let before = store.size;
s3Body = 'old clip';
r = await clip(good.token, V, { name: 'b.mp3' });
ok('mismatch: fetched twice, sent no-store', r.status === 200 && r.text === 'old clip' && r.cc === 'no-store' && s3Calls.length === 2, JSON.stringify(r));
ok('mismatch: not cached', store.size === before);
s3Body = 'good clip';
s3Replies = [() => new Response('old clip')];
r = await clip(good.token, V, { name: 'b.mp3' });
ok('mismatch then match: served and cached', r.text === 'good clip' && /^private/.test(r.cc) && store.size === before + 1, JSON.stringify(r));

// ---- r=1 and requests without v
r = await clip(good.token, `${V}&r=1`);
ok('r=1 skips the edge cache read', r.status === 200 && cacheReads === 0 && s3Calls.length === 1);
r = await clip(good.token);
ok('no v: works without the edge cache', r.status === 200 && r.text === 'good clip' && cacheReads === 0 && s3Calls[0] === undefined);
r = await clip(good.token, '?v=short');
ok('v that is not a hash: works, uncached', r.status === 200 && cacheReads === 0 && s3Calls[0] === 'no-store');

// ---- storage retries
const busy = (status) => () => new Response('', { status });
s3Replies = [busy(429), busy(503)];
r = await clip(good.token, V, { name: 'c.mp3' });
ok('429 then 503 then success', r.status === 200 && s3Calls.length === 3);
s3Replies = [busy(503), busy(503), busy(503)];
r = await clip(good.token, V, { name: 'd.mp3' });
ok('gives up after 3 attempts', r.status === 503 && s3Calls.length === 3, `${r.status} ${s3Calls.length}`);
s3Replies = [busy(404)];
r = await clip(good.token, V, { name: 'd.mp3' });
ok('missing clip is 404 without retry', r.status === 404 && s3Calls.length === 1);

// ---- a broken cache, or none, never breaks a download
globalThis.caches = { default: { match: async () => { throw new Error('x'); }, put: async () => { throw new Error('x'); } } };
ok('cache errors are ignored', (await clip(good.token, V)).status === 200);
delete globalThis.caches;
ok('works without an edge cache', (await clip(good.token, V)).status === 200);

console.log(fails ? `${fails} FAILED` : 'ALL PASSED');
process.exit(fails ? 1 : 0);
