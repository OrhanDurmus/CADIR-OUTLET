import assert from 'node:assert/strict';
import { createHmac, randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { createClient } from '@supabase/supabase-js';
import { chromium } from 'playwright';

const config = JSON.parse(await readFile(process.argv[2], 'utf8'));
const endpoint = new URL(config.API_URL);
assert.ok(['127.0.0.1', 'localhost'].includes(endpoint.hostname), 'An isolated local Supabase is required');
const publicKey = config.ANON_KEY || config.PUBLISHABLE_KEY;
const serviceKey = config.SERVICE_ROLE_KEY || config.SECRET_KEY;
const supportEmail = process.env.CADIR_QA_SUPPORT_EMAIL || 'qa-support@example.com';
const changedEmail = 'qa-changed@example.com';
assert.ok(publicKey && serviceKey, 'Local public and fixture keys are required');
const auth = { autoRefreshToken: false, persistSession: false, detectSessionInUrl: false };
const client = (key = publicKey) => createClient(endpoint.origin, key, { auth });
const fixture = client(serviceKey);
const anonymous = client();
const password = 'Local-QA-only-' + randomUUID();

function ok({ data, error }, label) {
  assert.ok(!error, label + (error ? ' · ' + error.message : ''));
  return data;
}

async function signIn(email) {
  const api = client();
  ok(await api.auth.signInWithPassword({ email, password }), 'Sign in');
  return api;
}

async function person() {
  const email = randomUUID() + '@example.com';
  const { user } = ok(await fixture.auth.admin.createUser({ email, password, email_confirm: true }), 'Create synthetic account');
  return { email, id: user.id, api: await signIn(email) };
}

async function elevate(api) {
  const factor = ok(await api.auth.mfa.enroll({ factorType: 'totp' }), 'Enroll TOTP');
  const challenge = ok(await api.auth.mfa.challenge({ factorId: factor.id }), 'Challenge TOTP');
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  const bits = [...factor.totp.secret].map(char => alphabet.indexOf(char).toString(2).padStart(5, '0')).join('');
  const secret = Buffer.from(bits.match(/.{8}/g).map(byte => parseInt(byte, 2)));
  const counter = Buffer.alloc(8);
  counter.writeBigUInt64BE(BigInt(Math.floor(Date.now() / 30000)));
  const digest = createHmac('sha1', secret).update(counter).digest();
  const code = String((digest.readUInt32BE(digest.at(-1) & 15) & 0x7fffffff) % 1000000).padStart(6, '0');
  ok(await api.auth.mfa.verify({ factorId: factor.id, challengeId: challenge.id, code }), 'Verify TOTP');
}

const [admin, staff, customer] = await Promise.all([person(), person(), person()]);
ok(await fixture.from('business_admins').insert({ user_id: admin.id }), 'Assign full administrator role');
ok(await fixture.from('business_staff').insert({
  user_id: staff.id, email: staff.email, permissions: ['branding'], created_by: admin.id
}), 'Assign branding staff role');
ok(await fixture.from('app_content').insert({ id: true }), 'Create isolated content row');
const adminAal2 = await signIn(admin.email);
await Promise.all([elevate(adminAal2), elevate(staff.api)]);
const update = (api, patch) => api.from('app_content').update(patch).eq('id', true).select('contact_email,contact_phone');
const read = async () => ok(await anonymous.from('app_content').select('contact_email,contact_phone,announcement').eq('id', true).single(), 'Read without a session');

assert.equal(ok(await update(adminAal2, { contact_email: supportEmail }), 'AAL2 admin can save the temporary address')[0].contact_email, supportEmail);
console.log('PASS full AAL2 administrator can save the temporary address');
for (const [label, api] of [['anonymous', anonymous], ['customer', customer.api], ['AAL1 administrator', admin.api], ['AAL2 branding staff', staff.api]]) {
  for (const patch of [{ contact_email: changedEmail }, { contact_phone: '123456789' }]) {
    const result = await update(api, patch);
    assert.ok(result.error || result.data.length === 0, label + ' must not save support contact');
    if (api === staff.api) assert.equal(result.error?.code, '42501');
  }
  const row = await read();
  assert.equal(row.contact_email, supportEmail);
  assert.equal(row.contact_phone, null);
  console.log('PASS ' + label + ' cannot change email or phone');
}
ok(await update(staff.api, { announcement: 'Synthetic branding update' }), 'Branding staff can still edit announcements');
assert.equal((await read()).announcement, 'Synthetic branding update');
console.log('PASS unrelated branding write remains permitted');

const assets = new Map([
  ['/hesap-silme.html', ['text/html', await readFile('hesap-silme.html')]],
  ['/scripts/account-deletion-help.js', ['text/javascript', await readFile('scripts/account-deletion-help.js')]],
  ['/app-config.js', ['text/javascript', 'window.cadirConfig = ' + JSON.stringify({ url: endpoint.origin, key: publicKey }) + ';']]
]);
const server = createServer((request, response) => {
  const asset = assets.get(request.url);
  if (!asset) return response.writeHead(404).end();
  response.writeHead(200, { 'Content-Type': asset[0] }).end(asset[1]);
});
await new Promise((resolve, reject) => server.once('error', reject).listen(0, '127.0.0.1', resolve));
let browser;
try {
  browser = await chromium.launch({ executablePath: process.env.CADIR_CHROMIUM_PATH });
  const page = await browser.newPage();
  const contact = page.getByRole('link', { name: 'Hesap silme talebi e-postası aç' });
  const publicRequest = page.waitForRequest(request => request.url().startsWith(endpoint.origin + '/rest/v1/app_content?'));
  await page.goto('http://127.0.0.1:' + server.address().port + '/hesap-silme.html');
  await contact.waitFor();
  assert.equal((await (await publicRequest).allHeaders()).authorization, undefined);
  const href = new URL(await contact.getAttribute('href'));
  assert.equal(href.protocol, 'mailto:');
  assert.equal(decodeURIComponent(href.pathname), supportEmail);
  assert.equal(href.searchParams.get('subject'), 'Çadır Outlet hesap silme talebi');
  console.log('PASS signed-out Chromium read the address from the QA API');
  ok(await update(adminAal2, { contact_email: changedEmail }), 'Update support address');
  await page.reload();
  await contact.waitFor();
  assert.equal(decodeURIComponent(new URL(await contact.getAttribute('href')).pathname), changedEmail);
  ok(await update(adminAal2, { contact_email: supportEmail }), 'Restore temporary QA address');
  await page.reload();
  await contact.waitFor();
  assert.equal(decodeURIComponent(new URL(await contact.getAttribute('href')).pathname), supportEmail);
  console.log('PASS the contact link follows admin changes without rebuilding assets');
} finally {
  await browser?.close();
  await new Promise(resolve => server.close(resolve));
}
