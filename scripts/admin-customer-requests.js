/* CADIR-OUTLET admin request queue and dynamic quality settings. */
(() => {
  const esc = value => String(value ?? '').replace(/[&<>"']/g, c => ({
    '&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'
  }[c]));
  const openStatuses = ['new','queued','in_progress'];
  const statusLabels = {
    new:'Yeni', queued:'Sırada', in_progress:'İnceleniyor',
    resolved:'Çözüldü', rejected:'Reddedildi', approved:'Onaylandı', cancelled:'İptal edildi'
  };
  const typeLabels = {
    call:'Aranma', payment_issue:'Ödeme sorunu', app_issue:'Uygulama sorunu',
    suspension_appeal:'Askı kaldırma', general:'Genel talep'
  };
  let requestFilter = 'all';
  let requestCache = [];

  const content = el('adminContent');
  if (!content || !Array.isArray(adminModules)) return;

  const requestRoot = document.createElement('div');
  requestRoot.id = 'requests';
  requestRoot.hidden = true;
  const qualityRoot = document.createElement('div');
  qualityRoot.id = 'quality';
  qualityRoot.hidden = true;
  el('staff').after(requestRoot, qualityRoot);

  adminModules.push(['requests','☷ Müşteri talepleri'],['quality','★ Üyelik ve fire kuralları']);
  for (const [id,label] of [['requests','☷ Müşteri talepleri'],['quality','★ Üyelik ve fire kuralları']]) {
    const button = document.createElement('button');
    button.type = 'button';
    button.id = 'nav-' + id;
    button.textContent = label;
    button.onclick = () => showAdminModule(id);
    el('adminNav').append(button);
  }

  const paymentBanner = document.createElement('section');
  paymentBanner.id = 'paymentIssueBanner';
  paymentBanner.hidden = true;
  paymentBanner.style.cssText = 'display:none;padding:14px 16px;margin:0 0 14px;border:1px solid #b56a50;border-radius:12px;background:#33221d;color:#ffe2d8';
  paymentBanner.innerHTML = '<b>Ödeme sorunu bildirimi</b><span id="paymentIssueBannerCount" style="margin-left:8px"></span><button type="button" id="paymentIssueBannerOpen" style="margin-left:12px">Bildirimleri incele</button>';
  content.insertBefore(paymentBanner, content.firstChild);
  paymentBanner.querySelector('#paymentIssueBannerOpen').onclick = () => {
    requestFilter = 'payment_issue';
    showAdminModule('requests');
  };

  const originalShowAdminModule = showAdminModule;
  showAdminModule = function (id) {
    originalShowAdminModule(id);
    if (!window.businessAdminMode && ['requests','quality'].includes(id)) {
      status('Bu modül yalnızca AAL2 doğrulamalı yönetici hesabına açıktır.');
      showAdminModule('statistics');
      return;
    }
    if (id === 'requests') loadRequestQueue().catch(e => renderModuleError(requestRoot,e));
    if (id === 'quality') loadQualitySettings().catch(e => renderModuleError(qualityRoot,e));
  };

  function renderModuleError(root,error) {
    root.replaceChildren();
    const p=document.createElement('p');
    p.textContent='Modül yüklenemedi: '+(error?.message||'Bilinmeyen hata')+'. Migration henüz uygulanmamış olabilir.';
    root.append(p);
  }

  async function refreshPaymentBanner() {
    if (!window.businessAdminMode || el('dashboard').hidden) {
      paymentBanner.hidden = true;
      paymentBanner.style.display = 'none';
      return;
    }
    const result = await db.from('customer_requests').select('id')
      .eq('request_type','payment_issue').in('status',openStatuses);
    if (result.error) {
      paymentBanner.hidden = true;
      paymentBanner.style.display = 'none';
      return;
    }
    const count = result.data.length;
    paymentBanner.hidden = count === 0;
    paymentBanner.style.display = count ? 'block' : 'none';
    paymentBanner.querySelector('#paymentIssueBannerCount').textContent = count + ' açık bildirim';
  }

  async function loadRequestQueue() {
    if (!window.businessAdminMode) throw new Error('Yönetici yetkisi gerekli.');
    requestRoot.replaceChildren();
    const heading=document.createElement('h2'); heading.textContent='Müşteri talep merkezi'; requestRoot.append(heading);
    const filter=document.createElement('select');
    filter.style.cssText='width:100%;padding:12px;border-radius:10px;background:#101511;color:#f8f4e9;border:1px solid #647263;margin:8px 0';
    filter.innerHTML='<option value="all">Tüm talepler</option><option value="payment_issue">Ödeme sorunları</option><option value="app_issue">Uygulama sorunları</option><option value="call">Aranma talepleri</option><option value="suspension_appeal">Askı kaldırma başvuruları</option><option value="general">Genel talepler</option>';
    filter.value=requestFilter; filter.onchange=()=>{requestFilter=filter.value;renderRequestRows()};
    requestRoot.append(filter);
    const summary=document.createElement('p'); summary.id='requestQueueSummary'; requestRoot.append(summary);
    const rowsRoot=document.createElement('div'); rowsRoot.id='requestQueueRows'; requestRoot.append(rowsRoot);
    const result=await db.from('customer_requests').select('*').order('created_at',{ascending:false}).limit(300);
    if(result.error)throw result.error;
    requestCache=result.data||[];
    const ids=[...new Set(requestCache.map(x=>x.user_id))];
    let profileMap=new Map();
    if(ids.length){
      const profiles=await db.from('profiles').select('user_id,full_name,phone').in('user_id',ids);
      if(!profiles.error)profileMap=new Map(profiles.data.map(x=>[x.user_id,x]));
    }
    renderRequestRows(profileMap);
    await refreshPaymentBanner();
  }

  let requestProfiles=new Map();
  function renderRequestRows(profiles=requestProfiles) {
    requestProfiles=profiles;
    const root=document.getElementById('requestQueueRows');
    const summary=document.getElementById('requestQueueSummary');
    if(!root||!summary)return;
    root.replaceChildren();
    const rows=requestCache.filter(row=>requestFilter==='all'||row.request_type===requestFilter);
    const open=requestCache.filter(row=>openStatuses.includes(row.status)).length;
    summary.textContent='Toplam '+requestCache.length+' talep · '+open+' açık talep';
    if(!rows.length){root.textContent='Bu kategoride talep yok.';return;}
    for(const row of rows){
      const profile=profiles.get(row.user_id);
      const card=document.createElement('section');
      card.style.cssText='border:1px solid #414b40;border-radius:14px;padding:14px;margin:12px 0;background:#1c231e';
      const title=document.createElement('h3'); title.textContent=(typeLabels[row.request_type]||row.request_type)+' · '+row.subject;
      const customer=document.createElement('p'); customer.textContent=(profile?.full_name||'Müşteri')+' · '+(profile?.phone||'Telefon kaydı yok')+' · '+row.user_id;
      const body=document.createElement('p'); body.style.whiteSpace='pre-wrap'; body.textContent=row.message;
      const date=document.createElement('small'); date.textContent=new Date(row.created_at).toLocaleString('tr-TR');
      const statusLabel=document.createElement('label'); statusLabel.textContent='Durum';
      const select=document.createElement('select');
      select.style.cssText='display:block;width:100%;padding:10px;margin:6px 0;border-radius:9px;background:#101511;color:#f8f4e9;border:1px solid #647263';
      const options=row.request_type==='suspension_appeal'
        ? [['new','Yeni'],['queued','Sırada'],['in_progress','İnceleniyor'],['approved','Askı kaldırıldı'],['rejected','Başvuru reddedildi']]
        : [['new','Yeni'],['queued','Sırada'],['in_progress','İnceleniyor'],['resolved','Çözüldü'],['rejected','Reddedildi'],['cancelled','İptal edildi']];
      select.innerHTML=options.map(([v,l])=>'<option value="'+v+'">'+l+'</option>').join('');
      select.value=row.status;
      const noteLabel=document.createElement('label'); noteLabel.textContent='Yönetici notu';
      const note=document.createElement('textarea'); note.rows=2; note.maxLength=2000; note.value=row.admin_note||'';
      note.style.cssText='display:block;width:100%;padding:10px;margin:6px 0;border-radius:9px;background:#101511;color:#f8f4e9;border:1px solid #647263';
      const save=document.createElement('button'); save.type='button'; save.textContent='Değişiklikleri kaydet';
      save.onclick=async()=>{
        save.disabled=true;
        try{
          const update=await db.from('customer_requests').update({status:select.value,admin_note:note.value.trim()||null}).eq('id',row.id).select('id').single();
          if(update.error)throw update.error;
          status(row.request_type==='suspension_appeal'&&select.value==='approved'?'Askı kaldırıldı; hesap yeniden aktif.':'Talep güncellendi.');
          await loadRequestQueue();
        }catch(error){status('Kaydedilemedi: '+(error.message||'Bilinmeyen hata'))}
        finally{save.disabled=false}
      };
      card.append(title,customer,body,date,statusLabel,select,noteLabel,note,save);
      if(row.request_type==='suspension_appeal'){
        const hint=document.createElement('p');hint.textContent='Onaylandığında veritabanı hesabın askı durumunu otomatik kaldırır.';card.append(hint);
      }
      root.append(card);
    }
  }

  async function loadQualitySettings() {
    if(!window.businessAdminMode)throw new Error('Yönetici yetkisi gerekli.');
    qualityRoot.replaceChildren();
    const heading=document.createElement('h2');heading.textContent='Yıldız üyelik ve fire kuralları';qualityRoot.append(heading);
    const result=await db.from('business_settings')
      .select('star_membership_min_kg,star_fire_threshold_percent,suspension_fire_threshold_percent')
      .eq('id',true).single();
    if(result.error)throw result.error;
    const form=document.createElement('form');
    form.style.cssText='border:1px solid #414b40;border-radius:14px;padding:16px;background:#1c231e';
    const fields=[
      ['star_membership_min_kg','Yıldız üyelik için birikimli firesiz kilogram','10','0.01'],
      ['star_fire_threshold_percent','Yıldız düşürme fire sınırı (%)','5','0.01'],
      ['suspension_fire_threshold_percent','Hesap askıya alma fire sınırı (%)','5','0.01']
    ];
    const inputs={};
    for(const [key,label,fallback,step] of fields){
      const l=document.createElement('label');l.textContent=label;
      const input=document.createElement('input');input.type='number';input.min=key==='star_membership_min_kg'?'0.01':'0';input.max=key==='star_membership_min_kg'?'100000':'100';input.step=step;input.required=true;input.value=result.data[key]??fallback;
      input.style.cssText='display:block;width:100%;padding:12px;margin:7px 0 14px;border-radius:9px;background:#101511;color:#f8f4e9;border:1px solid #647263';
      l.append(input);form.append(l);inputs[key]=input;
    }
    const note=document.createElement('p');note.textContent='Fire oranı, son iki tamamlanmış gönderinin toplam fire kilogramı / toplam gönderilen kilogramı üzerinden ağırlıklı hesaplanır. Değişiklikler yalnızca sonraki tartım değerlendirmelerine uygulanır.';
    const save=document.createElement('button');save.type='submit';save.textContent='Kuralları kaydet';
    form.append(note,save);
    form.onsubmit=async event=>{
      event.preventDefault();save.disabled=true;
      try{
        const data={};
        for(const [key] of fields){
          const value=Number(inputs[key].value);
          if(!Number.isFinite(value)||value<Number(inputs[key].min)||value>Number(inputs[key].max))throw new Error('Geçersiz değer: '+inputs[key].previousSibling?.textContent);
          data[key]=value;
        }
        const update=await db.from('business_settings').update(data).eq('id',true).select('id').single();
        if(update.error)throw update.error;
        status('Üyelik ve fire kuralları kaydedildi.');
      }catch(error){status('Kaydedilemedi: '+(error.message||'Bilinmeyen hata'))}
      finally{save.disabled=false}
    };
    qualityRoot.append(form);
    const explain=document.createElement('p');explain.textContent='Mevcut uygulama tek yıldız üyelik rozeti kullanır. Bir yıldız düşürme, rozetin pasife alınmasıdır. Personel bu kuralları değiştiremez.';qualityRoot.append(explain);
  }

  const dashboardObserver=new MutationObserver(() => {
    if(!el('dashboard').hidden && window.businessAdminMode) refreshPaymentBanner().catch(()=>{});
    else { paymentBanner.hidden=true; paymentBanner.style.display='none'; }
  });
  dashboardObserver.observe(el('dashboard'),{attributes:true,attributeFilter:['hidden']});
  db.auth.onAuthStateChange((_event,session)=>{
    if(!session?.user){
      paymentBanner.hidden=true;paymentBanner.style.display='none';
      requestRoot.replaceChildren();qualityRoot.replaceChildren();requestCache=[];
    } else if(window.businessAdminMode && !el('dashboard').hidden) {
      refreshPaymentBanner().catch(()=>{});
    }
  });
  if(!el('dashboard').hidden && window.businessAdminMode) refreshPaymentBanner().catch(()=>{});
  setInterval(() => {
    if (!el('dashboard').hidden && window.businessAdminMode) refreshPaymentBanner().catch(()=>{});
  }, 30000);
})();