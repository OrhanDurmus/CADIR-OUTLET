import assert from 'node:assert/strict';
import { createHmac, randomBytes, randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { setTimeout as delay } from 'node:timers/promises';
import { createClient } from '@supabase/supabase-js';
import sharp from 'sharp';

const config = JSON.parse(await readFile(process.argv[2], 'utf8'));
const url = new URL(config.API_URL);
assert.ok(['127.0.0.1', 'localhost'].includes(url.hostname), 'Use an isolated local Supabase instance');
const publicKey = config.ANON_KEY || config.PUBLISHABLE_KEY;
const fixtureKey = config.SERVICE_ROLE_KEY || config.SECRET_KEY;
assert.ok(publicKey && fixtureKey, 'Local API keys are required');
const auth = { autoRefreshToken: false, persistSession: false, detectSessionInUrl: false };
const client = (key = publicKey) => createClient(url.href, key, { auth });
const fixture = client(fixtureKey);
const anon = client();
const password = 'Local-QA-only-' + randomBytes(12).toString('hex');
const code = randomBytes(5).toString('hex');
const photo = await sharp({ create: {
  width: 16, height: 16, channels: 3, background: '#2277aa'
} }).jpeg().toBuffer();

function ok(result, label) {
  assert.ok(!result.error, label + ' · ' + (result.error?.message || ''));
  return result.data;
}

async function hidden(query, label) {
  const { data, error } = await query;
  assert.ok(error || (Array.isArray(data) ? data.length === 0 : data === null), label);
}

let failed = 0;
let passed = 0;
async function check(label, operation) {
  try {
    await operation();
    passed++;
    console.log('PASS ' + label);
  } catch (error) {
    failed++;
    console.error('FAIL ' + label + ' · ' + error.message);
  }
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

async function login(email) {
  const api = client();
  const session = ok(await api.auth.signInWithPassword({ email, password }), 'Sign in').session;
  return { api, session };
}

async function person(label) {
  const email = label + '-' + code + '@example.com';
  const { user } = ok(await fixture.auth.admin.createUser({
    email, password, email_confirm: true
  }), 'Create synthetic ' + label);
  const { api, session } = await login(email);
  ok(await fixture.from('profiles').insert({ user_id: user.id, full_name: 'Fixture ' + label,
    phone: '0000000' }), 'Create synthetic profile');
  return { email, id: user.id, api, session };
}

const [admin, staff, payments, owner, other, removable, recovery] = await Promise.all(
  ['admin', 'staff', 'payments', 'customer', 'other', 'removable', 'recovery'].map(person));
const adminMfa = await login(admin.email);
const adminAal2 = adminMfa.api;
ok(await fixture.from('business_admins').insert({ user_id: admin.id }), 'Seed administrator');
ok(await fixture.from('business_staff').insert([
  { user_id: staff.id, email: staff.email, permissions: ['shipments'], created_by: admin.id },
  { user_id: payments.id, email: payments.email, permissions: ['payments'], created_by: admin.id }
]), 'Seed shipping and payments staff');
ok(await fixture.from('app_content').insert({ id: true }), 'Seed app content');
ok(await fixture.from('business_settings').insert({ id: true }), 'Seed business settings');
ok(await fixture.from('payment_methods').insert(['Banka havalesi', 'PTT havale'].map((name, index) => ({
  code: name, label: name, sort_order: index
}))), 'Seed payment methods');
ok(await fixture.from('clothing_categories').insert({ code: 'women', label: 'QA clothing',
  sort_order: 0, unit_price: 125 }), 'Seed clothing category');
ok(await fixture.from('business_finance_entries').insert({
  entry_type: 'expense', description: 'Synthetic QA only', total_amount: 10, created_by: admin.id
}), 'Seed finance fixture');
const bankBody = '0'.repeat(22);
const checksum = String(98n - BigInt(bankBody + '292700') % 97n).padStart(2, '0');
for (const user of [owner, removable]) {
  ok(await user.api.from('bank_recipients').insert({ account_holder: 'Synthetic Customer',
    iban: 'TR' + checksum + bankBody }), 'Create synthetic bank recipient');
}

async function elevate(api) {
  const factor = ok(await api.auth.mfa.enroll({ factorType: 'totp' }), 'Enroll TOTP');
  const challenge = ok(await api.auth.mfa.challenge({ factorId: factor.id }), 'Challenge TOTP');
  ok(await api.auth.mfa.verify({
    factorId: factor.id, challengeId: challenge.id, code: totp(factor.totp.secret)
  }), 'Verify TOTP');
}
await elevate(adminAal2);
const { api: paymentsAal2 } = await login(payments.email);
await elevate(paymentsAal2);
assert.equal(ok(await admin.api.auth.mfa.getAuthenticatorAssuranceLevel(), 'AAL1 session').currentLevel, 'aal1');
assert.equal(ok(await adminAal2.auth.mfa.getAuthenticatorAssuranceLevel(), 'AAL2 session').currentLevel, 'aal2');

const address = ok(await owner.api.from('addresses').insert({
  label: 'Fixture', city: 'Test', district: 'Test', address: 'Synthetic street'
}).select('id').single(), 'Create owner address').id;

const request = randomUUID();
const path = [owner.id, request, 'women', randomUUID() + '.jpg'].join('/');
ok(await owner.api.storage.from('garment-photos').upload(path, photo, { contentType: 'image/jpeg' }), 'Upload garment');
const shipmentPayload = { p_request: request, p_address: address, p_payment: 'Banka havalesi',
  p_items: { women: 10 }, p_counts: { women: 1 }, p_photos: { women: [path] } };
const shipment = ok(await owner.api.rpc('submit_photo_shipment', shipmentPayload), 'Create photo shipment');

await check('AAL1 administrator cannot read finance, customer PII or administrative RPC', async () => {
  await hidden(admin.api.from('business_finance_entries').select('total_amount'), 'AAL1 finance');
  await hidden(admin.api.from('profiles').select('phone').eq('user_id', owner.id), 'AAL1 profile');
  assert.ok((await admin.api.rpc('admin_shipment_operations')).error, 'AAL1 admin RPC');
  assert.ok((await admin.api.rpc('admin_list_business_staff')).error, 'AAL1 staff directory');
});
await check('AAL2 administrator reads finance, IBAN, customer profile and garment photo', async () => {
  assert.equal(ok(await adminAal2.from('business_finance_entries').select('total_amount'), 'AAL2 finance').length, 1);
  assert.equal(ok(await adminAal2.from('shipment_bank_recipients').select('iban')
    .eq('shipment_id', shipment), 'AAL2 IBAN').length, 1);
  assert.equal(ok(await adminAal2.from('profiles').select('phone').eq('user_id', owner.id), 'AAL2 profile').length, 1);
  ok(await adminAal2.storage.from('garment-photos').download(path), 'AAL2 garment');
});
await check('Shipping staff sees active shipment and photo, without protected financial columns or PII', async () => {
  assert.equal(ok(await staff.api.from('shipments').select('id').eq('id', shipment), 'Assigned shipment').length, 1);
  ok(await staff.api.storage.from('garment-photos').download(path), 'Staff garment');
  await hidden(staff.api.from('shipment_operations').select('approved_amount,payment_status').eq('shipment_id', shipment), 'Staff financial columns');
  await hidden(staff.api.from('business_finance_entries').select('id'), 'Staff finance');
  await hidden(staff.api.from('shipment_bank_recipients').select('iban').eq('shipment_id', shipment), 'Staff IBAN');
  await hidden(staff.api.from('profiles').select('phone').eq('user_id', owner.id), 'Staff PII');
});
await check('Customer ownership and anonymous access boundaries', async () => {
  assert.equal(ok(await owner.api.from('shipments').select('id').eq('id', shipment), 'Own shipment').length, 1);
  assert.equal(ok(await owner.api.from('bank_recipients').select('iban'), 'Own IBAN').length, 1);
  ok(await owner.api.storage.from('garment-photos').download(path), 'Own garment');
  await hidden(other.api.from('shipments').select('id').eq('id', shipment), 'Other shipment');
  await hidden(other.api.from('bank_recipients').select('iban').eq('user_id', owner.id), 'Other IBAN');
  await hidden(other.api.from('profiles').select('phone').eq('user_id', owner.id), 'Other profile');
  await hidden(anon.from('shipments').select('id'), 'Anonymous shipments');
  assert.ok((await other.api.storage.from('garment-photos').download(path)).error, 'Other garment');
  assert.ok((await anon.storage.from('garment-photos').download(path)).error, 'Anonymous garment');
});

await check('Concurrent submission and retries return one shipment and one stored photo record', async () => {
  const concurrentId = randomUUID();
  const concurrentPath = [owner.id, concurrentId, 'women', randomUUID() + '.jpg'].join('/');
  ok(await owner.api.storage.from('garment-photos').upload(concurrentPath, photo,
    { contentType: 'image/jpeg' }), 'Upload concurrent fixture photo');
  const payload = { ...shipmentPayload, p_request: concurrentId, p_photos: { women: [concurrentPath] } };
  const results = await Promise.all(Array.from({ length: 8 }, () => owner.api.rpc('submit_photo_shipment', payload)));
  const ids = new Set(results.map(result => ok(result, 'Concurrent shipment')));
  assert.equal(ids.size, 1);
  const [id] = ids;
  assert.equal(ok(await fixture.from('shipment_requests').select('shipment_id')
    .eq('request_id', concurrentId), 'Stored request').length, 1);
  assert.equal(ok(await fixture.from('shipment_photos').select('shipment_id')
    .eq('shipment_id', id), 'Stored photo').length, 1);
  assert.ok((await owner.api.rpc('submit_photo_shipment', { ...payload, p_items: { women: 11 } })).error,
    'Different content cannot reuse the same request');
});

await check('AAL2 receipt upload and concurrent payment retries leave one payment audit and immutable financial data', async () => {
  const receipt = shipment + '/receipt';
  const weighing = { shipment_id: shipment, stage: 'weighed', actual_items: { women: 10 } };
  ok(await adminAal2.rpc('admin_upsert_shipment_operation', { p_operation: weighing }), 'Weigh shipment');
  const paid = { ...weighing, stage: 'completed', payment_status: 'paid' };
  assert.ok((await adminAal2.rpc('admin_upsert_shipment_operation', { p_operation: paid })).error,
    'Bank payment requires proof');
  assert.ok((await admin.api.storage.from('payment-receipts').upload(receipt, photo,
    { contentType: 'image/jpeg' })).error, 'AAL1 receipt upload');
  ok(await adminAal2.storage.from('payment-receipts').upload(receipt, photo,
    { contentType: 'image/jpeg' }), 'AAL2 receipt upload');
  assert.ok((await owner.api.storage.from('payment-receipts').download(receipt)).error, 'Receipt before payment');
  const results = await Promise.all(Array.from({ length: 8 }, () =>
    adminAal2.rpc('admin_upsert_shipment_operation', { p_operation: paid })));
  for (const result of results) assert.equal(ok(result, 'Concurrent paid retry'), shipment);
  const record = ok(await fixture.from('shipment_operations').select('payment_status,paid_at,approved_amount')
    .eq('shipment_id', shipment).single(), 'Stored successful payment');
  assert.equal(record.payment_status, 'paid');
  assert.ok(record.paid_at);
  assert.ok(record.approved_amount > 0);
  assert.equal(ok(await fixture.from('settings_audit').select('id')
    .eq('new_values->>shipment_id', shipment).eq('new_values->>payment_status', 'paid'), 'Payment audit rows').length, 1);
  for (const [api, label] of [[owner.api, 'Owner'], [adminAal2, 'AAL2 admin']]) {
    ok(await api.storage.from('payment-receipts').download(receipt), label + ' receipt');
  }
  for (const api of [other.api, staff.api, paymentsAal2, admin.api, anon]) {
    assert.ok((await api.storage.from('payment-receipts').download(receipt)).error, 'Unauthorized receipt');
  }
});

await check('Payment evidence is scoped to the owner and AAL2 payment staff, without exposing IBAN or receipts', async () => {
  const evidencePath = [owner.id, shipment, randomUUID() + '.jpg'].join('/');
  ok(await owner.api.storage.from('payment-issue-evidence').upload(evidencePath, photo,
    { contentType: 'image/jpeg' }), 'Upload evidence');
  ok(await owner.api.from('payment_issue_reports').insert({
    user_id: owner.id, shipment_id: shipment, message: 'Synthetic payment concern', photo_path: evidencePath
  }), 'File payment issue');
  for (const [api, role] of [[owner.api, 'Owner'], [paymentsAal2, 'AAL2 payments'], [adminAal2, 'AAL2 admin']]) {
    assert.equal(ok(await api.from('payment_issue_reports').select('id')
      .eq('shipment_id', shipment), role + ' payment issue').length, 1);
    ok(await api.storage.from('payment-issue-evidence').download(evidencePath), role + ' evidence');
  }
  for (const api of [staff.api, payments.api, other.api, admin.api, anon]) {
    assert.ok((await api.storage.from('payment-issue-evidence').download(evidencePath)).error,
      'Payment evidence requires ownership or AAL2 and the payments permission');
  }
  await hidden(paymentsAal2.from('shipment_bank_recipients').select('iban').eq('shipment_id', shipment),
    'Payment staff cannot read IBAN');
  await hidden(staff.api.from('shipments').select('id').eq('id', shipment),
    'Shipping staff cannot read a completed shipment');
});

await check('Retries of one finance entry preserve a single payment record', async () => {
  const id = randomUUID();
  const entry = { id, entry_type: 'expense', description: 'Synthetic concurrent entry',
    total_amount: 18, paid_amount: 9 };
  const writes = await Promise.all(Array.from({ length: 8 }, () => adminAal2
    .from('business_finance_entries').upsert(entry, { onConflict: 'id', ignoreDuplicates: true })));
  for (const result of writes) ok(result, 'Idempotent finance write');
  const rows = ok(await adminAal2.from('business_finance_entries').select('paid_amount').eq('id', id), 'Finance result');
  assert.deepEqual(rows, [{ paid_amount: 9 }]);
});

await check('Account deletion preserves protected shipment history and blocks unprocessed owned files', async () => {
  assert.ok((await owner.api.rpc('delete_own_account')).error, 'Historical address/shipment must be preserved');
  assert.equal(ok(await fixture.from('shipments').select('id').eq('id', shipment), 'Retained shipment').length, 1);
  assert.ok((await adminAal2.rpc('delete_own_account')).error, 'Admin self-deletion must stay blocked');
  assert.ok((await staff.api.rpc('delete_own_account')).error, 'Staff self-deletion must stay blocked');
  const ownPath = [removable.id, randomUUID(), 'women', randomUUID() + '.jpg'].join('/');
  ok(await removable.api.storage.from('garment-photos').upload(ownPath, photo,
    { contentType: 'image/jpeg' }), 'Upload owned unprocessed fixture');
  assert.ok((await removable.api.rpc('delete_own_account')).error, 'Owned Storage objects require support cleanup');
  ok(await fixture.storage.from('garment-photos').remove([ownPath]), 'Remove synthetic orphan via supported service path');
});

await check('Account deletion clears Auth and related rows and revokes protected access from the old session', async () => {
  ok(await removable.api.from('addresses').insert({ label: 'Delete', city: 'Test', district: 'Test',
    address: 'Synthetic address' }), 'Seed disposable address');
  ok(await removable.api.rpc('delete_own_account'), 'Delete disposable account');
  assert.ok((await fixture.auth.admin.getUserById(removable.id)).error, 'Auth account removed');
  for (const table of ['profiles', 'bank_recipients', 'addresses']) {
    assert.deepEqual(ok(await fixture.from(table).select('user_id').eq('user_id', removable.id), 'Related ' + table), []);
  }
  const stale = createClient(url.href, publicKey, { accessToken: async () => removable.session.access_token });
  assert.ok((await stale.from('profiles').select('user_id')).error, 'Old access token is denied');
  const path = [removable.id, randomUUID(), 'women', randomUUID() + '.jpg'].join('/');
  assert.ok((await stale.storage.from('garment-photos').upload(path, photo,
    { contentType: 'image/jpeg' })).error, 'Old token cannot upload');
  assert.ok((await client().auth.refreshSession({ refresh_token: removable.session.refresh_token })).error,
    'Old refresh token is denied');
});

await check('Sign-out revokes protected API access and refresh while leaving other users active', async () => {
  const { api, session } = await login(other.email);
  ok(await api.auth.signOut({ scope: 'local' }), 'Sign out the tested session');
  const stale = createClient(url.href, publicKey, { accessToken: async () => session.access_token });
  assert.ok((await stale.from('profiles').select('user_id')).error, 'API rejects the ended session');
  assert.ok((await client().auth.refreshSession({ refresh_token: session.refresh_token })).error, 'Refresh remains revoked');
  ok(await other.api.from('profiles').select('user_id'), 'Unrelated active session');
});

await check('Password-reset email is delivered and consumed entirely through local Auth and Mailpit', async () => {
  const mailbox = new URL(config.MAILPIT_URL || config.INBUCKET_URL || 'http://127.0.0.1:54324');
  assert.ok(['127.0.0.1', 'localhost'].includes(mailbox.hostname), 'Mailpit must be local');
  const recoveryApi = client();
  ok(await recoveryApi.auth.resetPasswordForEmail(recovery.email, { redirectTo: 'http://127.0.0.1:3000' }),
    'Request synthetic password-reset email');
  let message;
  for (let attempt = 0; attempt < 30 && !message; attempt++) {
    const response = await fetch(new URL('/api/v1/messages', mailbox));
    assert.ok(response.ok, 'Mailpit list succeeds');
    const body = await response.json();
    message = (body.messages ?? []).find(item => item.To.some(to => to.Address === recovery.email));
    if (!message) await delay(500);
  }
  assert.ok(message, 'Synthetic reset email arrived');
  const email = await (await fetch(new URL('/api/v1/message/' + message.ID, mailbox))).json();
  const link = email.Text.match(/https?:\/\/[^\s<>]*\/auth\/v1\/verify\?[^\s<>]+/)?.[0]
    || email.HTML.match(/https?:\/\/[^"<>]*\/auth\/v1\/verify\?[^"<>]+/)?.[0]?.replaceAll('&amp;', '&');
  assert.ok(link, 'Reset link is present');
  const recoveryLink = new URL(link);
  assert.ok(['127.0.0.1', 'localhost'].includes(recoveryLink.hostname), 'Reset token stays local');
  const verified = await fetch(recoveryLink, { redirect: 'manual' });
  const destination = new URL(verified.headers.get('location'));
  const params = new URLSearchParams(destination.hash.slice(1));
  assert.equal(params.get('type'), 'recovery');
  ok(await recoveryApi.auth.setSession({
    access_token: params.get('access_token'), refresh_token: params.get('refresh_token')
  }), 'Consume recovery session');
  const changedPassword = password + '-changed';
  ok(await recoveryApi.auth.updateUser({ password: changedPassword }), 'Save new password');
  assert.ok((await client().auth.signInWithPassword({ email: recovery.email, password })).error,
    'Old password fails');
  ok(await client().auth.signInWithPassword({ email: recovery.email, password: changedPassword }), 'New password works');
});


await check('Legal content requires AAL2 admin and rejects incomplete documents', async () => {
  for (const api of [owner.api, staff.api, admin.api]) {
    const result = await api.from('app_content').update({terms_text:'Unauthorized QA'}).eq('id',true);
    const current = ok(await anon.from('app_content').select('terms_text').eq('id',true).single(), 'Public terms');
    assert.notEqual(current.terms_text,'Unauthorized QA');
  }
  assert.ok((await adminAal2.from('app_content').update({terms_text:'[E-posta]'}).eq('id',true)).error);
  ok(await adminAal2.from('app_content').update({terms_text:'Synthetic purchase terms v1',signup_contract_text:'Synthetic membership v1'}).eq('id',true),'Publish local QA terms');
});
await check('Legal shipment rejects missing or stale terms and accepts concurrent exact retries', async () => {
  const id = randomUUID();
  const photoPath = [owner.id,id,'women',randomUUID()+'.jpg'].join('/');
  ok(await owner.api.storage.from('garment-photos').upload(photoPath,photo,{contentType:'image/jpeg'}),'Legal photo');
  const payload = {...shipmentPayload,p_request:id,p_photos:{women:[photoPath]}};
  for (const p_terms of [null,'','Stale terms']) {
    assert.ok((await owner.api.rpc('submit_photo_shipment_with_terms',{...payload,p_terms})).error);
  }
  assert.deepEqual(ok(await fixture.from('shipment_requests').select('shipment_id').eq('request_id',id),'No rejected request'),[]);
  const accepted = {...payload,p_terms:'Synthetic purchase terms v1'};
  assert.ok((await anon.rpc('submit_photo_shipment_with_terms',accepted)).error);
  const results = await Promise.all(Array.from({length:4},()=>owner.api.rpc('submit_photo_shipment_with_terms',accepted)));
  assert.equal(new Set(results.map(x=>ok(x,'Accepted legal shipment'))).size,1);
  assert.ok((await owner.api.rpc('submit_photo_shipment_with_terms',{...accepted,p_terms:'Different terms'})).error);
  assert.ok((await owner.api.rpc('submit_photo_shipment_with_terms',{...shipmentPayload,p_terms:accepted.p_terms})).error,'Legacy shipment cannot acquire retroactive acceptance');
  ok(await adminAal2.from('app_content').update({terms_text:'Synthetic purchase terms v2'}).eq('id',true),'Update local terms');
  assert.equal(ok(await owner.api.rpc('submit_photo_shipment_with_terms',accepted),'Retry original acceptance'),results[0].data);
});
await check('Signup rejects stale explicit acceptance and accepts current membership text', async () => {
  const data = {adult_confirmed:true,signup_contract_accepted:true,signup_contract_text:'Stale membership'};
  for (const adult of [undefined,false,'true']) {
    assert.ok((await fixture.auth.admin.createUser({email:'age-'+String(adult)+'-'+code+'@example.com',password,email_confirm:true,user_metadata:{...data,adult_confirmed:adult,signup_contract_text:'Synthetic membership v1'}})).error,'Missing or invalid adult declaration must fail');
  }
  assert.ok((await fixture.auth.admin.createUser({email:'stale-'+code+'@example.com',password,email_confirm:true,user_metadata:data})).error);
  ok(await fixture.auth.admin.createUser({email:'legal-'+code+'@example.com',password,email_confirm:true,user_metadata:{...data,signup_contract_text:'Synthetic membership v1'}}),'Current explicit acceptance');
});

await check('Return preference is owner-only, explicit, immutable and visible to authorized admin', async () => {
  const id=randomUUID(), photoPath=[owner.id,id,'women',randomUUID()+'.jpg'].join('/');
  ok(await owner.api.storage.from('garment-photos').upload(photoPath,photo,{contentType:'image/jpeg'}),'Return photo');
  const sid=ok(await owner.api.rpc('submit_photo_shipment_with_terms',{...shipmentPayload,p_request:id,p_photos:{women:[photoPath]},p_terms:'Synthetic purchase terms v2'}),'Return fixture shipment');
  const payload={p_shipment_id:sid,p_decision:'return',p_scope:'rejected'};
  const rpc=(api,p=payload)=>api.rpc('submit_shipment_rejected_disposition',p);
  assert.ok((await rpc(owner.api)).error,'No return before weighing');
  ok(await adminAal2.rpc('admin_upsert_shipment_operation',{p_operation:{shipment_id:sid,stage:'weighed',actual_items:{women:6}}}),'Partial weighing');
  for(const api of [anon,other.api,staff.api,adminAal2])assert.ok((await rpc(api)).error,'Only owner can decide');
  assert.deepEqual(ok(await owner.api.from('shipment_rejected_dispositions').select('decision').eq('shipment_id',sid),'No implicit preference'),[]);
  const results=await Promise.all(Array.from({length:4},()=>rpc(owner.api)));
  for(const result of results){const row=ok(result,'Return retry');assert.equal(row.decision,'return');assert.equal(row.return_scope,'rejected');assert.ok(Number(row.rejected_kg)>0);}
  assert.ok((await rpc(owner.api,{...payload,p_decision:'waive'})).error,'Conflicting decision rejected');
  for(const api of [owner.api,adminAal2])assert.equal(ok(await api.from('shipment_rejected_dispositions').select('decision').eq('shipment_id',sid),'Authorized return view').length,1);
  for(const api of [other.api,anon,admin.api])await hidden(api.from('shipment_rejected_dispositions').select('decision').eq('shipment_id',sid),'Unauthorized return view');
});

console.log(JSON.stringify({ passed, failed }));
process.exitCode = Number(failed > 0);
