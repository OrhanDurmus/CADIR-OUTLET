import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { chromium, webkit } from 'playwright';
import { toBuffer } from 'bwip-js';

const admin = await readFile(new URL('../admin.html', import.meta.url), 'utf8');
const serviceWorker = await readFile(new URL('../sw.js', import.meta.url), 'utf8');
const scannerTags = admin.match(/<script src="\.\/scripts\/(?:vendor\/zxing-|admin-barcode\.js)[^"]*"><\/script>/g);
assert.equal(scannerTags?.length, 2);
const fixture = `<!doctype html><html lang="tr"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<section id="shipments"><h2>Gönderi yönetimi</h2><input aria-label="Gönderi kodu">
<details data-shipment-id="abcdef12-3456-7890-abcd-ef1234567890" data-tracking-number="TRACK-01">
<summary>CO-ABCDEF12</summary></details></section>
<script>window.loadShipments = async () => {};</script>
${scannerTags.join('')}
<script>window.loadShipments();</script></html>`;

const subpath = 'http://127.0.0.1/CADIR-OUTLET/';
const assetPaths = new Set([...serviceWorker.matchAll(/'(\.\/[^']*)'/g)].map(match => match[1]));
const responses = new Map();
for (const asset of assetPaths) {
  const url = new URL(asset, subpath);
  const isPage = ['./', './admin.html'].includes(asset);
  const type = isPage ? 'text/html' : asset.includes('.js') ? 'text/javascript' : 'application/octet-stream';
  const body = isPage ? fixture : await readFile(new URL('../' + asset.split('?')[0], import.meta.url));
  responses.set(url.pathname + url.search, { type, body });
}
const server = createServer((request, response) => {
  const asset = responses.get(request.url);
  if (asset) response.writeHead(200, { 'content-type': asset.type + '; charset=utf-8' }).end(asset.body);
  else response.writeHead(404).end();
});
await new Promise((resolve, reject) => {
  server.once('error', reject);
  server.listen(0, '127.0.0.1', resolve);
});
const origin = 'http://127.0.0.1:' + server.address().port;
const testPage = origin + '/CADIR-OUTLET/admin.html';

const cases = [
  ['ean13', '4006381333931', 'EAN-13', false],
  ['ean8', '01234565', 'EAN-8', false],
  ['code128', 'PKG-0000128#A?B', 'Code 128', false],
  ['code39', 'CO-ABCDEF12', 'Code 39', true],
  ['qrcode', 'https://example.org/CO-ABCDEF12?ref=01#details', 'QR', true],
];

async function installCamera({ png, behavior }) {
  delete window.BarcodeDetector;
  window.cameraCalls = [];
  navigator.mediaDevices.enumerateDevices = async () => [
    { kind: 'videoinput', label: 'Front camera', deviceId: 'front' },
    { kind: 'videoinput', label: 'Back camera', deviceId: 'back' },
  ];
  navigator.mediaDevices.getUserMedia = async constraints => {
    window.cameraCalls.push(constraints);
    if (behavior === 'deny') throw new DOMException('denied', 'NotAllowedError');
    if (behavior === 'label' && constraints.video.facingMode) {
      throw new DOMException('select by label', 'OverconstrainedError');
    }
    const image = new Image();
    if (png) {
      image.src = png;
      await image.decode();
    }
    const canvas = document.createElement('canvas');
    canvas.width = 1280;
    canvas.height = 720;
    const context = canvas.getContext('2d');
    const start = performance.now();
    const paint = () => {
      context.fillStyle = '#fff';
      context.fillRect(0, 0, 1280, 720);
      if (png && performance.now() - start > 450) context.drawImage(image, 540, 315);
    };
    paint();
    const timer = setInterval(paint, 30);
    const stream = canvas.captureStream(30);
    window.lastTrack = stream.getVideoTracks()[0];
    const originalStop = window.lastTrack.stop.bind(window.lastTrack);
    window.lastTrack.stop = () => {
      clearInterval(timer);
      originalStop();
    };
    if (behavior === 'pending') await new Promise(resolve => setTimeout(resolve, 750));
    return stream;
  };
}

async function run(engine) {
  const browserType = engine === 'webkit' ? webkit : chromium;
  const executablePath = engine === 'webkit' ? process.env.CADIR_WEBKIT_PATH : process.env.CADIR_CHROMIUM_PATH;
  const browser = await browserType.launch({ executablePath });
  try {
    for (const [bcid, raw, format, match] of cases) {
      // A two-pixel module at 1280px becomes less than one CSS pixel at 324px.
      const image = await toBuffer({ bcid, text: raw, scale: 2, ...(bcid === 'qrcode' ? {} : { height: 12 }), padding: 10, backgroundcolor: 'ffffff' });
      const png = 'data:image/png;base64,' + image.toString('base64');
      const page = await browser.newPage({ viewport: { width: 340, height: 750 }, isMobile: engine === 'webkit' });
      const errors = [];
      page.on('pageerror', error => errors.push(error.message));
      const requested = [];
      page.on('request', request => requested.push(request.url()));
      await page.addInitScript(installCamera, { png, behavior: bcid === 'ean8' ? 'label' : 'normal' });
      await page.goto(testPage);
      const box = page.locator('#barcodeScannerPanel');
      const camera = box.locator('button');
      const result = page.locator('#barcodeScanResult');
      await box.locator('summary').click();
      await camera.click();
      await page.waitForFunction(raw => document.querySelector('#barcodeScanResult').textContent.includes(raw), raw, { timeout: 6000 }).catch(async error => { console.error(bcid, await result.textContent(), errors); throw error; });
      assert.equal(await result.textContent(), format + ' okundu: ' + raw + '\n' +
        (match ? 'Eşleşen gönderi açıldı.' : 'Kayıt bulunamadı.'));
      assert.equal(await page.locator('[data-shipment-id]').getAttribute('open') !== null, match);
      assert.equal(await page.locator('[aria-label="Gönderi kodu"]').inputValue(), bcid === 'qrcode' ? 'CO-ABCDEF12' : raw);
      assert.equal(await camera.getAttribute('aria-pressed'), 'false');
      assert.equal(await page.evaluate(() => lastTrack.readyState), 'ended');
      assert.equal(await page.evaluate(() => typeof BarcodeDetector), 'undefined');
      assert.equal(await page.evaluate(() => cameraCalls[0].video.facingMode.exact), 'environment');
      if (bcid === 'ean8') assert.equal(await page.evaluate(() => cameraCalls[1].video.deviceId.exact), 'back');
      assert.ok(requested.every(url => url.startsWith(origin + '/')), requested.join('\n'));
      assert.deepEqual(errors, []);
      console.log(engine, bcid, await result.textContent());
      await page.close();
    }

    const offline = await browser.newContext();
    try {
      const page = await offline.newPage();
      await page.goto(testPage);
      await page.evaluate(async () => {
        await navigator.serviceWorker.register('./sw.js');
        await navigator.serviceWorker.ready;
      });
      await page.waitForFunction(() => Boolean(navigator.serviceWorker.controller));
      await offline.setOffline(true);
      await page.reload();
      assert.equal(await page.evaluate(() => typeof window.ZXing?.MultiFormatReader), 'function');
      await page.locator('#barcodeScannerPanel summary').click();
      const reader = page.locator('#barcodeReaderInput');
      await reader.fill('TRACK-01');
      await reader.press('Enter');
      assert.match(await page.locator('#barcodeScanResult').textContent(), /TRACK-01\nEşleşen gönderi açıldı/);
      console.log(engine, 'PWA reload and manual entry passed');
    } finally {
      await offline.close();
    }

    for (const behavior of ['deny', 'pending', 'normal']) {
      const page = await browser.newPage({ viewport: { width: 340, height: 750 } });
      await page.addInitScript(installCamera, { behavior });
      await page.goto(testPage);
      const box = page.locator('#barcodeScannerPanel');
      const camera = box.locator('button');
      await box.locator('summary').click();
      await camera.click();
      if (behavior === 'deny') {
        await page.getByText(/Kamera izni verilmedi/).waitFor();
      } else if (behavior === 'pending') {
        await camera.click();
        await page.waitForFunction(() => window.lastTrack?.readyState === 'ended');
      } else {
        await page.getByText(/Kamera hazır/).waitFor();
        await box.locator('summary').click();
        await page.waitForFunction(() => window.lastTrack?.readyState === 'ended');
      }
      assert.equal(await camera.getAttribute('aria-pressed'), 'false');
      console.log(engine, behavior, 'passed');
      await page.close();
    }
  } finally {
    await browser.close();
  }
}
try {
  const engines = process.argv.slice(2);
  for (const engine of engines.length ? engines : ['chromium', 'webkit']) {
    assert.ok(['chromium', 'webkit'].includes(engine));
    await run(engine);
  }
} finally {
  server.close();
}
