import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHmac, randomBytes, randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { setTimeout as delay } from 'node:timers/promises';
import { createClient } from '@supabase/supabase-js';
import sharp from 'sharp';

const config = JSON.parse(await readFile(process.argv[2], 'utf8'));
const url = new URL(config.API_URL);
assert.ok(['127.0.0.1', 'localhost'].includes(url.hostname));
const publicKey = config.ANON_KEY;
const serviceKey = config.SERVICE_ROLE_KEY;
const secret = process.env.CADIR_TEST_CLEANUP_SECRET;
assert.ok(publicKey && serviceKey && secret);
const options = { auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false } };
const client = (key = publicKey) => createClient(url.href, key, options);
const fixture = client(serviceKey);
const password = 'PlatformQA_' + randomBytes(18).toString('hex');
const tag = randomBytes(5).toString('hex');
const blob = await sharp({ create: { width: 8, height: 8, channels: 3, background: '#327fa8' } }).jpeg().toBuffer();

function ok(result, label) {
  assert.ok(!result.error, label + ' · ' + (result.error?.message || ''));
  return result.data;
}
async function person(name) {
  const email = name + '-' + tag + '@example.com';
  const { user } = ok(await fixture.auth.admin.createUser({
    email, password, email_confirm: true
  }), 'Create synthetic user');
  return { email, id: user.id };
}
async function signin(email, secretPassword = password) {
  const api = client();
  const data = ok(await api.auth.signInWithPassword({ email, password: secretPassword }), 'Sign in');
  return { api, token: data.session.access_token };
}
function totp(base32) {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  const bits = [...base32.toUpperCase().replace(/=+$/, '')].map(char =>
    alphabet.indexOf(char).toString(2).padStart(5, '0')).join('');
  const key = Buffer.from((bits.match(/[01]{8}/g) || []).map(byte => parseInt(byte, 2)));
  const counter = Buffer.alloc(8);
  counter.writeBigUInt64BE(BigInt(Math.floor(Date.now() / 30000)));
  const digest = createHmac('sha1', key).update(counter).digest();
  return String((digest.readUInt32BE(digest.at(-1) & 15) & 0x7fffffff) % 1000000).padStart(6, '0');
}
async function elevate(session) {
  const factor = ok(await session.api.auth.mfa.enroll({ factorType: 'totp' }), 'Enroll TOTP');
  const challenge = ok(await session.api.auth.mfa.challenge({ factorId: factor.id }), 'Challenge');
  const result = ok(await session.api.auth.mfa.verify({
    factorId: factor.id, challengeId: challenge.id, code: totp(factor.totp.secret)
  }), 'Verify TOTP');
  session.token = result.access_token;
  await session.api.realtime.setAuth(session.token);
}
async function invoke(name, { token, method = 'POST', headers = {}, body } = {}) {
  return fetch(new URL('/functions/v1/' + name, url), {
    method,
    headers: { apikey: publicKey, ...(token ? { Authorization: 'Bearer ' + token } : {}),
      'Content-Type': 'application/json', ...headers },
    body: body && JSON.stringify(body),
    signal: AbortSignal.timeout(30000)
  });
}
async function reply(name, args, status) {
  const response = await invoke(name, args);
  const data = await response.text();
  assert.equal(response.status, status, name + ' · ' + data.slice(0, 220));
  return data.startsWith('{') ? JSON.parse(data) : data;
}

const [admin, owner] = await Promise.all([person('administrator'), person('customer')]);
ok(await fixture.from('business_admins').insert({ user_id: admin.id }), 'Seed admin access');
const low = await signin(admin.email);
const high = await signin(admin.email);
const customer = await signin(owner.email);
await elevate(high);

let failed = 0;
let passed = 0;
async function check(label, task) {
  try {
    await task();
    passed++;
    console.log('PASS ' + label);
  } catch (error) {
    failed++;
    console.error('FAIL ' + label + ' · ' + error.message);
  }
}

await check('admin-create-staff checks MFA and handles creation, duplicate, password reset and removal', async () => {
  const name = 'qa-' + tag;
  const body = { action: 'create', username: name, password, permissions: ['shipments'] };
  await reply('admin-create-staff', { body }, 401);
  await reply('admin-create-staff', { body, token: low.token }, 403);
  await reply('admin-create-staff', { body, token: customer.token }, 403);
  const staff = await reply('admin-create-staff', { token: high.token, body }, 201);
  assert.equal(staff.username, name);
  await reply('admin-create-staff', { token: high.token, body }, 409);
  const email = name + '@staff.invalid';
  const before = await signin(email);
  const replacement = password + '-rotated';
  await reply('admin-create-staff', { token: high.token, body: {
    action: 'set-password', user_id: staff.user_id, password: replacement
  } }, 200);
  assert.ok((await client().auth.signInWithPassword({ email, password })).error);
  const after = await signin(email, replacement);
  assert.deepEqual(ok(await after.api.rpc('get_business_staff_access'), 'Stored staff permissions'), ['shipments']);
  await reply('admin-create-staff', { token: high.token, body: { action: 'remove', user_id: staff.user_id } }, 200);
  assert.ok((await fixture.auth.admin.getUserById(staff.user_id)).error, 'Managed Auth account is removed');
  assert.ok((await before.api.rpc('get_business_staff_access')).error, 'Previous account session is inactive');
});

await check('Preview functions are dry runs and cleanup removes only eligible synthetic objects', async () => {
  const cleanupHeaders = { 'x-cleanup-secret': secret };
  await reply('photo-cleanup', { method: 'GET', headers: cleanupHeaders }, 405);
  await reply('photo-cleanup', {}, 401);
  await reply('photo-cleanup-preview', { token: customer.token }, 401);
  await reply('photo-retention-preview', { token: customer.token }, 403);

  ok(await fixture.from('business_settings').insert({ id: true, photo_retention_days: 0 }), 'Test retention setting');
  ok(await fixture.from('payment_methods').insert({ code: 'BİM alışveriş kartı', label: 'Synthetic method' }), 'Test payment type');
  ok(await fixture.from('clothing_categories').insert({ code: 'women', label: 'Synthetic category',
    unit_price: 100, sort_order: 0 }), 'Test category');
  const request = randomUUID();
  const paid = [owner.id, request, 'women', randomUUID() + '.jpg'].join('/');
  const aged = [owner.id, randomUUID(), 'women', randomUUID() + '.jpg'].join('/');
  const fresh = [owner.id, randomUUID(), 'women', randomUUID() + '.jpg'].join('/');
  for (const path of [paid, aged, fresh]) {
    ok(await customer.api.storage.from('garment-photos').upload(path, blob, { contentType: 'image/jpeg' }), 'Upload synthetic photo');
  }
  const shipment = ok(await customer.api.rpc('submit_photo_shipment', { p_request: request,
    p_address: null, p_payment: 'BİM alışveriş kartı', p_items: { women: 10 }, p_counts: { women: 1 },
    p_photos: { women: [paid] } }), 'Create retention shipment');
  ok(await high.api.rpc('admin_upsert_shipment_operation', { p_operation: {
    shipment_id: shipment, stage: 'completed', actual_items: { women: 10 },
    payment_status: 'paid', payment_reference: '00000000'
  } }), 'Mark synthetic shipment as paid');

  execFileSync('docker', ['exec', 'supabase_db_cadir-migration-check', 'psql', '-U',
    'postgres', '-v', 'ON_ERROR_STOP=1', '-c',
    "update storage.objects set created_at=now()-interval '49 hours' where bucket_id='garment-photos' and name='" + aged + "'"],
  { stdio: 'ignore' });
  const preview = await reply('photo-cleanup-preview', { token: serviceKey }, 200);
  assert.equal(preview.mode, 'dry-run');
  assert.equal(preview.paid_candidates, 1);
  assert.equal(preview.abandoned_candidates, 1);
  assert.equal(preview.deleted, 0);
  const paidPreview = await reply('photo-retention-preview', { token: serviceKey }, 200);
  assert.equal(paidPreview.eligible_in_batch, 1);
  assert.equal(paidPreview.deleted, 0);
  for (const path of [paid, aged, fresh]) {
    ok(await fixture.storage.from('garment-photos').download(path), 'Dry run preserves object');
  }
  const result = await reply('photo-cleanup', { headers: cleanupHeaders }, 200);
  assert.deepEqual(result, { abandoned_deleted: 1, retention_deleted: 1, failed: 0 });
  for (const path of [paid, aged]) assert.ok((await fixture.storage.from('garment-photos').download(path)).error);
  ok(await fixture.storage.from('garment-photos').download(fresh), 'Fresh upload remains');
  const row = ok(await fixture.from('shipment_photos').select('deleted_at')
    .eq('shipment_id', shipment).single(), 'Retention marker');
  assert.ok(row.deleted_at);
  assert.deepEqual(await reply('photo-cleanup', { headers: cleanupHeaders }, 200),
    { abandoned_deleted: 0, retention_deleted: 0, failed: 0 });
});

function subscribe(api, received) {
  const channel = api.channel('cadir:finance', { config: { private: true } });
  const status = new Promise(resolve => {
    const timer = setTimeout(() => resolve('NO_STATUS'), 12000);
    channel.on('broadcast', { event: 'changed' }, message => received.push(message.payload))
      .subscribe(state => {
        if (['SUBSCRIBED', 'CHANNEL_ERROR', 'TIMED_OUT'].includes(state)) {
          clearTimeout(timer);
          resolve(state);
        }
      });
  });
  return { channel, status };
}
async function until(predicate, label) {
  for (let n = 0; n < 60; n++) {
    if (predicate()) return;
    await delay(150);
  }
  assert.fail(label);
}

function assertNotificationOnly(messages) {
  for (const payload of messages) {
    assert.ok(payload && typeof payload === 'object');
    assert.ok(Object.keys(payload).every(key => key === 'id'), 'No database row fields in a broadcast');
    if (payload.id !== undefined) {
      assert.match(payload.id, /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i,
        'Realtime adds its own message ID');
    }
  }
}

await check('Private Realtime notifications respect AAL, refresh current finance data and survive reconnect', async () => {
  const received = [];
  const unauthorized = [];
  const connections = [
    [low.api, subscribe(low.api, unauthorized)],
    [customer.api, subscribe(customer.api, unauthorized)],
    [high.api, subscribe(high.api, received)]
  ];
  const [lowStatus, customerStatus, highStatus] = await Promise.all(connections.map(([, value]) => value.status));
  assert.notEqual(lowStatus, 'SUBSCRIBED', 'AAL1 join must be denied');
  assert.notEqual(customerStatus, 'SUBSCRIBED', 'Customer join must be denied');
  assert.equal(highStatus, 'SUBSCRIBED', 'AAL2 join');
  const finance = ok(await high.api.from('business_finance_entries').insert({
    entry_type: 'expense', description: 'Realtime synthetic expense', total_amount: 8
  }).select('id').single(), 'Send first finance notification');
  await until(() => received.length === 1, 'First broadcast was not delivered');
  assertNotificationOnly(received);
  assert.deepEqual(unauthorized, []);

  await high.api.removeChannel(connections[2][1].channel);
  await high.api.realtime.disconnect();
  ok(await high.api.from('business_finance_entries').update({ paid_amount: 3 }).eq('id', finance.id), 'Update while disconnected');
  const rejoined = subscribe(high.api, received);
  assert.equal(await rejoined.status, 'SUBSCRIBED', 'Reconnect and rejoin');
  assert.equal(ok(await high.api.from('business_finance_entries').select('paid_amount').eq('id', finance.id)
    .single(), 'Refresh authoritative data after reconnect').paid_amount, 3);
  ok(await high.api.from('business_finance_entries').update({ paid_amount: 6 }).eq('id', finance.id), 'Update after reconnect');
  await until(() => received.length === 2, 'Post-reconnect broadcast was not delivered');
  assertNotificationOnly(received);
  assert.deepEqual(unauthorized, []);
  await high.api.removeChannel(rejoined.channel);
});
await Promise.all([high, low, customer].map(async ({ api }) => {
  await api.removeAllChannels();
  await api.realtime.disconnect();
}));

console.log(JSON.stringify({ passed, failed }));
process.exitCode = Number(failed > 0);
