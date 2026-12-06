import { readFile } from 'node:fs/promises';
import { spawn } from 'node:child_process';

const baseUrl = 'http://127.0.0.1:4173';
const server = spawn('python3', ['-m', 'http.server', '4173'], {
  stdio: 'ignore'
});

const wait = ms => new Promise(resolve => setTimeout(resolve, ms));

try {
  await wait(300);
  for (const path of ['/', '/admin.html', '/manifest.webmanifest', '/sw.js', '/logo.png']) {
    const response = await fetch(baseUrl + path);
    if (!response.ok) throw new Error(`${path} returned ${response.status}`);
  }

  const [index, admin, serviceWorker] = await Promise.all([
    readFile('index.html', 'utf8'),
    readFile('admin.html', 'utf8'),
    readFile('sw.js', 'utf8')
  ]);

  if (!/<title>Çadır Outlet<\/title>/.test(index)) throw new Error('Customer page title is missing');
  if (/Örnek demo|cadir-demo-orders-v3|<title>.*Demo/.test(index)) throw new Error('Legacy demo content remains');
  if (!index.includes('function usableText')) throw new Error('Placeholder text guard is missing');
  if (!index.includes('id="salesContract"') || !index.includes('Satış sözleşmesini okuyup kabul edin')) throw new Error('Sales contract requirement is missing');
  if (!index.includes('<details><summary><span>Satış sözleşmesi</span>')) throw new Error('Sales contract collapsible panel is missing');
  const photoStepStart = index.indexOf('function garmentPreview()');
  const renderStart = index.indexOf('function render()', photoStepStart);
  if (photoStepStart < 0 || renderStart < 0 || !index.slice(photoStepStart, renderStart).includes('contractView()')) {
    throw new Error('Sales contract is missing from the photo step');
  }
  if (!index.includes('function garmentNext(){const terms=usableText(appContent?.terms_text);') ||
      !index.includes('if(acceptedTerms!==terms)return alert(')) {
    throw new Error('Photo step does not require sales contract acceptance');
  }
  if (!admin.includes('Marka ve uygulama yönetimi')) throw new Error('Branding administration module is missing');
  if (!serviceWorker.includes('cadir-pwa-v8') || !serviceWorker.includes('/admin.html')) throw new Error('PWA cache is incomplete');

  if (!index.includes('function approvalBreakdown') || !index.includes('Onaylanan (' ) || !index.includes('Onaylanmayan (' )) throw new Error('Customer approval split is missing');
  if (!admin.includes('Standart uygunluk') || !admin.includes('Onaylanmış') || !admin.includes('Onaylanmamış') || !admin.includes('if(item.shipment_items.length)')) throw new Error('Admin approval split is missing');

  console.log('Smoke test passed');
} finally {
  server.kill('SIGTERM');
}
