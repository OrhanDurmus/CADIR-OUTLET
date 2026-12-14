const ROOT = new URL('./', self.location.href);
const CACHE = 'cadir-pwa-v55';
const ASSETS = [
  './', './admin.html', './logo.svg', './manifest.webmanifest',
  './app-config.js', './native-auth.js', './scripts/vendor/supabase.js',
  './icon-192.png', './icon-512.png', './icon-maskable-192.png', './icon-maskable-512.png',
  './scripts/customer-disposition-v2.js', './scripts/admin-disposition.js?v=20261211a',
  './scripts/admin-staff.js', './scripts/admin-finance.js?v=20261214b',
  './scripts/admin-ui.js?v=20261211-light3', './scripts/vendor/zxing-0.23.0.min.js',
  './scripts/admin-barcode.js?v=20261212b'
].map(path => new URL(path, ROOT).href);
const STATIC_ASSETS = new Set(ASSETS);

self.addEventListener('install', event => {
  event.waitUntil(caches.open(CACHE).then(cache => cache.addAll(ASSETS)).then(() => self.skipWaiting()));
});

self.addEventListener('activate', event => {
  event.waitUntil(caches.keys()
    .then(keys => Promise.all(keys.filter(key => key.startsWith('cadir-pwa-') && key !== CACHE).map(key => caches.delete(key))))
    .then(() => self.clients.claim()));
});

self.addEventListener('fetch', event => {
  const url = new URL(event.request.url);
  if (event.request.method !== 'GET' || url.origin !== ROOT.origin) return;

  if (event.request.mode === 'navigate') {
    const canonical = new URL(url.pathname, ROOT);
    if (canonical.href === new URL('index.html', ROOT).href) canonical.href = ROOT.href;
    if (!STATIC_ASSETS.has(canonical.href)) return;
    // Auth callback query strings never become cache keys.
    event.respondWith(fetch(event.request, { cache: 'no-store' })
      .catch(() => caches.open(CACHE).then(cache => cache.match(canonical.href))));
    return;
  }

  if (STATIC_ASSETS.has(url.href)) {
    event.respondWith(fetch(event.request)
      .then(async response => {
        if (response.ok) {
          const cache = await caches.open(CACHE);
          await cache.put(event.request, response.clone());
        }
        return response;
      })
      .catch(() => caches.open(CACHE).then(cache => cache.match(event.request))));
  }
});
