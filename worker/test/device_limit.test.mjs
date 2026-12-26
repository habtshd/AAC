// One PRO account works on 2 devices.
import { api, db } from './harness.mjs';
let fails = 0;
const ok = (name, cond, extra) => { if (cond) console.log('PASS', name); else { fails++; console.log('FAIL', name, JSON.stringify(extra) ?? ''); } };
const DAY = 86400000;
const dev = (c, ua = 'Mozilla/5.0 (Windows NT 10.0) Chrome/140 Safari/537') => ({ 'X-AAC-Install-Id': c.repeat(32), 'User-Agent': ua });
const A = dev('a'), B = dev('b', 'Dart/3.9 (dart:io)'), C = dev('c'), D = dev('d');
const wait = () => new Promise((r) => setTimeout(r, 5));

const owner = (await api('POST', '/api/auth/register', { phone: '0911000001', pin: 'adminpin1', display_name: 'Owner', admin_code: 'BOOT-1234' })).body.token;
const reg = async (phone) => {
  const r = await api('POST', '/api/auth/register', { phone, pin: 'carepin22', display_name: 'Selam' });
  await db.query('UPDATE aac_accounts SET created_at = $1 WHERE id = $2', [Date.now() - 60 * DAY, r.body.account.id]);
  return r.body.account.id;
};
const login = async (phone, d, pin = 'carepin22') => (await api('POST', '/api/auth/login', { phone, pin }, null, d)).body.token;
const plan = async (t, d) => (await api('GET', '/api/auth/plan', null, t, d)).body;
const pro = (id) => db.query('INSERT INTO aac_user_subs (account_id, cycle, started_at, expires_at, updated_at) VALUES ($1, $2, $3, $4, $3)', [id, 'monthly', Date.now(), Date.now() + 90 * DAY]);

const phone = '0922000002';
const id = await reg(phone);
let [a, b, c] = [await login(phone, A), await login(phone, B), await login(phone, C)];
await plan(a, A); await plan(b, B); await plan(c, C);
ok('free accounts are not limited or recorded', (await api('GET', '/api/auth/devices', null, a, A)).body.devices.length === 0);
await pro(id);
ok('1st device is pro', (await plan(a, A)).plan === 'pro');
ok('2nd device is pro', (await plan(b, B)).plan === 'pro');
let p = await plan(c, C);
ok('3rd device is not pro and says why', p.plan === 'free_ended' && p.device_blocked === true && p.device_limit === 2, p);
ok('1st device keeps pro', (await plan(a, A)).plan === 'pro');
ok('3rd device can still use its account', (await api('GET', '/api/auth/me', null, c, C)).status === 200);
ok('billing tells the 3rd device it is blocked', (await api('GET', '/api/auth/billing/me', null, c, C)).body.device_blocked === true);
ok('billing is fine on the 1st', (await api('GET', '/api/auth/billing/me', null, a, A)).body.device_blocked === false);

let list = (await api('GET', '/api/auth/devices', null, a, A)).body;
ok('list shows both, marks this one', list.devices.length === 2 && list.devices[0].current && !list.devices[1].current && list.removals_left === 2, list);
ok('devices have readable names', list.devices[0].name === 'Chrome on Windows' && list.devices[1].name === 'Installed app', list.devices);
ok('installation IDs are never sent out', !JSON.stringify(list).includes('hash'));
const idOf = (name) => list.devices.find((d) => d.name === name)?.id;
ok('cannot remove the device in use', (await api('POST', `/api/auth/devices/${list.devices[0].id}/remove`, {}, a, A)).status === 400);

const other = await reg('0933000003');
const o = await login('0933000003', D);
ok('another account cannot remove it', (await api('POST', `/api/auth/devices/${idOf('Installed app')}/remove`, {}, o, D)).status === 404);
ok('signed out cannot list', (await api('GET', '/api/auth/devices')).status === 401);

let r = await api('POST', '/api/auth/device-check', {}, null, B);
ok('check: active device is not removed', r.body.removed === false, r.body);
r = await api('POST', `/api/auth/devices/${idOf('Installed app')}/remove`, {}, a, A);
ok('owner removes the 2nd device', r.status === 200 && r.body.devices.length === 1 && r.body.removals_left === 1, r.body);
ok('removed device is signed out', (await api('GET', '/api/auth/plan', null, b, B)).status === 401);
r = await api('POST', '/api/auth/device-check', {}, null, B);
ok('check: removed device is told to drop pro', r.body.removed === true && r.body.plan === 'free_ended', r.body);
ok('check: unknown device is untouched', (await api('POST', '/api/auth/device-check', {}, null, dev('e'))).body.removed === false);
ok('3rd device takes the free place', (await plan(c, C)).plan === 'pro');
await wait();
b = await login(phone, B);
ok('removed device can sign in again but gets no pro while full', (await plan(b, B)).device_blocked === true);

list = (await api('GET', '/api/auth/devices', null, a, A)).body;
r = await api('POST', `/api/auth/devices/${list.devices.find((d) => !d.current).id}/remove`, {}, a, A);
ok('second removal works', r.status === 200 && r.body.removals_left === 0, r.body);
ok('B is back', (await plan(b, B)).plan === 'pro');
list = (await api('GET', '/api/auth/devices', null, a, A)).body;
const bId = list.devices.find((d) => !d.current).id;
ok('third removal in 30 days is refused', (await api('POST', `/api/auth/devices/${bId}/remove`, {}, a, A)).status === 429);

r = await api('GET', `/api/admin/users/${id}`, null, owner);
ok('admin sees the devices', r.body.devices?.length === 2 && r.body.device_limit === 2, r.body.devices);
ok('a caregiver cannot use the admin removal', (await api('POST', `/api/admin/users/${id}/devices/${bId}/remove`, {}, a, A)).status === 403);
ok('admin can always remove', (await api('POST', `/api/admin/users/${id}/devices/${bId}/remove`, {}, owner)).status === 200);
ok('admin removing twice is 404', (await api('POST', `/api/admin/users/${id}/devices/${bId}/remove`, {}, owner)).status === 404);

// PIN change signs the others out, not this one.
await wait();
c = await login(phone, C);
await plan(c, C);
await wait();
r = await api('POST', '/api/auth/change-pin', { old_pin: 'carepin22', new_pin: 'newpin333' }, a, A);
ok('pin change returns a new session', r.status === 200 && !!r.body.token, r.body);
ok('this device stays signed in', (await plan(r.body.token, A)).plan === 'pro');
ok('the other device is signed out', (await api('GET', '/api/auth/me', null, c, C)).status === 401);
a = r.body.token;

// A place unused for 30 days goes to a new device.
await db.query("UPDATE aac_account_devices SET last_seen_at = $1 WHERE account_id = $2 AND install_hash <> (SELECT install_hash FROM aac_account_devices WHERE account_id = $2 AND slot = 1 AND removed_at IS NULL)", [Date.now() - 31 * DAY, id]);
const d = await login(phone, D, 'newpin333');
ok('unused place is given to a new device', (await plan(d, D)).plan === 'pro');

// Many devices at the same moment, and one device asking many times at once.
await pro(other);
const many = ['1', '2', '3', '4', '5', '6'].map((x) => dev(x));
const tokens = []; for (const m of many) tokens.push(await login('0933000003', m));
const plans = await Promise.all(tokens.map((t, i) => plan(t, many[i])));
ok('6 devices at once: exactly 2 are pro', plans.filter((x) => x.plan === 'pro').length === 2, plans.map((x) => x.plan));
const third = await reg('0944000004'); await pro(third);
const t3 = await login('0944000004', A);
const same = await Promise.all([1, 2, 3, 4, 5].map(() => plan(t3, A)));
ok('one device asking 5 times uses 1 place', same.every((x) => x.plan === 'pro') && (await db.query('SELECT count(*)::int c FROM aac_account_devices WHERE account_id = $1', [third])).rows[0].c === 1, same.map((x) => x.plan));
ok('an app that sends no ID keeps working', (await plan(t3)).plan === 'pro');

console.log(fails ? `${fails} FAILED` : 'ALL PASSED');
process.exit(fails ? 1 : 0);
