// Integration test for the No-Account Device -> caregiver account conversion.
// It runs the real worker (worker/index.js) against an in-memory Postgres
// (PGlite), so the SQL, the single-statement migration and the access rules are
// exercised for real. Nothing here touches the network or the live database.
//
// PGlite is NOT a project dependency. Install it anywhere and point at it:
//   mkdir %TEMP%\aac-pg && cd %TEMP%\aac-pg && npm i @electric-sql/pglite
//   set PGLITE_DIR=%TEMP%\aac-pg && node --test test/worker/
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { test, before } from 'node:test';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const pgliteDir = process.env.PGLITE_DIR;
if (!pgliteDir) {
  console.log('PGLITE_DIR not set: skipping worker integration test');
  process.exit(0);
}
const { PGlite } = await import(
  pathToFileURL(createRequire(path.join(pgliteDir, 'x.js')).resolve('@electric-sql/pglite')).href
);
const worker = (await import('../../worker/index.js')).default;

const db = new PGlite();
await db.exec(`
  CREATE TABLE aac_categories (owner_id TEXT, id BIGINT, payload JSONB, updated_at TIMESTAMPTZ DEFAULT now(), PRIMARY KEY (owner_id, id));
  CREATE TABLE aac_custom_items (owner_id TEXT, id BIGINT, payload JSONB, updated_at TIMESTAMPTZ DEFAULT now(), PRIMARY KEY (owner_id, id));
  CREATE TABLE aac_context_expressions (owner_id TEXT, tile_key TEXT, intention TEXT, payload JSONB, updated_at TIMESTAMPTZ DEFAULT now(), PRIMARY KEY (owner_id, tile_key, intention));
  CREATE TABLE aac_favorites (owner_id TEXT, tile_key TEXT, sort_order INT, created_at BIGINT, default_intention TEXT, PRIMARY KEY (owner_id, tile_key));
  CREATE TABLE aac_folder_items (owner_id TEXT, folder_id BIGINT, tile_key TEXT, sort_order INT, added_at BIGINT, PRIMARY KEY (owner_id, folder_id, tile_key));
  CREATE TABLE aac_folders (owner_id TEXT, id BIGINT, payload JSONB, updated_at TIMESTAMPTZ DEFAULT now(), PRIMARY KEY (owner_id, id));
  CREATE TABLE aac_intention_categories (owner_id TEXT, intention TEXT, category_id BIGINT, sort_order INT, is_visible INT, PRIMARY KEY (owner_id, intention, category_id));
  CREATE TABLE aac_item_categories (owner_id TEXT, tile_key TEXT, category_id BIGINT, PRIMARY KEY (owner_id, tile_key, category_id));
  CREATE TABLE aac_settings (owner_id TEXT, key TEXT, value TEXT, updated_at TIMESTAMPTZ DEFAULT now(), PRIMARY KEY (owner_id, key));
  CREATE TABLE aac_shared_library (id BIGSERIAL PRIMARY KEY, owner_id TEXT, label_am TEXT, label_en TEXT, image_path TEXT, audio_am_path TEXT, intention TEXT, category_slug TEXT, communicator_category TEXT, created_at BIGINT);
  CREATE TABLE aac_tile_overrides (owner_id TEXT, tile_key TEXT, payload JSONB, updated_at TIMESTAMPTZ DEFAULT now(), PRIMARY KEY (owner_id, tile_key));
  CREATE TABLE aac_tile_prefs (owner_id TEXT, tile_key TEXT, payload JSONB, updated_at TIMESTAMPTZ DEFAULT now(), PRIMARY KEY (owner_id, tile_key));
  CREATE TABLE aac_web_state (id TEXT PRIMARY KEY, state JSONB, updated_at TIMESTAMPTZ DEFAULT now());
  CREATE TABLE aac_media_assets (object_key TEXT PRIMARY KEY, mime_type TEXT, byte_size BIGINT, created_at TIMESTAMPTZ DEFAULT now());
`);

// ---- fake network: Neon SQL-over-HTTP, object storage ----
const files = new Map();
const plain = (v) =>
  typeof v === 'bigint' ? String(v) : v instanceof Date ? v.toISOString() : v;
globalThis.fetch = async (url, init = {}) => {
  const u = new URL(String(url));
  if (u.pathname === '/sql') {
    const { query, params } = JSON.parse(init.body);
    try {
      const r = await db.query(query, params);
      const rows = r.rows.map((row) => Object.fromEntries(Object.entries(row).map(([k, v]) => [k, plain(v)])));
      return new Response(JSON.stringify({ rows }), { status: 200 });
    } catch (e) {
      return new Response(String(e.message), { status: 400 });
    }
  }
  if (u.host === 's3.test') {
    const key = u.pathname.replace('/aac-media/', '');
    if (init.method === 'PUT') {
      files.set(key, init.body);
      return new Response('', { status: 200 });
    }
    return files.has(key)
      ? new Response(files.get(key), { status: 200, headers: { 'Content-Type': 'image/png' } })
      : new Response('no', { status: 404 });
  }
  throw new Error(`unexpected fetch ${url}`);
};

const env = {
  DATABASE_URL: 'postgres://u:p@db.test/neon',
  AUTH_SECRET: 'test-secret-test-secret-1234',
  ADMIN_BOOTSTRAP_CODE: 'bootstrap-code',
  NEON_S3_ENDPOINT: 'https://s3.test',
  NEON_S3_ACCESS_KEY_ID: 'k',
  NEON_S3_SECRET_ACCESS_KEY: 's',
  ASSETS: { fetch: async () => new Response('asset') },
};

const key = () => Buffer.from(crypto.getRandomValues(new Uint8Array(32))).toString('base64url');
async function call(method, p, { body, user, devKey, token, raw } = {}) {
  const headers = {};
  if (user) headers['X-AAC-User-Id'] = user;
  if (devKey) headers['X-AAC-Device-Key'] = devKey;
  if (token) headers.Authorization = `Bearer ${token}`;
  let payload;
  if (raw) payload = raw;
  else if (body !== undefined) {
    headers['Content-Type'] = 'application/json';
    payload = JSON.stringify(body);
  }
  const res = await worker.fetch(new Request(`https://app.test${p}`, { method, headers, body: payload }), env);
  const text = await res.text();
  let json = null;
  try { json = JSON.parse(text); } catch (_) { /* not json */ }
  return { status: res.status, json, text };
}
const q = async (text, params) => (await db.query(text, params)).rows;

// ---- three legacy devices with data and images ----
const ids = [];
const png = new Uint8Array([137, 80, 78, 71, 1, 2, 3]);
before(async () => {
  // A manually registered account already took caregiver_001: the generator must skip it.
  const reg = await call('POST', '/api/auth/register', { body: { phone: '0911000000', pin: '654321x', display_name: 'Manual' } });
  assert.equal(reg.status, 201);
  await q("UPDATE aac_accounts SET username = 'caregiver_001' WHERE phone = '0911000000'");

  for (let i = 0; i < 3; i++) {
    const r = await call('POST', '/api/user/new');
    assert.equal(r.status, 201);
    ids.push(r.json.id);
  }
  assert.deepEqual(ids, ['UA0001', 'UA0002', 'UA0003']);
  for (const [i, id] of ids.entries()) {
    const up = await call('POST', '/api/media?folder=images', { user: id, raw: png });
    assert.equal(up.status, 200);
    const img = up.json.url;
    const ops = [
      { type: 'upsert_custom_item', item: { id: 1, label_en: `word-${i}`, image_path: img } },
      { type: 'upsert_custom_item', item: { id: 2, label_en: `second-${i}` } },
      { type: 'upsert_category', category: { id: 5, name_en: `cat-${i}` } },
      { type: 'upsert_favorite', favorite: { tile_key: 'custom:1', sort_order: 0, created_at: 1 } },
      { type: 'upsert_setting', key: 'language', value: 'am' },
    ];
    const sync = await call('POST', '/api/sync/ops', { user: id, body: { ops } });
    assert.equal(sync.status, 200);
  }
  // An older upload that was never tied to anyone, but UA0001 uses it.
  await q("INSERT INTO aac_media_assets (object_key, mime_type, byte_size) VALUES ('images/old-uuid.png', 'image/png', 9)");
  files.set('images/old-uuid.png', png);
  await call('POST', '/api/sync/ops', {
    user: 'UA0001',
    body: { ops: [{ type: 'upsert_custom_item', item: { id: 3, label_en: 'old', image_path: '/api/media/images/old-uuid.png' } }] },
  });
  await call('PUT', '/api/web-state', { user: 'UA0001', body: { version: 1, note: 'state' } });
});

const keys = { a: key(), b: key(), c: key() };
let accountA;
let tempA;

test('claim converts UA0001 into Caregiver account and keeps every row and image', async () => {
  const before = await q('SELECT (SELECT count(*) FROM aac_custom_items) AS items, (SELECT count(*) FROM aac_media_assets) AS media');
  const r = await call('POST', '/api/device/claim', { user: 'UA0001', devKey: keys.a });
  assert.equal(r.status, 200);
  assert.equal(r.json.converted_now, true);
  assert.equal(r.json.device.status, 'converted');
  assert.match(r.json.welcome.temp_code, /^\d{6}$/);
  assert.equal(r.json.account.account_type, 'individual_caregiver');
  assert.equal(r.json.account.credentials_confirmed, false);
  // caregiver_001 was taken by a manual account, so numbering moved on.
  assert.match(r.json.welcome.username, /^caregiver_\d{3}$/);
  assert.notEqual(r.json.welcome.username, 'caregiver_001');
  assert.match(r.json.welcome.display_name, /^Caregiver \d{3}$/);
  accountA = r.json.account.id;
  tempA = r.json.welcome.temp_code;

  const after = await q('SELECT (SELECT count(*) FROM aac_custom_items) AS items, (SELECT count(*) FROM aac_media_assets) AS media');
  assert.deepEqual(after, before, 'nothing deleted or duplicated');
  assert.equal(Number((await q("SELECT count(*) AS n FROM aac_custom_items WHERE owner_id = 'UA0001'"))[0].n), 0);
  assert.equal(Number((await q('SELECT count(*) AS n FROM aac_custom_items WHERE owner_id = $1', [accountA]))[0].n), 3);
  assert.equal(Number((await q('SELECT count(*) AS n FROM aac_web_state WHERE id = $1', [accountA]))[0].n), 1);
  const media = await q('SELECT object_key FROM aac_media_assets WHERE owner_id = $1 ORDER BY 1', [accountA]);
  assert.equal(media.length, 2, 'uploaded image + older unowned image it referenced');
  assert.ok(media.some((m) => m.object_key === 'images/old-uuid.png'));
  // other devices untouched
  assert.equal(Number((await q("SELECT count(*) AS n FROM aac_custom_items WHERE owner_id = 'UA0002'"))[0].n), 2);
  assert.equal(Number((await q("SELECT count(*) AS n FROM aac_media_assets WHERE owner_id = 'UA0002'"))[0].n), 1);

  const led = (await q('SELECT * FROM aac_device_migrations WHERE device_id = $1', ['UA0001']))[0];
  assert.equal(led.status, 'verified');
  assert.equal(led.table_counts.aac_custom_items, 3);
  assert.equal((await q("SELECT conversion_status FROM aac_users WHERE id = 'UA0001'"))[0].conversion_status, 'converted');
});

test('the device still reads its data and images through the account', async () => {
  const st = await call('GET', '/api/web-state', { user: 'UA0001', devKey: keys.a });
  assert.equal(st.status, 200);
  assert.equal(st.json.custom_items.length, 3);
  const mine = await call('GET', '/api/device/media', { user: 'UA0001', devKey: keys.a });
  assert.equal(mine.json.files.length, 2);
  for (const f of mine.json.files) {
    const img = await call('GET', f.url);
    assert.equal(img.status, 200);
  }
  // New writes land on the account, new uploads are owned by the account.
  const up = await call('POST', '/api/media?folder=images', { user: 'UA0001', devKey: keys.a, raw: png });
  assert.equal(up.status, 200);
  const owner = (await q('SELECT owner_id FROM aac_media_assets WHERE object_key = $1', [up.json.object_key]))[0];
  assert.equal(owner.owner_id, accountA);
});

test('access control: a converted device needs its key', async () => {
  assert.equal((await call('GET', '/api/web-state', { user: 'UA0001' })).status, 403);
  assert.equal((await call('GET', '/api/web-state', { user: 'UA0001', devKey: key() })).status, 403);
  assert.equal((await call('POST', '/api/sync/ops', { user: 'UA0001', body: { ops: [] } })).status, 403);
  assert.equal((await call('POST', '/api/media?folder=images', { user: 'UA0001', raw: png })).status, 403);
  // someone else cannot take over the identity
  const steal = await call('POST', '/api/device/claim', { user: 'UA0001', devKey: key() });
  assert.equal(steal.status, 409);
  assert.equal(steal.json.code, 'device_conflict');
  // and cannot read the temp code without the key
  assert.equal((await call('POST', '/api/device/claim', { user: 'UA0001' })).status, 400);
  // Unconverted devices keep working exactly as before.
  assert.equal((await call('GET', '/api/web-state', { user: 'UA0002' })).status, 200);
});

test('duplicate prevention: repeated and parallel claims create one account', async () => {
  const again = await call('POST', '/api/device/claim', { user: 'UA0001', devKey: keys.a });
  assert.equal(again.json.converted_now, false);
  assert.equal(again.json.account.id, accountA);
  assert.equal(again.json.welcome.temp_code, tempA, 'same code is re-shown until credentials are set');

  const before = (await q("SELECT count(*) AS n FROM aac_accounts WHERE account_origin = 'device_conversion'"))[0].n;
  const rs = await Promise.all(Array.from({ length: 6 }, () => call('POST', '/api/device/claim', { user: 'UA0002', devKey: keys.b })));
  assert.ok(rs.every((r) => r.status === 200), JSON.stringify(rs.map((r) => r.text)));
  assert.equal(new Set(rs.map((r) => r.json.account.id)).size, 1);
  assert.equal(rs.filter((r) => r.json.converted_now).length, 1);
  const after = (await q("SELECT count(*) AS n FROM aac_accounts WHERE account_origin = 'device_conversion'"))[0].n;
  assert.equal(Number(after) - Number(before), 1);
  assert.equal(Number((await q("SELECT count(*) AS n FROM aac_device_migrations WHERE device_id = 'UA0002'"))[0].n), 1);
  assert.equal(Number((await q("SELECT count(*) AS n FROM aac_custom_items WHERE owner_id = $1", [rs[0].json.account.id]))[0].n), 2);
});

test('temporary codes are unique and never stored in plain text', async () => {
  const c = await call('POST', '/api/device/claim', { user: 'UA0003', devKey: keys.c });
  const rows = await q("SELECT id, pin_hash, temp_code_fp, temp_code_enc FROM aac_accounts WHERE account_origin = 'device_conversion'");
  assert.equal(rows.length, 3);
  assert.equal(new Set(rows.map((r) => r.temp_code_fp)).size, 3);
  for (const r of rows) {
    assert.ok(r.pin_hash.startsWith('pbkdf2$'));
    assert.ok(!r.temp_code_enc.includes(c.json.welcome.temp_code));
  }
  const publicLists = JSON.stringify((await call('GET', '/api/auth/me', { token: 'x' })).json);
  assert.ok(!publicLists.includes(c.json.welcome.temp_code));
});

test('sign in with the temporary code works but sensitive actions wait for confirmation', async () => {
  const login = await call('POST', '/api/auth/login', { body: { username: 'caregiver_002', pin: '000000' } });
  assert.equal(login.status, 401);
  const accB = (await q("SELECT username FROM aac_accounts WHERE converted_from_device = 'UA0002'"))[0].username;
  const st = await call('POST', '/api/device/claim', { user: 'UA0002', devKey: keys.b });
  const li = await call('POST', '/api/auth/login', { body: { username: accB, pin: st.json.welcome.temp_code } });
  assert.equal(li.status, 200);
  assert.equal(li.json.account.credentials_confirmed, false);
  const cp = await call('POST', '/api/auth/change-pin', { token: li.json.token, body: { old_pin: st.json.welcome.temp_code, new_pin: 'abcdef12' } });
  assert.equal(cp.status, 403);
  assert.equal(cp.json.code, 'credentials_unconfirmed');
  const lk = await call('POST', '/api/device/link', { token: li.json.token, devKey: keys.b });
  assert.equal(lk.status, 403);
  const un = await call('POST', '/api/auth/profile', { token: li.json.token, body: { display_name: 'X', username: 'someone_new', current_password: st.json.welcome.temp_code } });
  assert.equal(un.status, 403);
});

test('first access: customise name, username and password', async () => {
  const bad = await call('POST', '/api/device/confirm', {
    devKey: keys.a, body: { temp_code: '999999', display_name: 'Almaz', username: 'almaz', new_password: 'secret-pass' },
  });
  assert.equal(bad.status, 401);
  const weak = await call('POST', '/api/device/confirm', {
    devKey: keys.a, body: { temp_code: tempA, display_name: 'Almaz', username: 'almaz', new_password: tempA },
  });
  assert.equal(weak.status, 400);
  const taken = await call('POST', '/api/device/confirm', {
    devKey: keys.a, body: { temp_code: tempA, display_name: 'Almaz', username: 'CAREGIVER_001', new_password: 'secret-pass' },
  });
  assert.equal(taken.status, 409);
  const wrongKey = await call('POST', '/api/device/confirm', {
    devKey: key(), body: { temp_code: tempA, display_name: 'Almaz', username: 'almaz', new_password: 'secret-pass' },
  });
  assert.equal(wrongKey.status, 401);

  const ok = await call('POST', '/api/device/confirm', {
    devKey: keys.a, body: { temp_code: tempA, display_name: 'Almaz', username: 'almaz', new_password: 'secret-pass' },
  });
  assert.equal(ok.status, 200);
  assert.equal(ok.json.account.display_name, 'Almaz');
  assert.equal(ok.json.account.username, 'almaz');
  assert.equal(ok.json.account.credentials_confirmed, true);
  const row = (await q('SELECT temp_code_fp, temp_code_enc FROM aac_accounts WHERE id = $1', [accountA]))[0];
  assert.equal(row.temp_code_fp, null);
  assert.equal(row.temp_code_enc, null);

  assert.equal((await call('POST', '/api/auth/login', { body: { username: 'almaz', pin: tempA } })).status, 401, 'old temp code is dead');
  const li = await call('POST', '/api/auth/login', { body: { username: 'ALMAZ', pin: 'secret-pass' } });
  assert.equal(li.status, 200);
  const after = await call('POST', '/api/device/claim', { user: 'UA0001', devKey: keys.a });
  assert.equal(after.json.welcome, null);
  assert.equal(after.json.account.username, 'almaz');
  assert.equal((await call('POST', '/api/device/confirm', { devKey: keys.a, body: {} })).status, 409);

  // Now sensitive operations work.
  const cp = await call('POST', '/api/auth/change-pin', { token: li.json.token, body: { old_pin: 'secret-pass', new_pin: 'secret-pass-2' } });
  assert.equal(cp.status, 200);
  const nameChange = await call('POST', '/api/auth/profile', { token: li.json.token, body: { display_name: 'Almaz T', username: 'almaz_t', current_password: 'wrong' } });
  assert.equal(nameChange.status, 401);
  const nameOk = await call('POST', '/api/auth/profile', { token: li.json.token, body: { display_name: 'Almaz T', username: 'almaz_t', current_password: 'secret-pass-2' } });
  assert.equal(nameOk.status, 200);
  assert.equal(nameOk.json.account.username, 'almaz_t');
});

test('device replacement: sign in on a new device and link it to the account', async () => {
  const newKey = key();
  const fresh = await call('POST', '/api/device/claim', { devKey: newKey }); // brand-new install
  assert.equal(fresh.status, 200);
  const newId = fresh.json.device.id;
  assert.match(newId, /^UA\d{4}$/);
  assert.equal(fresh.json.converted_now, true);

  const li = await call('POST', '/api/auth/login', { body: { username: 'almaz_t', pin: 'secret-pass-2' } });
  // The new install's own empty, unfinished account may be replaced.
  const lk = await call('POST', '/api/device/link', { token: li.json.token, devKey: newKey, user: newId });
  assert.equal(lk.status, 200);
  assert.equal(lk.json.account.id, accountA);
  const st = await call('GET', '/api/web-state', { user: newId, devKey: newKey });
  assert.equal(st.status, 200);
  assert.equal(st.json.custom_items.length, 3, 'the new device sees the old data');
  // Only the key or the account token opens that data.
  assert.equal((await call('GET', '/api/web-state', { user: newId, devKey: key() })).status, 403);
  assert.equal((await call('GET', '/api/web-state', { user: newId, token: li.json.token })).status, 200);
  // The lost device's key still works (it can be revoked by changing the password, not by data loss).
  assert.equal((await call('GET', '/api/web-state', { user: 'UA0001', devKey: keys.a })).status, 200);

  // An unfinished account that already holds data is not silently abandoned.
  const li2 = await call('POST', '/api/auth/login', { body: { username: 'almaz_t', pin: 'secret-pass-2' } });
  const blocked = await call('POST', '/api/device/link', { token: li2.json.token, devKey: keys.c, user: 'UA0003' });
  assert.equal(blocked.status, 409);
  assert.equal(blocked.json.code, 'finish_setup_first');

  // Signed-in people opening a brand-new install get it linked, not a second account.
  const another = key();
  const auto = await call('POST', '/api/device/claim', { devKey: another, token: li2.json.token });
  assert.equal(auto.json.device.status, 'linked');
  assert.equal(auto.json.converted_now, false);
  assert.equal(auto.json.account.id, accountA);
});

test('recovery: an admin issues a new temporary code', async () => {
  const adm = await call('POST', '/api/auth/register', { body: { phone: '0922000000', pin: 'adminpass1', display_name: 'Owner', admin_code: 'bootstrap-code' } });
  assert.equal(adm.status, 201);
  const t = adm.json.token;
  const accB = (await q("SELECT id, username FROM aac_accounts WHERE converted_from_device = 'UA0002'"))[0];
  const reset = await call('POST', `/api/admin/device-accounts/${accB.id}/reset-code`, { token: t });
  assert.equal(reset.status, 200);
  assert.match(reset.json.temp_code, /^\d{6}$/);
  const li = await call('POST', '/api/auth/login', { body: { username: accB.username, pin: reset.json.temp_code } });
  assert.equal(li.status, 200);
  assert.equal(li.json.account.credentials_confirmed, false);
  // not available to normal users or for admin accounts
  assert.equal((await call('POST', `/api/admin/device-accounts/${accB.id}/reset-code`, { token: li.json.token })).status, 403);
  assert.equal((await call('POST', `/api/admin/device-accounts/${adm.json.account.id}/reset-code`, { token: t })).status, 400);
  // Device confirm with the new code finishes recovery.
  const st = await call('POST', '/api/device/claim', { user: 'UA0002', devKey: keys.b });
  assert.equal(st.json.welcome.temp_code, reset.json.temp_code);
});

test('admin portal: no-account devices, conversion status and analytics', async () => {
  const adm = await call('POST', '/api/auth/login', { body: { phone: '0922000000', pin: 'adminpass1' } });
  const t = adm.json.token;
  const list = await call('GET', '/api/admin/devices?page_size=50', { token: t });
  assert.equal(list.status, 200, list.text);
  assert.ok(list.json.totals.total >= 3);
  assert.ok(list.json.totals.converted >= 3);
  const d1 = list.json.devices.find((d) => d.id === 'UA0001');
  assert.equal(d1.status, 'converted');
  assert.equal(d1.username, 'almaz_t');
  assert.equal(d1.images, 2 + 1);
  assert.ok(d1.converted_at > 0 && d1.first_seen_at > 0 && d1.last_activity > 0);
  assert.equal(d1.custom_words, 3);
  const f = await call('GET', '/api/admin/devices?status=linked', { token: t });
  assert.ok(f.json.devices.every((d) => d.status === 'linked'));
  const s = await call('GET', '/api/admin/devices?q=almaz_t', { token: t });
  assert.equal(s.json.total, 1);
  const an = await call('GET', '/api/admin/devices/analytics', { token: t });
  assert.equal(an.status, 200, an.text);
  assert.ok(an.json.conversion_rate > 0);
  assert.equal(an.json.converted_30d.reduce((a, b) => a + b.count, 0), an.json.totals.converted);
  assert.ok(an.json.migrations.verified >= 3);
  assert.equal(an.json.migrations.needs_review, 0);
  const content = await call('GET', '/api/admin/devices/UA0001/content', { token: t });
  assert.equal(content.json.items.length, 3);
  assert.equal(content.json.device.migration.status, 'verified');
  const ov = await call('GET', '/api/admin/overview', { token: t });
  assert.equal(ov.status, 200, ov.text);
  // non-admins are refused
  const li = await call('POST', '/api/auth/login', { body: { username: 'almaz_t', pin: 'secret-pass-2' } });
  assert.equal((await call('GET', '/api/admin/devices', { token: li.json.token })).status, 403);
});
