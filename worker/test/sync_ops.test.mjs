// Saving changes: in order, stopping at the first failure, and "reset all".
import worker from '../index.js';
import { env, db, api } from './harness.mjs';
let bad = 0;
const ok = (n, c, x = '') => { console.log(`${c ? 'PASS' : 'FAIL'} ${n}`, c ? '' : JSON.stringify(x)); if (!c) bad++; };
const T = {
  aac_custom_items: 'id bigint, payload jsonb, PRIMARY KEY (owner_id, id)',
  aac_categories: 'id bigint, payload jsonb, PRIMARY KEY (owner_id, id)',
  aac_intention_categories: 'intention text, category_id bigint, sort_order int, is_visible int, PRIMARY KEY (owner_id, intention, category_id)',
  aac_item_categories: 'tile_key text, category_id int, sort_order int DEFAULT 0, PRIMARY KEY (owner_id, tile_key, category_id)',
  aac_context_expressions: 'tile_key text, intention text, payload jsonb, PRIMARY KEY (owner_id, tile_key, intention)',
  aac_favorites: 'tile_key text, sort_order int, created_at bigint, default_intention text, PRIMARY KEY (owner_id, tile_key)',
  aac_folders: 'id bigint, payload jsonb, PRIMARY KEY (owner_id, id)',
  aac_folder_items: 'folder_id bigint, tile_key text, sort_order int, added_at bigint, PRIMARY KEY (owner_id, folder_id, tile_key)',
  aac_tile_prefs: 'tile_key text, payload jsonb, PRIMARY KEY (owner_id, tile_key)',
  aac_tile_overrides: 'tile_key text, payload jsonb, PRIMARY KEY (owner_id, tile_key)',
  aac_settings: 'key text, value text, PRIMARY KEY (owner_id, key)',
};
for (const [t, cols] of Object.entries(T)) await db.query(`CREATE TABLE ${t} (owner_id text, updated_at timestamptz, ${cols})`);
await db.query(`CREATE TABLE IF NOT EXISTS aac_shared_library (id serial PRIMARY KEY, owner_id text, label_am text, label_en text, image_path text,
  audio_am_path text, intention text, category_slug text, communicator_category text, created_at bigint)`);
await api('GET', '/api/auth/me');

// Ten new devices on one network: each owns its ID at once, so none hits the claim limit.
const net = { 'CF-Connecting-IP': '9.9.9.9' };
const opened = [];
let dev;
for (let i = 0; i < 10; i++) {
  const install = String(i).repeat(32);
  const r = await api('POST', '/api/user/new', null, null, { ...net, 'X-AAC-Install-Id': install });
  dev = { ...net, 'X-AAC-User-Id': r.body.id, 'X-AAC-Install-Id': install };
  opened.push((await api('GET', '/api/web-state', null, null, dev)).status);
}
ok('10 new devices on one network all open', opened.every((s) => s === 200), opened);
ok('another installation is still refused', (await api('GET', '/api/web-state', null, null, { ...dev, 'X-AAC-Install-Id': 'f'.repeat(32) })).status === 403);

const sync = (ops) => api('POST', '/api/sync/ops', { ops }, null, dev);
const state = async () => (await api('GET', '/api/web-state', null, null, dev)).body;
const fav = (k, i) => ({ type: 'upsert_favorite', favorite: { tile_key: k, sort_order: i, created_at: 1 } });

const part = await sync([fav('a', 0), fav('b', 1), { type: 'upsert_custom_item', item: { id: 'not a number' } }, fav('c', 2)]);
ok('stops at the first change that fails', part.status === 500 && part.body.applied === 2 && part.body.failed_at === 2, part);
ok('no database text in the answer', !/neon|syntax|integer/i.test(JSON.stringify(part.body)), part.body);
ok('changes before it are saved, later ones are not', (await state()).favorites.map((f) => f.tile_key).join() === 'a,b');

ok('other changes are saved', (await sync([
  fav('c', 2),
  { type: 'set_favorite_order', ordered_keys: ['c', 'a', 'b'] },
  { type: 'set_item_categories', tile_key: 'x', category_ids: [1, 2, 3] },
  { type: 'set_item_categories', tile_key: 'x', category_ids: [3, 4, 4] },
  { type: 'upsert_custom_item', item: { id: 7, label_am: 'x' } },
  { type: 'upsert_custom_item', item: { id: 8, label_am: 'y' } },
  fav('custom:7', 9),
  { type: 'upsert_folder', folder: { id: 5, name_am: 'f' } },
  { type: 'add_folder_item', item: { folder_id: 5, tile_key: 'custom:7' } },
  { type: 'add_folder_item', item: { folder_id: 5, tile_key: 'custom:8' } },
  { type: 'delete_custom_item', id: 7 },
  { type: 'upsert_setting', key: 'communicator_tile_overrides', value: '{"yes":{"label_en":"Y"}}' },
  { type: 'upsert_setting', key: 'text_size', value: '2' },
  { type: 'upsert_setting', key: 'edit_pin', value: '1234' },
])).status === 200);
const s1 = await state();
ok('favorite order', s1.favorites.sort((a, b) => a.sort_order - b.sort_order).map((f) => f.tile_key).join() === 'c,a,b', s1.favorites);
const cats = (await db.query("SELECT category_id FROM aac_item_categories WHERE tile_key = 'x' ORDER BY 1")).rows.map((r) => Number(r.category_id));
ok('item categories are replaced', cats.join() === '3,4', cats);
ok('deleted word is gone everywhere', s1.custom_items.length === 1 && s1.folder_items.map((f) => f.tile_key).join() === 'custom:8', s1);

await db.query("INSERT INTO aac_favorites (owner_id, tile_key, sort_order, created_at) VALUES ('UA_OTHER', 'z', 0, 1)");
await sync([{ type: 'delete_folder', id: 5 }]);
const s2 = await state();
ok('deleted folder is gone with its tiles', s2.folders.length === 0 && s2.folder_items.length === 0);
ok('reset is accepted', (await sync([{ type: 'reset_all' }])).status === 200);
const s3 = await state();
ok('reset clears the tiles', s3.favorites.length === 0 && s3.custom_items.length === 0 && !s3.settings.communicator_tile_overrides && !s3.settings.text_size, s3);
ok('reset keeps the caregiver PIN', s3.settings.edit_pin === '1234', s3.settings);
ok('reset leaves other people alone', (await db.query("SELECT 1 FROM aac_favorites WHERE owner_id = 'UA_OTHER'")).rows.length === 1);

const share = (b) => api('POST', '/api/library', { label_am: 'ቃል', ...b }, null, dev);
ok('outside picture links are refused', (await share({ image_path: 'https://evil.test/a.png' })).status === 400);
ok('web pages as pictures are refused', (await share({ image_path: 'data:text/html,x' })).status === 400);
ok('our own files are accepted', (await share({ image_path: '/api/media/images/ab-1.png', audio_am_path: 'https://t.test/api/media/audio/x.mp3' })).status === 201);
const app = await share({ image_path: 'symbols/water.png', created_at: 'abc' });
ok('app pictures are accepted, a wrong date is replaced', app.status === 201 && app.body.item.created_at > 1e12, app);
ok('very long text is refused', (await share({ label_am: 'x'.repeat(201) })).status === 400);

console.log(bad ? 'FAILED' : 'ALL PASSED');
process.exit(bad ? 1 : 0);
