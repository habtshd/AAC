import { api } from './harness.mjs';
import fs from 'node:fs';
const out = new URL('../../test/fixtures/clinic/', import.meta.url).pathname;
const save = (n, v) => fs.writeFileSync(out + n + '.json', JSON.stringify(v, null, 1));
let r = await api('POST', '/api/auth/register', { phone: '0911000001', pin: 'adminpin1', display_name: 'Owner', admin_code: 'BOOT-1234' });
const owner = r.body.token;
await api('POST', '/api/admin/clinic-settings', { seat_price_birr: 1200, payment_instructions: 'Telebirr 0911 000 000 (Ethiopian AAC)' }, owner);
r = await api('POST', '/api/org/register', { organization: { name: 'ABC Clinical Center', email: 'abc@x.org', phone: '0911222333', address: 'Bole, Addis Ababa' }, admin: { full_name: 'Dr Hana Bekele', username: 'hana', email: 'hana@x.org', password: 'Password123' }, seats: 5 }, undefined);
const admin = r.body.token; const orgId = r.body.organization.id; const pay = r.body.payment.id;
save('overview_pending', (await api('GET', '/api/org/admin/overview', null, admin)).body);
save('billing_pending', (await api('GET', '/api/org/admin/billing', null, admin)).body);
save('me_pending', (await api('GET', '/api/org/me', null, admin)).body);
await api('POST', `/api/org/admin/billing/payments/${pay}/reference`, { reference: 'FT24ABC123', method: 'telebirr' }, admin);
await api('POST', `/api/admin/orgs/${orgId}/payments/${pay}`, { action: 'confirm' }, owner);
const seats = (await api('GET', '/api/org/admin/seats', null, admin)).body.seats;
const cgLogin = async (u) => (await api('POST', '/api/org/login', { identifier: u, password: 'CarePass123', as: 'caregiver' })).body;
const act = async (i, name, user) => (await api('POST', '/api/org/caregiver/activate', { full_name: name, username: user, code: seats[i].code, password: 'CarePass123' })).body;
await act(0, 'Sara Tesfaye', 'sara'); await act(1, 'Dawit Alemu', 'dawit');
const s2 = (await api('GET', '/api/org/admin/seats', null, admin)).body;
await api('POST', `/api/org/admin/members/${s2.seats[1].member.id}`, { action: 'suspend' }, admin);
{
  const sara = await cgLogin('sara');
  save('auth_me_caregiver', (await api('GET', '/api/auth/me', null, sara.token)).body);
  save('me_caregiver', (await api('GET', '/api/org/me', null, sara.token)).body);
  const { db } = await import('./harness.mjs');
  const keep = (await db.query('select next_billing_at from aac_orgs where id=$1', [orgId])).rows[0].next_billing_at;
  await db.query('update aac_orgs set next_billing_at=$2 where id=$1', [orgId, Date.now() - 20 * 86400000]);
  save('me_caregiver_blocked', (await api('GET', '/api/org/me', null, sara.token)).body);
  await db.query("update aac_orgs set next_billing_at=$2, status='active' where id=$1", [orgId, keep]);
}
save('seats', (await api('GET', '/api/org/admin/seats', null, admin)).body);
save('overview', (await api('GET', '/api/org/admin/overview', null, admin)).body);
save('billing', (await api('GET', '/api/org/admin/billing', null, admin)).body);
save('me', (await api('GET', '/api/org/me', null, admin)).body);
save('activity', (await api('GET', '/api/org/admin/activity?page=1&page_size=20', null, admin)).body);
// Independent caregiver billing (personal subscription).
{
  const u = (await api('POST', '/api/auth/register', { phone: '0922000002', pin: 'carepin22', display_name: 'Selam' })).body.token;
  save('billing_me_free', (await api('GET', '/api/auth/billing/me', null, u)).body);
  const co = await api('POST', '/api/auth/billing/checkout', { cycle: 'yearly' }, u);
  save('billing_me_open', co.body);
  const pid = co.body.open_payment.id;
  await api('POST', `/api/auth/billing/payments/${pid}/reference`, { reference: 'TB123456', method: 'telebirr' }, u);
  save('billing_me_submitted', (await api('GET', '/api/auth/billing/me', null, u)).body);
  await api('POST', `/api/admin/billing/payments/${pid}`, { action: 'confirm' }, owner);
  save('billing_me_active', (await api('GET', '/api/auth/billing/me', null, u)).body);
  save('admin_billing_payments', (await api('GET', '/api/admin/billing/payments', null, owner)).body);
  const u2 = (await api('POST', '/api/auth/register', { phone: '0933000003', pin: 'carepin33', display_name: 'Meron' })).body.token;
  const c2 = await api('POST', '/api/auth/billing/checkout', { cycle: 'monthly' }, u2);
  await api('POST', `/api/auth/billing/payments/${c2.body.open_payment.id}/reference`, { reference: 'CBE778899', method: 'cbe_transfer' }, u2);
  save('admin_billing_payments_pending', (await api('GET', '/api/admin/billing/payments', null, owner)).body);
  save('admin_clinic_settings', (await api('GET', '/api/admin/clinic-settings', null, owner)).body);
}
const acts = (await api('GET', '/api/org/admin/activity?page_size=100', null, admin)).body.entries.map(e=>e.action);
console.log([...new Set(acts)].join(' '));
process.exit(0);
