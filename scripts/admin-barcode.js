(() => {
  const originalLoadShipments = window.loadShipments;
  let activeScanner = null, html5Scanner = null, lastValue = '', lastAt = 0;
  const normalize = value => String(value || '').trim().replace(/^https?:\/\/[^/]+\//i, '').replace(/[?#].*$/, '').trim();
  const classify = value => { const v=normalize(value); if(/^CO-[0-9A-F]{8}$/i.test(v)||/^[0-9a-f]{8}-[0-9a-f-]{27}$/i.test(v))return 'Gönderi kodu'; if(/^\d{8}$/.test(v))return 'EAN-8'; if(/^\d{12}$/.test(v))return 'UPC-A'; if(/^\d{13}$/.test(v))return 'EAN-13'; if(/^\d{14}$/.test(v))return 'GTIN-14'; if(/^\d{6,20}$/.test(v))return 'Barkod / takip / telefon'; return 'QR / metin kodu'; };
  const msg=(node,value)=>{if(node)node.textContent=value};
  async function stopCamera(){ if(html5Scanner){try{await html5Scanner.stop()}catch{} try{await html5Scanner.clear()}catch{} html5Scanner=null} if(activeScanner){clearInterval(activeScanner.timer);activeScanner.stream.getTracks().forEach(track=>track.stop());activeScanner.video.srcObject=null;activeScanner=null} }
  async function loadFallback(){if(window.Html5Qrcode)return;await new Promise((resolve,reject)=>{const s=document.createElement('script');s.src='https://unpkg.com/html5-qrcode@2.3.8/html5-qrcode.min.js';s.onload=resolve;s.onerror=()=>reject(new Error('Kamera tarayıcı bileşeni yüklenemedi.'));document.head.append(s)})}
  async function openRearCamera(){
    const media=navigator.mediaDevices;
    if(!media?.getUserMedia)throw new Error('Bu cihazda kamera erişimi desteklenmiyor.');
    // Ön kameraya sessizce düşmemek için önce arka kamerayı zorunlu iste.
    try{return await media.getUserMedia({video:{facingMode:{exact:'environment'}},audio:false})}
    catch(firstError){
      const devices=await media.enumerateDevices();
      const cameras=devices.filter(device=>device.kind==='videoinput');
      const rear=cameras.find(device=>/back|rear|environment|arka|world/i.test(device.label));
      if(rear)return await media.getUserMedia({video:{deviceId:{exact:rear.deviceId}},audio:false});
      throw new Error('Arka kamera bulunamadı veya açılamadı. Ön kamera otomatik olarak kullanılmadı. '+(firstError?.message||''));
    }
  }
  function attachScanner(){
    const panel=document.getElementById('shipments'); if(!panel||panel.querySelector('#barcodeScannerPanel'))return;
    const box=document.createElement('details');box.id='barcodeScannerPanel';box.className='co-compact-tool';
    const h=document.createElement('summary');h.textContent='Barkod / QR ile gönderi bul';
    const content=document.createElement('div');content.className='co-compact-tool-body';
    const intro=document.createElement('p');intro.textContent='QR, kargo etiketi, EAN/UPC ve diğer 1D/2D kodları okutun. Kamera veya USB/Bluetooth klavye tipi okuyucu kullanılabilir.';
    const camera=document.createElement('button');camera.type='button';camera.textContent='Kamerayı aç';camera.setAttribute('aria-pressed','false');
    const stop=null;
    const label=document.createElement('label');label.textContent='USB / Bluetooth okuyucu veya manuel kod';
    const reader=document.createElement('input');reader.id='barcodeReaderInput';reader.type='text';reader.placeholder='Okutun veya kodu yazıp Enter’a basın';reader.autocomplete='off';reader.spellcheck=false;label.append(reader);
    const view=document.createElement('div');view.id='barcodeCamera';view.hidden=true;view.style.cssText='max-width:520px;margin:12px auto;overflow:hidden;border-radius:12px';
    const result=document.createElement('p');result.id='barcodeScanResult';result.setAttribute('role','status');result.style.cssText='color:#e5bd65;white-space:pre-wrap';
    const note=document.createElement('small');note.textContent='EAN/UPC ürün barkodları tanınır. Ürünle eşleştirme için ürün barkodunun ürün kaydına tanımlanmış olması gerekir; mevcut veritabanında ürün barkodu/SKU alanı bulunmuyor.';
    note.hidden=true;content.append(intro,camera,label,view,result,note);box.append(h,content);panel.querySelector('h2')?.after(box);
    const search=[...panel.querySelectorAll('input')].find(x=>x!==reader&&x.getAttribute('aria-label')?.includes('Gönderi kodu'));
    function handle(raw){const value=normalize(raw);if(!value)return;const now=Date.now();if(value===lastValue&&now-lastAt<2500){msg(result,'Aynı kod tekrar okutuldu; çift işlem önlendi.');return}lastValue=value;lastAt=now;const kind=classify(value);if(search){search.value=value;search.dispatchEvent(new Event('input',{bubbles:true}))}
      const token=value.toLocaleLowerCase('tr-TR');const match=[...panel.querySelectorAll('details')].filter(x=>x.querySelector('summary')).find(node=>{const summary=node.querySelector('summary').textContent.toLocaleLowerCase('tr-TR'),text=node.textContent.toLocaleLowerCase('tr-TR'),values=[...node.querySelectorAll('input')].map(x=>x.value.toLocaleLowerCase('tr-TR'));return summary.includes(token)||text.includes(token)||values.some(x=>x&&x===token)});
      if(match){match.open=true;match.scrollIntoView({behavior:'smooth',block:'center'});msg(result,kind+' okundu: '+value+'\nEşleşen gönderi açıldı.')}else msg(result,kind+' okundu: '+value+'\nMevcut gönderi kayıtlarında eşleşme bulunamadı. Kod aramaya aktarıldı.');
      reader.value='';reader.focus({preventScroll:true});
    }
    reader.addEventListener('keydown',e=>{if(e.key==='Enter'){e.preventDefault();handle(reader.value)}});
    camera.onclick=async()=>{if(activeScanner||html5Scanner){await stopCamera();view.hidden=true;camera.textContent='Kamerayı aç';camera.style.background='linear-gradient(135deg,#e8c65d,#c89e35)';camera.setAttribute('aria-pressed','false');camera.disabled=false;msg(result,'Kamera kapatıldı.');return}camera.disabled=true;try{view.hidden=false;if('BarcodeDetector'in window){const supported=await BarcodeDetector.getSupportedFormats();const wanted=['qr_code','code_128','code_39','code_93','ean_13','ean_8','upc_a','upc_e','itf','data_matrix','pdf417','aztec'];const detector=new BarcodeDetector({formats:wanted.filter(x=>supported.includes(x))});const stream=await openRearCamera();const video=document.createElement('video');video.playsInline=true;video.muted=true;video.autoplay=true;video.style.cssText='width:100%;border-radius:12px';view.replaceChildren(video);video.srcObject=stream;await video.play();activeScanner={stream,video,timer:setInterval(async()=>{if(video.readyState<2)return;try{const codes=await detector.detect(video);if(codes.length){handle(codes[0].rawValue);await stopCamera();view.hidden=true;camera.textContent='Kamerayı aç';camera.style.background='linear-gradient(135deg,#e8c65d,#c89e35)';camera.disabled=false}}catch{}},350)}}else{await loadFallback();html5Scanner=new Html5Qrcode('barcodeCamera');const cams=await Html5Qrcode.getCameras();if(!cams.length)throw new Error('Kullanılabilir kamera bulunamadı.');const rearCamera=cams.find(x=>/back|rear|environment|arka|world/i.test(x.label));if(!rearCamera)throw new Error('Arka kamera bulunamadı. Ön kamera otomatik olarak kullanılmadı.');await html5Scanner.start(rearCamera.id,{fps:10,qrbox:{width:250,height:180},formatsToSupport:[Html5QrcodeSupportedFormats.QR_CODE,Html5QrcodeSupportedFormats.CODE_128,Html5QrcodeSupportedFormats.CODE_39,Html5QrcodeSupportedFormats.EAN_13,Html5QrcodeSupportedFormats.EAN_8,Html5QrcodeSupportedFormats.UPC_A,Html5QrcodeSupportedFormats.UPC_E,Html5QrcodeSupportedFormats.ITF]},decoded=>{handle(decoded);stopCamera().then(()=>{view.hidden=true;camera.textContent='Kamerayı aç';camera.style.background='linear-gradient(135deg,#e8c65d,#c89e35)';camera.disabled=false})})}camera.textContent='Kamerayı kapat';camera.style.background='#7c3035';camera.setAttribute('aria-pressed','true');camera.disabled=false;msg(result,'Kamera hazır. Barkodu veya QR kodu kameraya gösterin.')}catch(e){await stopCamera();view.hidden=true;camera.textContent='Kamerayı aç';camera.style.background='linear-gradient(135deg,#e8c65d,#c89e35)';const denied=['NotAllowedError','PermissionDeniedError'].includes(e?.name);const unavailable=['NotFoundError','DevicesNotFoundError'].includes(e?.name);const message=denied?'Kamera izni verilmedi. Android Ayarlar > Uygulamalar > Çadır Outlet > İzinler bölümünden kamera iznini açıp yeniden deneyin.':unavailable?'Kullanılabilir kamera bulunamadı.':'Kamera açılamadı: '+(e?.message||'Kamera iznini ve güvenli bağlantıyı kontrol edin.');msg(result,message);camera.disabled=false}};

  }
  if(typeof originalLoadShipments==='function')window.loadShipments=async function(){await originalLoadShipments();attachScanner()};
})();