const ROOT=new URL('./',self.location.href);
const CACHE='cadir-pwa-v53';
const ASSETS=['./','./admin.html','./logo.svg','./manifest.webmanifest','./sw.js','./scripts/customer-disposition-v2.js','./scripts/admin-disposition.js?v=20261211a','./scripts/admin-staff.js','./scripts/admin-finance.js','./scripts/admin-ui.js?v=20261211-light3','./scripts/vendor/zxing-0.23.0.min.js','./scripts/admin-barcode.js?v=20261212b'].map(path=>new URL(path,ROOT).href);

self.addEventListener('install',event=>{
  event.waitUntil(caches.open(CACHE).then(cache=>cache.addAll(ASSETS)).then(()=>self.skipWaiting()));
});

self.addEventListener('activate',event=>{
  event.waitUntil(caches.keys()
    .then(keys=>Promise.all(keys.filter(key=>key.startsWith('cadir-pwa-')&&key!==CACHE).map(key=>caches.delete(key))))
    .then(()=>self.clients.claim()));
});

self.addEventListener('fetch',event=>{
  const url=new URL(event.request.url);
  if(event.request.method!=='GET'||url.origin!==self.location.origin)return;

  if(event.request.mode==='navigate'){
    event.respondWith(fetch(event.request,{cache:'no-store'})
      .then(async response=>{
        if(response.ok){
          const cache=await caches.open(CACHE);
          await cache.put(event.request,response.clone());
        }
        return response;
      })
      .catch(()=>caches.match(event.request).then(match=>match||caches.match(ROOT.href))));
    return;
  }

  if(ASSETS.includes(event.request.url)){
    event.respondWith(fetch(event.request)
      .then(async response=>{
        if(response.ok){
          const cache=await caches.open(CACHE);
          await cache.put(event.request,response.clone());
        }
        return response;
      })
      .catch(()=>caches.match(event.request)));
  }
});