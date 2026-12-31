// Guessing the current PIN from an open session is limited like signing in.
import { api, db } from './harness.mjs';
let bad = 0;
const ok = (n, c, x = '') => { console.log(`${c ? 'PASS' : 'FAIL'} ${n}`, c ? '' : JSON.stringify(x)); if (!c) bad++; };
const token = (await api('POST', '/api/auth/register', { phone: '0911000001', pin: 'adminpin1', display_name: 'Owner', admin_code: 'BOOT-1234' })).body.token;
const change = (old_pin) => api('POST', '/api/auth/change-pin', { old_pin, new_pin: 'newpin333' }, token);
const codes = [];
for (let i = 0; i < 6; i++) codes.push((await change('wrong' + i)).status);
ok('locked after 5 wrong PINs', codes.join() === '401,401,401,401,401,429', codes);
ok('the right PIN is refused while locked', (await change('adminpin1')).status === 429);
await db.query('UPDATE aac_accounts SET locked_until = 0');
ok('works again after the lock', (await change('adminpin1')).status === 200);
console.log(bad ? 'FAILED' : 'ALL PASSED');
process.exit(bad ? 1 : 0);
