// Each account gets its own saved data on a shared browser.
import { api, db } from './harness.mjs';
let bad = 0;
const ok = (n, c, x = '') => { console.log(`${c ? 'PASS' : 'FAIL'} ${n}`, c ? '' : x); if (!c) bad++; };
for (const t of ['aac_categories','aac_custom_items','aac_intention_categories','aac_item_categories','aac_context_expressions','aac_favorites','aac_folders','aac_folder_items','aac_tile_prefs','aac_tile_overrides']) {
  await db.query(`CREATE TABLE IF NOT EXISTS ${t} (owner_id text, id bigint, tile_key text, payload jsonb, intention text, category_id bigint, sort_order int, is_visible int, created_at bigint, default_intention text, folder_id bigint, added_at bigint, updated_at timestamptz)`);
}
await db.query('CREATE UNIQUE INDEX ON aac_custom_items (owner_id, id)');
await db.query('CREATE TABLE IF NOT EXISTS aac_settings (owner_id text, key text, value text)');
await api('GET', '/api/auth/me');
const browser = 'a'.repeat(32);
const hdr = (user, install = browser) => ({ 'X-AAC-User-Id': user, 'X-AAC-Install-Id': install });
const u1 = (await api('POST', '/api/user/new', {}, null, { 'X-AAC-Install-Id': browser })).body.id;
const reg = async (phone, user, install) =>
  (await api('POST', '/api/auth/register', { phone, pin: '123456', display_name: phone, role: 'caregiver' }, null, hdr(user, install))).body.token;
const use = (token, user, install, prefer) => api('POST', '/api/device/use-account', prefer ? { prefer } : {}, token, hdr(user, install));
const add = (user, id, label, install) => api('POST', '/api/sync/ops', { ops: [{ type: 'upsert_custom_item', item: { id, label_am: label } }] }, null, hdr(user, install));
const tiles = async (user, install) => {
  const r = await api('GET', '/api/web-state', null, null, hdr(user, install));
  return r.status === 200 ? r.body.custom_items.map((i) => i.label_am).join() : r.status;
};

const a = await reg('0911111111', u1);
ok('first account keeps this browser\'s data', (await use(a, u1)).body.owner_id === u1);
await add(u1, 1, 'A-tile');

const b = await reg('0922222222', u1);
const rb = await use(b, u1);
const u2 = rb.body.owner_id;
ok('second account gets different data', rb.status === 200 && u2 && u2 !== u1, JSON.stringify(rb));
ok('second account starts without the first one\'s tiles', (await tiles(u2)) === '');
ok('browser can no longer open the first account\'s data', (await tiles(u1)) === 403);
await add(u2, 1, 'B-tile');
ok('asking again changes nothing', (await use(b, u2)).body.owner_id === u2);

ok('first account returns to its own data', (await use(a, u2, browser, u1)).body.owner_id === u1);
ok('and sees only its own tile', (await tiles(u1)) === 'A-tile', await tiles(u1));
ok('second account returns too', (await use(b, u1)).body.owner_id === u2 && (await tiles(u2)) === 'B-tile');

ok('asking for somebody else\'s data is ignored', (await use(b, u2, browser, u1)).body.owner_id === u2);
const phone = 'c'.repeat(32);
const u3 = (await api('POST', '/api/user/new', {}, null, { 'X-AAC-Install-Id': phone })).body.id;
const c = await reg('0933333333', u3, phone);
ok('another browser naming someone\'s ID does not get it', (await use(c, u1, phone)).body.owner_id === u3);
ok('signed out is refused', (await use(null, u1)).status === 401);

// A browser whose automatic account was never confirmed: its tiles stay.
const auto = 'd'.repeat(32);
const u4 = (await api('POST', '/api/user/new', {}, null, { 'X-AAC-Install-Id': auto })).body.id;
await add(u4, 1, 'kept', auto);
await db.query("INSERT INTO aac_accounts SELECT (jsonb_populate_record(x, '{\"id\":\"ACAUTO\",\"phone\":\"auto1\",\"auto_created\":true,\"must_confirm\":true}')).* FROM aac_accounts x LIMIT 1");
await db.query("UPDATE aac_users SET account_id = 'ACAUTO' WHERE id = $1", [u4]);
ok('unconfirmed automatic data goes to the person who signs in', (await use(c, u4, auto)).body.owner_id === u4 && (await tiles(u4, auto)) === 'kept');
console.log(bad ? 'FAILED' : 'ALL PASSED');
process.exit(bad ? 1 : 0);
