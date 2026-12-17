// End-to-end check of the No-Account Device -> registered account conversion
// against a REAL Postgres (never the production database).
//
//   npm i --prefix /some/scratch/dir pg
//   PGURL=postgres://user@localhost:5432/aactest NODE_PATH=/some/scratch/dir/node_modules \
//     node scripts/test_device_conversion.mjs
//
// It builds a throw-away schema, drives the Worker's own request handlers and
// asserts account creation, ownership migration, image accessibility,
// credential changes, duplicate prevention and device recovery.

import { createRequire } from 'node:module';
import assert from 'node:assert/strict';
import { handleAuthRoutes } from '../worker/auth.js';
import { guardConvertedOwner } from '../worker/conversion.js';

const require = createRequire(import.meta.url);
const { Pool } = require('pg');
const pool = new Pool({ connectionString: process.env.PGURL });

// Same shape as worker/index.js neonSql: { rows }.
const sql = async (_conn, text, params = []) => ({ rows: (await pool.query(text, params)).rows });
const env = { DATABASE_URL: 'test', AUTH_SECRET: 'x'.repeat(40), ADMIN_BOOTSTRAP_CODE: 'bootstrap-code-123' };
const H = { 'Content-Type': 'application/json' };

let passed = 0;
function ok(cond, name) {
  assert.ok(cond, name);
  passed++;
  console.log(`  ok  ${name}`);
}
function eq(a, b, name) {
  assert.deepEqual(a, b, name);
  passed++;
  console.log(`  ok  ${name}`);
}

const hex = (n) => [...crypto.getRandomValues(new Uint8Array(n))].map((b) => b.toString(16).padStart(2, '0')).join('');

async function call(method, path, { body, owner, install, token } = {}) {
  const headers = { 'Content-Type': 'application/json' };
  if (owner) headers['X-AAC-User-Id'] = owner;
  if (install) headers['X-AAC-Install-Id'] = install;
  if (token) headers.Authorization = `Bearer ${token}`;
  const request = new Request(`https://aac.test${path}`, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const res = await handleAuthRoutes(request, env, new URL(request.url), H, sql);
  return { status: res.status, json: await res.json(), text: null };
}

async function seed() {
  const stmts = [
    'DROP SCHEMA public CASCADE; CREATE SCHEMA public;',
    ...['aac_context_expressions', 'aac_favorites', 'aac_folder_items', 'aac_folders', 'aac_intention_categories',
      'aac_item_categories', 'aac_settings', 'aac_tile_overrides', 'aac_tile_prefs'].map(
      (t) => `CREATE TABLE ${t} (owner_id TEXT NOT NULL, k TEXT);`,
    ),
    'CREATE TABLE aac_custom_items (owner_id TEXT NOT NULL, id BIGINT, payload JSONB, updated_at TIMESTAMPTZ DEFAULT now());',
    'CREATE TABLE aac_categories (owner_id TEXT NOT NULL, id BIGINT, payload JSONB, updated_at TIMESTAMPTZ DEFAULT now());',
    `CREATE TABLE aac_shared_library (id BIGSERIAL PRIMARY KEY, owner_id TEXT, label_am TEXT, image_path TEXT, created_at BIGINT DEFAULT 0);`,
    'CREATE TABLE aac_web_state (id TEXT PRIMARY KEY, state JSONB, updated_at TIMESTAMPTZ DEFAULT now());',
    `CREATE TABLE aac_users (id TEXT PRIMARY KEY, seq BIGINT NOT NULL UNIQUE, created_at BIGINT NOT NULL, legacy_id TEXT UNIQUE,
       account_type TEXT NOT NULL DEFAULT 'caregiver', display_name TEXT NOT NULL DEFAULT '');`,
    `CREATE TABLE aac_media_assets (object_key TEXT PRIMARY KEY, mime_type TEXT, byte_size BIGINT, created_at TIMESTAMPTZ DEFAULT now());`,
  ];
  for (const s of stmts) await pool.query(s);
  const now = Date.now();
  await pool.query(
    `INSERT INTO aac_users (id, seq, created_at, legacy_id) VALUES
       ('UA0001',1,$1,NULL),('UA0002',2,$1,'u_old_device'),('UA0003',3,$1,NULL),('UA0004',4,$1,NULL);`,
    [now - 86400000 * 3],
  );
  // Device UA0001: words, a category, favourites, two library images, one extra uploaded image.
  await pool.query(`INSERT INTO aac_custom_items (owner_id,id,payload) VALUES ('UA0001',1,'{"label":"water"}'),('UA0001',2,'{"label":"bread"}')`);
  await pool.query(`INSERT INTO aac_categories (owner_id,id,payload) VALUES ('UA0001',1,'{"name":"Food"}')`);
  await pool.query(`INSERT INTO aac_favorites (owner_id,k) VALUES ('UA0001','a'),('UA0001','b'),('UA0001','c')`);
  await pool.query(
    `INSERT INTO aac_shared_library (owner_id,label_am,image_path) VALUES
       ('UA0001','ውሃ','/api/media/images/aaa.png'),('UA0001','እንጀራ','/api/media/images/bbb.png')`,
  );
  await pool.query(
    `INSERT INTO aac_media_assets (object_key,mime_type,byte_size) VALUES
       ('images/aaa.png','image/png',10),('images/bbb.png','image/png',10),('images/ccc.png','image/png',10)`,
  );
  // A file uploaded after owner tagging shipped (owner_id exists; account_id does not yet).
  await pool.query('ALTER TABLE aac_media_assets ADD COLUMN owner_id TEXT');
  await pool.query(`UPDATE aac_media_assets SET owner_id='UA0001' WHERE object_key='images/ccc.png'`);
  // Device UA0002 (old random id mapped): data stored under its UA id.
  await pool.query(`INSERT INTO aac_custom_items (owner_id,id,payload) VALUES ('UA0002',1,'{"label":"mama"}')`);
  await pool.query(`INSERT INTO aac_web_state (id,state) VALUES ('UA0002','{"x":1}')`);
}

async function snapshotRows() {
  const out = {};
  for (const t of ['aac_custom_items', 'aac_categories', 'aac_favorites', 'aac_shared_library', 'aac_media_assets', 'aac_web_state']) {
    out[t] = (await pool.query(`SELECT * FROM ${t} ORDER BY 1,2`)).rows.map((r) => {
      // account_id (and, for media files, the owner tag) are the additive ownership links.
      // Everything else, including every storage key, must be untouched.
      const { account_id, ...rest } = r;
      if (t === 'aac_media_assets') delete rest.owner_id;
      return rest;
    });
  }
  return out;
}

const inst = { a1: hex(16), a2: hex(16), a3: hex(16), a4: hex(16), b1: hex(16), c1: hex(16), d1: hex(16) };

console.log('seed');
await seed();
const before = await snapshotRows();

console.log('1. identification');
let r = await call('POST', '/api/device/status', { owner: 'UA0001' });
eq(r.status, 400, 'no installation id -> 400');
r = await call('POST', '/api/device/status', { owner: 'UA9999', install: inst.a1 });
eq(r.status, 404, 'unknown device -> 404');
r = await call('POST', '/api/device/status', { owner: 'UA0001', install: 'short' });
eq(r.status, 400, 'malformed installation id rejected');

console.log('2. automatic account creation');
r = await call('POST', '/api/device/status', { owner: 'UA0001', install: inst.a1 });
eq(r.status, 200, 'status ok');
eq(r.json.state, 'pending', 'new account is pending confirmation');
eq(r.json.account.display_name, 'Caregiver 001', 'default display name');
eq(r.json.account.username, 'caregiver_001', 'default username');
ok(/^\d{6}$/.test(r.json.temp_code), 'temporary code is six digits');
const codeA = r.json.temp_code;
const rb = await call('POST', '/api/device/status', { owner: 'UA0002', install: inst.b1 });
eq(rb.json.account.username, 'caregiver_002', 'second device gets the next username');
const codeB = rb.json.temp_code;
ok(codeA !== codeB, 'temporary codes differ between accounts');
const acc = (await pool.query(`SELECT * FROM aac_accounts WHERE device_user_id='UA0001'`)).rows;
eq(acc.length, 1, 'exactly one account for the device');
eq([acc[0].role, acc[0].account_kind, acc[0].must_confirm, acc[0].auto_created], ['caregiver', 'individual_caregiver', true, true], 'Individual Caregiver, must confirm');
ok(acc[0].pin_hash.startsWith('pbkdf2$') && !acc[0].pin_hash.includes(codeA), 'only a salted hash of the code is stored');
const convRow = (await pool.query(`SELECT * FROM aac_device_conversions WHERE owner_id='UA0001'`)).rows[0];
ok(!JSON.stringify(convRow).includes(codeA), 'plaintext code is nowhere in the conversion record');

console.log('3. duplicate prevention');
const par = await Promise.all([1, 2, 3, 4, 5].map(() => call('POST', '/api/device/status', { owner: 'UA0003', install: inst.c1 })));
ok(par.every((x) => x.status === 200), 'parallel first-open requests all succeed');
eq((await pool.query(`SELECT count(*)::int n FROM aac_accounts WHERE device_user_id='UA0003'`)).rows[0].n, 1, 'parallel requests created one account');
eq((await pool.query(`SELECT count(*)::int n FROM aac_device_conversions WHERE owner_id='UA0003'`)).rows[0].n, 1, 'one conversion row');
const again = await call('POST', '/api/device/status', { owner: 'UA0001', install: inst.a1 });
eq(again.json.account.username, 'caregiver_001', 'reopening returns the same account');
ok(again.json.temp_code !== codeA, 'an unconfirmed code is replaced when shown again');
const codeA2 = again.json.temp_code;
eq((await pool.query(`SELECT count(*)::int n FROM aac_accounts WHERE device_user_id='UA0001'`)).rows[0].n, 1, 'still one account after reopening');

console.log('4. only the owning installation is recognised');
r = await call('POST', '/api/device/status', { owner: 'UA0001', install: inst.a2 });
eq(r.status, 403, 'a different installation cannot see the credentials');
r = await call('POST', '/api/device/status', { owner: 'UA0001', install: inst.b1 });
eq(r.status, 403, 'another device\'s installation cannot see them either');

console.log('5. data ownership preserved');
eq(await snapshotRows(), before, 'every original row is byte-for-byte unchanged (nothing deleted, nothing duplicated)');
r = await call('GET', '/api/device/verify', { owner: 'UA0001', install: inst.a1 });
ok(r.json.verified === true, 'ownership verified');
eq(r.json.counts.images, 3, 'three images reachable through the account');
eq(r.json.snapshot.aac_custom_items, 2, 'snapshot taken before migration');
eq((await pool.query(`SELECT count(*)::int n FROM aac_media_assets WHERE account_id=$1`, [acc[0].id])).rows[0].n, 3, 'all three image files now belong to the account (incl. legacy ones backfilled)');
eq((await pool.query(`SELECT account_id FROM aac_users WHERE id='UA0001'`)).rows[0].account_id, acc[0].id, 'device row points at the account');

console.log('6. temporary code is not a login');
r = await call('POST', '/api/device/login', { body: { username: 'caregiver_001', password: codeA2 } });
eq(r.status, 401, 'temporary code cannot sign in');
r = await call('POST', '/api/auth/login', { body: { phone: '0911000000', pin: codeA2 } });
eq(r.status, 401, 'nor can it sign in by phone');

console.log('7. credential set-up');
r = await call('POST', '/api/device/confirm', { owner: 'UA0001', install: inst.a1, body: { temp_code: codeA, display_name: 'Amare', username: 'amare_k', password: 'secret-123' } });
eq(r.status, 401, 'an outdated temporary code is refused');
const goodBody = (extra = {}) => ({ temp_code: codeA2, display_name: 'Amare K', username: 'amare_k', password: 'secret-123', ...extra });
r = await call('POST', '/api/device/confirm', { owner: 'UA0001', install: inst.a1, body: goodBody({ password: '123' }) });
eq(r.status, 400, 'short password refused');
r = await call('POST', '/api/device/confirm', { owner: 'UA0001', install: inst.a1, body: goodBody({ password: codeA2 }) });
eq(r.status, 400, 'password must differ from the temporary code');
r = await call('POST', '/api/device/confirm', { owner: 'UA0001', install: inst.a1, body: goodBody({ username: 'a b' }) });
eq(r.status, 400, 'invalid username refused');
r = await call('POST', '/api/device/confirm', { owner: 'UA0001', install: inst.a1, body: goodBody({ username: 'Caregiver_002' }) });
eq(r.status, 409, 'username taken (case-insensitive) -> 409');
const still = (await pool.query(`SELECT c.status, a.must_confirm, a.username FROM aac_device_conversions c JOIN aac_accounts a ON a.id=c.account_id WHERE c.owner_id='UA0001'`)).rows[0];
eq([still.status, still.must_confirm, still.username], ['converted', true, 'caregiver_001'], 'failed confirm changed nothing (atomic)');
r = await call('POST', '/api/device/confirm', { owner: 'UA0001', install: inst.a2, body: goodBody() });
eq(r.status, 403, 'wrong installation cannot confirm');
r = await call('POST', '/api/device/confirm', { owner: 'UA0001', install: inst.a1, body: goodBody() });
eq(r.status, 200, 'confirm succeeds');
const tokenA = r.json.token;
ok(!!tokenA && r.json.account.username === 'amare_k' && r.json.account.display_name === 'Amare K', 'new name and username applied, token issued');
eq(r.json.account.must_confirm, false, 'no longer requires confirmation');
r = await call('POST', '/api/device/confirm', { owner: 'UA0001', install: inst.a1, body: goodBody() });
eq(r.status, 409, 'cannot confirm twice');
r = await call('POST', '/api/device/status', { owner: 'UA0001', install: inst.a1 });
eq([r.json.state, r.json.temp_code], ['confirmed', undefined], 'confirmed device is shown no code any more');
const cs = (await pool.query(`SELECT code_fp, status, confirmed_at FROM aac_device_conversions WHERE owner_id='UA0001'`)).rows[0];
eq([cs.code_fp, cs.status, cs.confirmed_at != null], [null, 'confirmed', true], 'temporary code erased on confirm');

console.log('8. permanent login and sensitive operations');
r = await call('POST', '/api/device/login', { body: { username: 'AMARE_K', password: 'secret-123' } });
eq(r.status, 200, 'sign in with the new username (any case)');
r = await call('POST', '/api/device/login', { body: { username: 'amare_k', password: 'wrong-pass' } });
eq(r.status, 401, 'wrong password refused');
r = await call('GET', '/api/auth/me', { token: tokenA });
eq(r.json.account.username, 'amare_k', '/api/auth/me works with the token');
r = await call('POST', '/api/auth/change-pin', { token: tokenA, body: { old_pin: 'secret-123', new_pin: 'better-secret-9' } });
eq(r.status, 200, 'password change works after set-up');
r = await call('POST', '/api/device/login', { body: { username: 'amare_k', password: 'better-secret-9' } });
eq(r.status, 200, 'new password works');
r = await call('GET', '/api/auth/me', { token: 'not-a-real-token' });
eq(r.status, 401, 'garbage token refused');

console.log('9. lock-out on wrong temporary codes');
for (let i = 0; i < 5; i++) {
  r = await call('POST', '/api/device/confirm', { owner: 'UA0002', install: inst.b1, body: { temp_code: '000000', display_name: 'B', username: 'bee_user', password: 'secret-456' } });
}
const wrongTries = r.status;
r = await call('POST', '/api/device/confirm', { owner: 'UA0002', install: inst.b1, body: { temp_code: codeB, display_name: 'B', username: 'bee_user', password: 'secret-456' } });
ok(wrongTries === 401 && r.status === 429, 'five wrong codes lock confirmation (even the right code is refused while locked)');
await pool.query(`UPDATE aac_accounts SET locked_until = 0, failed_attempts = 0 WHERE device_user_id='UA0002'`);
r = await call('POST', '/api/device/status', { owner: 'UA0002', install: inst.b1 });
eq(r.status, 200, 'owner can reopen the app after the lock');
const codeB2 = r.json.temp_code;

console.log('10. data stays protected once converted');
const g = async (owner, install) => {
  const hdr = { 'X-AAC-User-Id': owner };
  if (install) hdr['X-AAC-Install-Id'] = install;
  const res = await guardConvertedOwner(new Request('https://aac.test/api/web-state', { headers: hdr }), env, sql, owner, H);
  return res ? res.status : 'allowed';
};
eq(await g('UA0001', inst.a1), 'allowed', 'owning installation may read/write');
eq(await g('UA0001', undefined), 403, 'no installation proof -> 403');
eq(await g('UA0001', inst.a2), 403, 'stranger installation -> 403');
eq(await g('UA0004', undefined), 'allowed', 'a not-yet-converted device keeps working as before');

console.log('11. account linking (one person, several devices)');
r = await call('POST', '/api/device/link-code', {});
eq(r.status, 401, 'link code needs a signed-in account');
r = await call('POST', '/api/device/link-code', { token: tokenA });
eq(r.status, 200, 'signed-in owner can create a link code');
const link = r.json.code;
ok(/^[A-Z0-9]{8}$/.test(link), 'link code is 8 characters');
r = await call('POST', '/api/device/link', { owner: 'UA0004', install: inst.d1, body: { code: 'WRONGCD2' } });
eq(r.status, 400, 'wrong link code refused');
r = await call('POST', '/api/device/link', { owner: 'UA0004', install: inst.d1, body: { code: link } });
eq([r.status, r.json.owner_id], [200, 'UA0001'], 'second device is linked to the first device\'s data');
eq(await g('UA0001', inst.d1), 'allowed', 'linked installation can use the data');
eq(await g('UA0001', inst.a1), 'allowed', 'original installation still can');
r = await call('POST', '/api/device/link', { owner: 'UA0004', install: inst.d1, body: { code: link } });
eq(r.status, 400, 'a link code works once');
r = await call('POST', '/api/device/link-code', { token: tokenA });
await pool.query(`UPDATE aac_link_codes SET expires_at = 1`);
r = await call('POST', '/api/device/link', { owner: 'UA0004', install: inst.a3, body: { code: r.json.code } });
eq(r.status, 400, 'expired link code refused');

console.log('12. recovery / device replacement');
r = await call('POST', '/api/device/recover', { owner: 'UA0004', install: inst.a4, body: { username: 'amare_k', password: 'nope-nope' } });
eq(r.status, 401, 'recovery needs the right password');
r = await call('POST', '/api/device/recover', { owner: 'UA0004', install: inst.a4, body: { username: 'caregiver_002', password: codeB2 } });
eq(r.status, 401, 'an unconfirmed account cannot be recovered with its temporary code');
r = await call('POST', '/api/device/recover', { owner: 'UA0004', install: inst.a4, body: { username: 'amare_k', password: 'better-secret-9', revoke_others: true } });
eq([r.status, r.json.owner_id], [200, 'UA0001'], 'lost phone: new install recovers the original data');
eq(await g('UA0001', inst.a4), 'allowed', 'replacement install works');
eq(await g('UA0001', inst.a1), 403, 'lost install is revoked');
eq(await g('UA0001', inst.d1), 403, 'other old installs revoked too');
eq(await snapshotRows(), before, 'rows still untouched after link + recovery');

console.log('13. owner admin portal');
r = await call('POST', '/api/auth/register', { body: { phone: '0911223344', pin: 'admin-pass-1', display_name: 'Owner', admin_code: 'bootstrap-code-123' } });
eq(r.status, 201, 'admin bootstrap');
const adminTok = r.json.token;
r = await call('GET', '/api/admin/devices?page_size=50', { token: adminTok });
eq(r.status, 200, 'admin devices list');
const t = r.json.totals;
eq([t.total, t.converted, t.confirmed, t.pending, t.unconverted], [4, 3, 1, 2, 1], 'totals: 4 devices, 3 converted (1 confirmed, 2 pending), 1 not converted');
ok(Math.abs(t.conversion_rate - 0.75) < 1e-9 && t.active === 4, 'conversion rate 75%, all active');
const dA = r.json.devices.find((d) => d.id === 'UA0001');
eq([dA.conversion, dA.username, dA.images, dA.verified], ['confirmed', 'amare_k', 3, true], 'device row: status, username, images, verified');
ok(dA.first_seen > 0 && dA.last_activity >= dA.first_seen && dA.converted_at > 0 && dA.confirmed_at > 0, 'first seen, last activity, conversion dates');
r = await call('GET', '/api/admin/devices?status=confirmed', { token: adminTok });
eq(r.json.devices.map((d) => d.id), ['UA0001'], 'status filter');
ok(!JSON.stringify(r.json).match(new RegExp(`${codeA2}|${codeB2}`)), 'admin API never exposes temporary codes');
r = await call('GET', '/api/admin/overview', { token: adminTok });
ok(r.status === 200 && r.json.device_conversion?.converted === 3, 'overview carries conversion analytics');
r = await call('GET', '/api/admin/devices', { token: tokenA });
eq(r.status, 403, 'a converted caregiver is not an admin');

await pool.query('DROP TABLE aac_web_state');
r = await call('GET', '/api/admin/devices', { token: adminTok });
eq([r.status, r.json.totals.total], [200, 4], 'admin list still works on a database without the web-state table');

console.log(`\nALL ${passed} CHECKS PASSED`);
await pool.end();
