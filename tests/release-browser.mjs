import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { createReadStream } from 'node:fs';
import { createServer } from 'node:http';
import { extname, resolve, sep } from 'node:path';
import { chromium } from 'playwright';

const endpoint = 'https://cadir-release.invalid';
const prepare = spawnSync(process.execPath, ['scripts/prepare-android.mjs'], {
  env: {
    ...process.env,
    CADIR_SUPABASE_URL: endpoint,
    CADIR_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_release_fixture'
  },
  stdio: 'inherit'
});
assert.equal(prepare.status, 0);

const root = resolve('www');
const contentType = { '.html': 'text/html', '.js': 'text/javascript', '.png': 'image/png', '.svg': 'image/svg+xml' };
const server = createServer((request, response) => {
  const url = new URL(request.url, 'http://localhost');
  const path = resolve(root, '.' + (url.pathname === '/' ? '/index.html' : url.pathname));
  if (!path.startsWith(root + sep)) return response.writeHead(404).end();
  const stream = createReadStream(path);
  stream.on('error', () => response.writeHead(404).end());
  stream.on('open', () => {
    response.writeHead(200, { 'Content-Type': contentType[extname(path)] || 'text/plain' });
    stream.pipe(response);
  });
});
await new Promise((resolve, reject) => {
  server.once('error', reject);
  server.listen(0, '127.0.0.1', resolve);
});
const origin = 'http://127.0.0.1:' + server.address().port;
let browser;
try {
  browser = await chromium.launch({ executablePath: process.env.CADIR_CHROMIUM_PATH });
  const context = await browser.newContext({ serviceWorkers: 'block' });
  const fixtures = {
    business_settings: [{ minimum_kg: 10, maximum_kg: null, accepting_shipments: true }],
    payment_methods: [{ code: 'fixture', label: 'Test', enabled: true }],
    clothing_categories: [{ code: 'fixture', label: 'Test', enabled: true, unit_price: 12 }],
    app_content: [{ maintenance_mode: false }]
  };
  let available = false;
  const contacted = new Set();
  await context.route('**/*', async route => {
    const url = new URL(route.request().url());
    if (url.origin === origin) return route.continue();
    contacted.add(url.origin);
    if (url.origin !== endpoint || !available) return route.abort();
    const table = url.pathname.split('/').at(-1);
    return route.fulfill({ status: 200, json: fixtures[table] ?? [] });
  });
  const page = await context.newPage();
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  await page.goto(origin);
  assert.equal(await page.evaluate(() => refreshSettings()), false);
  assert.equal(await page.evaluate(() => settingsReady), false);
  available = true;
  assert.equal(await page.evaluate(() => refreshSettings()), true);
  assert.equal(await page.evaluate(() => settingsReady), true);
  assert.deepEqual([...contacted], [endpoint]);
  console.log('Staging configuration and unavailable API recovery passed');

  for (const [width, height] of [[320, 568], [390, 844], [768, 1024], [844, 390]]) {
    await page.setViewportSize({ width, height });
    for (const path of ['/', '/admin.html']) {
      await page.goto(origin + path);
      await page.locator('h1').first().waitFor({ state: 'attached' });
      assert.ok(await page.evaluate(() =>
        document.documentElement.scrollWidth <= window.innerWidth + 1), path + ' at ' + width);
    }
    console.log('Customer and admin layout fit', width, height);
  }
  await page.goto(origin);
  fixtures.clothing_categories.push({ code: 'paused', label: 'Kadın', enabled: false, unit_price: 20 });
  await page.evaluate(() => refreshSettings());
  await page.evaluate(() => go('sell'));
  const paused = page.locator('.weight-row').filter({ hasText: 'Kadın' });
  assert.equal(await paused.count(), 1);
  assert.match(await paused.innerText(), /Alım geçici olarak durduruldu/);
  assert.equal(await paused.locator(':disabled').count(), 3);
  await page.evaluate(() => { update(1, 5); adjustWeight(1, 1); });
  assert.equal(await page.evaluate(() => weights[1]), 0);
  fixtures.clothing_categories[1].enabled = true;
  await page.evaluate(() => refreshSettings());
  assert.equal(await paused.locator(':disabled').count(), 0);
  await page.evaluate(() => { update(0, 10); update(1, 5); });
  assert.equal(await page.evaluate(() => total()), 220);
  fixtures.clothing_categories[1].enabled = false;
  await page.evaluate(() => refreshSettings());
  assert.deepEqual(await page.evaluate(() => weights), [10, 0]);
  assert.equal(await page.evaluate(() => total()), 120);
  console.log('Paused category visibility, controls, reopening and stale weight reset passed');
  fixtures.clothing_categories.pop();
  await page.evaluate(() => refreshSettings());
  const race = await page.evaluate(async () => {
    let release;
    const gate = new Promise(resolve => { release = resolve; });
    db.from = table => {
      const query = {
        select: () => query,
        eq: () => query,
        order: () => query,
        maybeSingle: () => query,
        then: resolve => (table === 'profiles' ? gate : Promise.resolve({ data: [] })).then(resolve)
      };
      return query;
    };
    account = { id: 'fixture-a' };
    const inFlight = loadAccountData();
    clearAccountData();
    account = { id: 'fixture-b' };
    release({ data: { full_name: 'Fixture A' } });
    await inFlight;
    return { profile, orders, callbackHistory, suspensionHistory };
  });
  assert.deepEqual(race, { profile: null, orders: [], callbackHistory: [], suspensionHistory: [] });
  console.log('Delayed prior-account response is discarded');

  const retry = await page.evaluate(async () => {
    account = { id: 'fixture-customer' };
    categoryOptions = [{ code: 'fixture', label: 'Test', enabled: true }];
    weights = [12];
    minimumKg = 10;
    maximumKg = null;
    accepting = settingsReady = true;
    paymentOptions = [{ code: 'fixture' }];
    method = 'fixture';
    appContent = { terms_text: 'Test ortamı satış koşulları' };
    acceptedTerms = appContent.terms_text;
    garmentEntry('fixture').photos.push({ id: crypto.randomUUID(), blob: new Blob(['sample']) });
    const address = document.createElement('input');
    address.id = 'shippingAddress';
    address.value = 'fixture-address';
    document.body.append(address);
    window.alert = () => {};
    const requests = [];
    const approvals = [];
    const unpublished = [usableText('KVKK\n[E-posta]'), usableText('DOLDURULACAK')];
    let uploads = 0;
    db.storage.from = () => ({
      upload: async () => { uploads++; return { error: null }; }
    });
    db.rpc = async (name, params) => {
      if (name === 'customer_shipment_operations') return { data: [] };
      requests.push(params.p_request);
      approvals.push({name, terms: params.p_terms});
      return requests.length === 1 ? { error: new Error('Fixture connection interruption') } : { data: 'ok' };
    };
    acceptedTerms = '';
    await submitOrder();
    const noApprovalCalls = requests.length;
    acceptedTerms = 'Eski sözleşme';
    await submitOrder();
    const staleApprovalCalls = requests.length;
    acceptedTerms = appContent.terms_text;
    await Promise.all([submitOrder(), submitOrder()]);
    const initialCalls = requests.length;
    await submitOrder();
    return { uploads, initialCalls, requests, approvals, unpublished, noApprovalCalls, staleApprovalCalls };
  });
  assert.deepEqual(retry.unpublished, ['', '']);
  assert.equal(retry.noApprovalCalls, 0);
  assert.equal(retry.staleApprovalCalls, 0);
  assert.deepEqual(retry.approvals, Array(2).fill({name:'submit_photo_shipment_with_terms', terms:'Test ortamı satış koşulları'}));
  assert.equal(retry.initialCalls, 1);
  assert.equal(retry.uploads, 1);
  assert.equal(retry.requests.length, 2);
  assert.equal(retry.requests[0], retry.requests[1]);
  console.log('Repeated click and interrupted shipment retry reuse one upload and request ID');
  const financeFixture = origin + '/finance-fixture.html';
  await page.route(financeFixture, route => route.fulfill({
    contentType: 'text/html',
    body: `<!doctype html><main id="finance"></main>
<script>
const db = {
  from: () => ({ select: () => ({ order: async () => ({ data: [] }) }) }),
  rpc: async () => ({ data: [] })
};
function status() {}
</script><script src="/scripts/admin-finance.js"></script>`
  }));
  await page.goto(financeFixture);
  const financeRetry = await page.evaluate(async () => {
    const form = document.querySelector('#finance form');
    if (!form) throw new Error('Finance form did not mount');
    form.querySelector('input').value = 'Synthetic finance entry';
    const writes = [];
    db.from = () => ({
      select: () => ({ order: async () => ({ data: [] }) }),
      upsert: async (entry, options) => {
        writes.push({ id: entry.id, options });
        return writes.length === 1 ? { error: new Error('Synthetic lost response') } : { error: null };
      }
    });
    db.rpc = async () => ({ data: [] });
    await Promise.all([form.onsubmit(new Event('submit')), form.onsubmit(new Event('submit'))]);
    const initialCalls = writes.length;
    await form.onsubmit(new Event('submit'));
    return { initialCalls, writes, formStillMounted: form.isConnected };
  });
  assert.equal(financeRetry.initialCalls, 1);
  assert.equal(financeRetry.writes.length, 2);
  assert.equal(financeRetry.formStillMounted, true);
  assert.equal(financeRetry.writes[0].id, financeRetry.writes[1].id);
  assert.deepEqual(financeRetry.writes[1].options, { onConflict: 'id', ignoreDuplicates: true });
  console.log('Finance form keeps one request ID across double submission and network retry');
  await page.goto(origin);
  await page.waitForFunction(() => settingsReady);
  const navigated = page.waitForURL('**/hesap-silme.html');
  await page.evaluate(() => {
    account = { id: 'fixture-customer' };
    window.confirm = () => true;
    window.alert = () => {};
    db.rpc = async () => ({ error: new Error('Linked shipment must be reviewed') });
    void deleteAccount();
  });
  await navigated;
  await page.getByText('Hesap silme destek kanalı henüz yapılandırılmadı.').waitFor();
  Object.assign(fixtures.app_content[0], { contact_email: 'qa-support@example.com' });
  await page.reload();
  const support = page.getByRole('link', { name: 'Hesap silme talebi e-postası aç' });
  await support.waitFor();
  assert.match(await support.getAttribute('href'), /^mailto:qa-support@example\.com\?subject=/);
  console.log('Blocked deletion opens the public support route and displays only configured contact details');
  assert.deepEqual(errors, []);
} finally {
  await browser?.close();
  await new Promise(resolve => server.close(resolve));
}
