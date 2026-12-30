// A guessed device ID (UA0001...) must not open another device's data.
import worker from '../index.js';
import { env, db } from './harness.mjs';
let bad = 0;
const ok = (n, c, x = '') => { console.log(`${c ? 'PASS' : 'FAIL'} ${n}`, c ? '' : x); if (!c) bad++; };
const call = async (method, path, user, install, body, ip) => {
  const h = { 'content-type': 'application/json' };
  if (ip) h['CF-Connecting-IP'] = ip;
  if (user) h['X-AAC-User-Id'] = user;
  if (install) h['X-AAC-Install-Id'] = install;
  const res = await worker.fetch(new Request('https://t.test' + path, { method, headers: h, body: body ? JSON.stringify(body) : undefined }), env, {});
  return res.status;
};
const own = 'a'.repeat(32);
const other = 'b'.repeat(32);
for (const t of ['aac_categories','aac_custom_items','aac_intention_categories','aac_item_categories','aac_context_expressions','aac_favorites','aac_folders','aac_folder_items','aac_tile_prefs','aac_tile_overrides']) {
  await db.query(`CREATE TABLE IF NOT EXISTS ${t} (owner_id text, id bigint, tile_key text, payload jsonb, intention text, category_id bigint, sort_order int, is_visible int, created_at bigint, default_intention text, folder_id bigint, added_at bigint)`);
}
await db.query('CREATE TABLE IF NOT EXISTS aac_settings (owner_id text, key text, value text)');
// Account tables exist on the live database; create them here.
await worker.fetch(new Request('https://t.test/api/auth/me'), env, {});
const r = await worker.fetch(new Request('https://t.test/api/user/new', { method: 'POST' }), env, {});
const id = (await r.json()).id;
ok('no install ID is refused', (await call('GET', '/api/web-state', id)) === 400);
ok('owner installation is accepted', (await call('GET', '/api/web-state', id, own)) === 200);
ok('another installation is refused', (await call('GET', '/api/web-state', id, other)) === 403);
ok('another installation cannot write', (await call('POST', '/api/sync/ops', id, other, { ops: [] })) === 403);
ok('unknown device is refused', (await call('GET', '/api/web-state', 'UA9999', other)) === 404);
// One network can claim at most 5 new devices an hour.
const ids = [];
for (let i = 0; i < 7; i++) {
  const res = await worker.fetch(new Request('https://t.test/api/user/new', { method: 'POST' }), env, {});
  ids.push((await res.json()).id);
}
const codes = [];
for (let i = 0; i < 6; i++) codes.push(await call('GET', '/api/web-state', ids[i], String(i).repeat(32), null, '1.2.3.4'));
ok('first 5 claims from one network work', codes.slice(0, 5).every((c) => c === 200), codes.join(','));
ok('6th claim from that network is refused', codes[5] === 429, codes.join(','));
ok('a claimed device still opens after the limit', (await call('GET', '/api/web-state', ids[0], '0'.repeat(32), null, '1.2.3.4')) === 200);
ok('another network can still claim', (await call('GET', '/api/web-state', ids[6], 'c'.repeat(32), null, '5.6.7.8')) === 200);
await db.query('CREATE TABLE IF NOT EXISTS aac_tile_overrides_pk_fix (x int)');
await db.query('CREATE UNIQUE INDEX IF NOT EXISTS aac_tile_overrides_uq ON aac_tile_overrides (owner_id, tile_key)');
await db.query('ALTER TABLE aac_tile_overrides ADD COLUMN IF NOT EXISTS updated_at timestamptz');
await call('POST', '/api/sync/ops', id, own, {
  ops: [{ type: 'upsert_setting', key: 'communicator_tile_overrides', value: JSON.stringify({ yes: { label_en: 'Y' }, no: { label_en: 'N' } }) }],
});
await call('POST', '/api/sync/ops', id, own, {
  ops: [{ type: 'upsert_setting', key: 'communicator_tile_overrides', value: JSON.stringify({ yes: { label_en: 'Y' } }) }],
});
const st1 = await (await worker.fetch(new Request('https://t.test/api/web-state', { headers: { 'X-AAC-User-Id': id, 'X-AAC-Install-Id': own } }), env, {})).json();
ok('removed tile override is deleted from web state', !Object.hasOwn(JSON.parse(st1.settings.communicator_tile_overrides || '{}'), 'no'), st1.settings.communicator_tile_overrides);
await call('POST', '/api/sync/ops', id, own, {
  ops: [{ type: 'upsert_setting', key: 'communicator_tile_overrides', value: '{}' }],
});
const st2 = await (await worker.fetch(new Request('https://t.test/api/web-state', { headers: { 'X-AAC-User-Id': id, 'X-AAC-Install-Id': own } }), env, {})).json();
ok('clearing all tile overrides leaves none behind', !st2.settings.communicator_tile_overrides, st2.settings.communicator_tile_overrides);

console.log(bad ? 'FAILED' : 'ALL PASSED');
process.exit(bad ? 1 : 0);
