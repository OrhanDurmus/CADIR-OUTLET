import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { createReadStream } from 'node:fs';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { extname, resolve, sep } from 'node:path';
import { setTimeout as delay } from 'node:timers/promises';
import { createClient } from '@supabase/supabase-js';
import { chromium } from 'playwright';

const config = JSON.parse(await readFile(process.argv[2], 'utf8'));
const url = new URL(config.API_URL);
assert.ok(['localhost', '127.0.0.1'].includes(url.hostname), 'Only a local Supabase instance is allowed');
const publicKey = config.ANON_KEY || config.PUBLISHABLE_KEY;
const fixture = createClient(url.href, config.SERVICE_ROLE_KEY || config.SECRET_KEY, {
  auth: { autoRefreshToken: false, persistSession: false }
});
const password = 'Synthetic-perf-' + randomBytes(12).toString('hex');
const email = 'browser-endurance-' + randomBytes(8).toString('hex') + '@example.com';
function check(result, label) {
  assert.ok(!result.error, label + ' · ' + (result.error?.message || ''));
  return result.data;
}
const user = check(await fixture.auth.admin.createUser({
  email, password, email_confirm: true
}), 'Create endurance account').user;
for (const table of ['app_content', 'business_settings']) {
  check(await fixture.from(table).upsert({ id: true }, { ignoreDuplicates: true }), 'Seed ' + table);
}
check(await fixture.from('payment_methods').upsert({ code: 'PTT havale', label: 'PTT havale' },
  { ignoreDuplicates: true }), 'Seed payment method');
check(await fixture.from('profiles').insert({ user_id: user.id, full_name: 'Endurance fixture' }), 'Seed profile');
check(await fixture.from('shipments').insert(Array.from({ length: 24 }, () => ({
  user_id: user.id, payment_method: 'PTT havale', women_kg: 10
}))), 'Seed 24 test shipments');

const root = resolve('www');
const types = { '.html': 'text/html', '.js': 'text/javascript', '.svg': 'image/svg+xml',
  '.png': 'image/png', '.webmanifest': 'application/manifest+json' };
const server = createServer((req, res) => {
  const pathname = new URL(req.url, 'http://localhost').pathname;
  const path = resolve(root, '.' + (pathname === '/' ? '/index.html' : pathname));
  if (!path.startsWith(root + sep)) return res.writeHead(404).end();
  const stream = createReadStream(path);
  stream.on('error', () => res.writeHead(404).end());
  stream.on('open', () => {
    res.writeHead(200, { 'Content-Type': types[extname(path)] || 'application/octet-stream' });
    stream.pipe(res);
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
  const context = await browser.newContext({ viewport: { width: 390, height: 844 }, serviceWorkers: 'block' });
  const external = new Set();
  await context.route('**/*', route => {
    const requestUrl = new URL(route.request().url());
    if (requestUrl.href === origin + '/app-config.js') {
      return route.fulfill({ contentType: 'application/javascript',
        body: 'window.cadirConfig=' + JSON.stringify({ url: url.origin, key: publicKey }) });
    }
    if (requestUrl.origin === origin || requestUrl.origin === url.origin) return route.continue();
    external.add(requestUrl.origin);
    return route.abort();
  });
  const page = await context.newPage();
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  await page.goto(origin);
  await page.waitForFunction(() => settingsReady);
  const authError = await page.evaluate(async ({ email, password }) => {
    const result = await window.cadirSupabase.auth.signInWithPassword({ email, password });
    return result.error?.message || null;
  }, { email, password });
  assert.equal(authError, null, 'Browser authentication');
  await page.waitForFunction(() => account && profile && orders.length === 24);
  const cdp = await context.newCDPSession(page);
  const samples = [];
  const timings = [];
  const start = Date.now();
  let sampleAt = 0;
  while (Date.now() - start < 180000) {
    if (Date.now() - start >= sampleAt) {
      await cdp.send('HeapProfiler.collectGarbage');
      const heap = await cdp.send('Runtime.getHeapUsage');
      const dom = await cdp.send('Memory.getDOMCounters');
      const sample = { seconds: Math.round((Date.now() - start) / 1000),
        jsHeapMiB: +(heap.usedSize / 1024 / 1024).toFixed(2), nodes: dom.nodes,
        documents: dom.documents, jsEventListeners: dom.jsEventListeners };
      samples.push(sample);
      console.log('MEMORY ' + JSON.stringify(sample));
      sampleAt += 45000;
    }
    timings.push(await page.evaluate(async () => {
      const started = performance.now();
      await loadAccountOrders();
      go('orders');
      if (orders.length !== 24) throw new Error('Expected 24 synthetic shipments');
      detail(0);
      go('profile');
      return performance.now() - started;
    }));
    await delay(5000);
  }
  await cdp.send('HeapProfiler.collectGarbage');
  const finalHeap = await cdp.send('Runtime.getHeapUsage');
  const finalDom = await cdp.send('Memory.getDOMCounters');
  timings.sort((left, right) => left - right);
  console.log('ENDURANCE ' + JSON.stringify({
    seconds: Math.round((Date.now() - start) / 1000), iterations: timings.length,
    p95Ms: +timings[Math.ceil(timings.length * 0.95) - 1].toFixed(1),
    startHeapMiB: samples[0].jsHeapMiB,
    endHeapMiB: +(finalHeap.usedSize / 1024 / 1024).toFixed(2),
    finalNodes: finalDom.nodes, finalDocuments: finalDom.documents,
    finalEventListeners: finalDom.jsEventListeners, pageErrors: errors.length,
    blockedExternalOrigins: [...external]
  }));
  assert.deepEqual(errors, []);
} finally {
  await browser?.close();
  await new Promise(resolve => server.close(resolve));
}
