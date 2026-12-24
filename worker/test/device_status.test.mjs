// Opening the app must not create an account for a device with nothing saved.
import { api, db } from './harness.mjs';
let bad = 0;
const ok = (n, c, x = '') => { console.log(`${c ? 'PASS' : 'FAIL'} ${n}`, c ? '' : x); if (!c) bad++; };

await api('POST', '/api/auth/register', { phone: '0911000001', pin: 'adminpin1', display_name: 'Owner', admin_code: 'BOOT-1234' });
for (const t of ['aac_categories','aac_context_expressions','aac_custom_items','aac_favorites','aac_folder_items','aac_folders','aac_intention_categories','aac_item_categories','aac_settings','aac_tile_overrides','aac_tile_prefs']) {
  await db.query(`CREATE TABLE IF NOT EXISTS ${t} (owner_id text)`);
}
await db.query('CREATE TABLE IF NOT EXISTS aac_shared_library (owner_id text, image_path text)');
await db.query('INSERT INTO aac_users (id, seq, created_at) VALUES ($1, 1, $2)', ['UA0001', Date.now()]);
await db.query("INSERT INTO aac_settings (owner_id) VALUES ('UA0001')");

const accounts = async () => (await db.query('SELECT count(*)::int AS n FROM aac_accounts WHERE auto_created')).rows[0].n;
const status = () => api('POST', '/api/device/status', undefined, null,
  { 'X-AAC-User-Id': 'UA0001', 'X-AAC-Install-Id': 'a'.repeat(32) });

let r = await status();
ok('empty device stays anonymous', r.status === 200 && r.body.state === 'none', JSON.stringify(r.body));
ok('no account created', (await accounts()) === 0);

await db.query("INSERT INTO aac_favorites (owner_id) VALUES ('UA0001')");
r = await status();
ok('device with data gets its account', r.body.state === 'pending', JSON.stringify(r.body));
await status();
ok('reopening reuses it', (await accounts()) === 1, String(await accounts()));
console.log(bad ? 'FAILED' : 'ALL PASSED');
process.exit(bad ? 1 : 0);
