const CACHE='cadir-pwa-v24';
const ASSETS=['/','/admin.html','/logo.png','/icon-192.png','/icon-512.png','/icon-maskable-192.png','/icon-maskable-512.png','/manifest.webmanifest','/sw.js','/scripts/customer-disposition-v2.js','/scripts/admin-disposition.js','/scripts/admin-staff.js'];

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
          await cache.put(url.pathname==='/'?'/':event.request,response.clone());
        }
        return response;
      })
      .catch(()=>caches.match(url.pathname).then(match=>match||caches.match('/'))));
    return;
  }

  if(ASSETS.includes(url.pathname)){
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