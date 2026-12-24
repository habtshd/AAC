import { api, db } from './harness.mjs';
let bad = 0;
const ok = (n, c, x = '') => { console.log(`${c ? 'PASS' : 'FAIL'} ${n}`, c ? '' : x); if (!c) bad++; };

let CNT=0; const of=globalThis.fetch; globalThis.fetch=async(...a)=>{CNT++;return of(...a)};
let r = await api('POST', '/api/auth/register', { phone: '0911000001', pin: 'adminpin1', display_name: 'Owner', admin_code: 'BOOT-1234' });
const tok = r.body.token;
ok('admin bootstrap', !!tok, JSON.stringify(r.body));
for (const t of ['aac_categories','aac_context_expressions','aac_custom_items','aac_favorites','aac_folder_items','aac_folders','aac_intention_categories','aac_item_categories','aac_settings','aac_tile_overrides','aac_tile_prefs']) {
  await db.query(`CREATE TABLE IF NOT EXISTS ${t} (owner_id text)`);
}
await db.query('CREATE TABLE IF NOT EXISTS aac_shared_library (owner_id text, image_path text)');
for (const id of ['UA0001', 'UA0002', 'UA0003']) {
  await db.query('INSERT INTO aac_users (id, seq, created_at) VALUES ($1, $2, $3)', [id, Number(id.slice(2)), Date.now()]);
}
for (const id of ['UA0001', 'UA0002']) await db.query('INSERT INTO aac_favorites (owner_id) VALUES ($1)', [id]);
await db.query("INSERT INTO aac_settings (owner_id) VALUES ('UA0003')"); // opened the app, saved nothing
CNT=0;
let done = 0; // one device per call, like the admin portal's loop
for (let i = 0; i < 10; i++) {
  r = await api('POST', '/api/admin/devices/convert-all', {}, tok);
  done += r.body.converted;
  if (!r.body.remaining) break;
}
console.log('subrequests',CNT,JSON.stringify(r.body));
ok('converts the 2 with data', r.status === 200 && done === 2 && r.body.remaining === 0, JSON.stringify(r.body));
r = await api('POST', '/api/admin/devices/convert-all', {}, tok);
ok('idempotent', r.body.converted === 0 && r.body.remaining === 0, JSON.stringify(r.body));
const n = (await db.query("SELECT count(*)::int AS n FROM aac_accounts WHERE auto_created")).rows[0].n;
ok('empty browser gets no account', n === 2, String(n));
r = await api('POST', '/api/admin/devices/convert-all', {}, null);
ok('needs auth', r.status === 401 || r.status === 403);
console.log(bad ? 'FAILED' : 'ALL PASSED');
process.exit(bad ? 1 : 0);
