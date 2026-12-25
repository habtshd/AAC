import { api, db, env } from './harness.mjs';
let fails = 0;
const ok = (name, cond, extra) => { if (cond) console.log('PASS', name); else { fails++; console.log('FAIL', name, extra ?? ''); } };
const DAY = 86400000;

let r = await api('POST', '/api/auth/register', { phone: '0911000001', pin: 'adminpin1', display_name: 'Owner', admin_code: 'BOOT-1234' });
const owner = r.body.token;
r = await api('POST', '/api/auth/register', { phone: '0922000002', pin: 'carepin22', display_name: 'Selam' });
const cg = r.body.token;
const id = r.body.account.id;
const plan = async (token) => (await api('GET', '/api/auth/plan', null, token)).body;
const age = (days) => db.query('UPDATE aac_accounts SET created_at = $1 WHERE id = $2', [Date.now() - days * DAY, id]);

ok('needs sign in', (await api('GET', '/api/auth/plan')).status === 401);
ok('admin', (await plan(owner)).plan === 'admin');
let p = await plan(cg);
ok('new account is free with 30 days', p.plan === 'free' && p.free_days_left === 30, JSON.stringify(p));
await age(29);
p = await plan(cg);
ok('day 29: 1 day left', p.plan === 'free' && p.free_days_left === 1, JSON.stringify(p));
await age(31);
p = await plan(cg);
ok('day 31: free ended', p.plan === 'free_ended' && p.free_days_left === 0, JSON.stringify(p));
await db.query('INSERT INTO aac_user_subs (account_id, cycle, started_at, expires_at, updated_at) VALUES ($1, $2, $3, $4, $3)', [id, 'yearly', Date.now(), Date.now() + 100 * DAY]);
p = await plan(cg);
ok('paid is pro', p.plan === 'pro' && p.cycle === 'yearly' && p.paid_until > Date.now(), JSON.stringify(p));
await db.query('UPDATE aac_user_subs SET expires_at = $1 WHERE account_id = $2', [Date.now() - DAY, id]);
ok('expired payment falls back', (await plan(cg)).plan === 'free_ended');

// ---- voice packs follow the same plan (storage faked: always finds the object)
env.NEON_S3_ENDPOINT = 'https://s3.fake';
const database = globalThis.fetch;
globalThis.fetch = async (url, init) =>
  String(url).startsWith('https://s3.fake') ? new Response('{"files":[]}') : database(url, init);
const manifest = async () => (await api('GET', '/api/voice-packs/en_female/manifest', null, cg)).status;
ok('free plan (trial over) cannot download voices', (await manifest()) === 403);
const trial = (await api('POST', '/api/auth/register', { phone: '0955000005', pin: 'carepin55', display_name: 'Trial' })).body.token;
ok('a trial account can use the voices', (await api('GET', '/api/voice-packs/en_female/manifest', null, trial)).status === 200);
await db.query('UPDATE aac_user_subs SET expires_at = $1 WHERE account_id = $2', [Date.now() + DAY, id]);
ok('paying caregiver can download voices', (await manifest()) === 200);

// ---- PRO granted in the admin portal to an automatic device account, whose
// "device:<id>" phone is one character longer than the subscription column.
const dev = (await api('POST', '/api/auth/register', { phone: '0966000006', pin: 'carepin66', display_name: 'Device' })).body;
await db.query('UPDATE aac_accounts SET phone = $1, created_at = $2 WHERE id = $3', ['device:ac3c9b43b77ba5', Date.now() - 60 * DAY, dev.account.id]);
const grant = (token) => api('POST', `/api/admin/users/${dev.account.id}/subscription`, { action: 'grant_pro', plan: 'pro_monthly', days: 30 }, token);
ok('a caregiver cannot grant PRO', (await grant(cg)).status === 403);
r = await grant(owner);
ok('owner grants PRO to a device account', r.status === 200, JSON.stringify(r.body));
p = await plan(dev.token);
ok('granted device account is pro', p.plan === 'pro', JSON.stringify(p));

console.log(fails ? `${fails} FAILED` : 'ALL PASSED');
process.exit(fails ? 1 : 0);
