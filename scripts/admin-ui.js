(() => {
  const style=document.createElement('style');
  style.textContent=`
    :root{--co-gold:#e5bd65;--co-gold2:#c99b37;--co-panel:#19271f;--co-panel2:#203329;--co-line:#3c5143;--co-muted:#b9c5ba}
    body{background:radial-gradient(ellipse at 82% -10%,#35472d 0%,#17251d 38%,#0e1511 78%)!important}
    main{max-width:1440px!important;padding:clamp(14px,2.5vw,34px)!important}
    #dashboard{padding:0!important}
    .co-admin-hero{display:flex;align-items:center;justify-content:space-between;gap:18px;padding:20px 24px;margin:8px 0 22px;border:1px solid #665633;border-radius:20px;background:linear-gradient(115deg,#26382b,#18251d 65%,#302a19);box-shadow:0 18px 50px #0004}
    .co-admin-back{flex:0 0 auto;width:auto;margin:0;padding:10px 14px;border:1px solid #8c7545!important;border-radius:12px!important;background:#1b2b21!important;color:#f0ce77!important;font-weight:800}.co-admin-back:active{transform:translateY(1px)}
    .co-admin-brand{display:flex;align-items:center;gap:16px;min-width:0}
    .co-admin-brand img{width:66px;height:66px;object-fit:contain;border-radius:50%;filter:drop-shadow(0 3px 12px #d6a83b55)}
    .co-admin-brand h1{font-size:clamp(22px,3vw,32px);margin:0 0 4px;color:#f2d27e;letter-spacing:-.7px}
    .co-admin-brand p{margin:0;color:#c4cec4;font-size:13px}
    .co-admin-live{white-space:nowrap;border:1px solid #55745a;border-radius:999px;padding:9px 13px;color:#a9e1b3;background:#1b3826;font-size:12px;font-weight:800}
    #adminLayout{grid-template-columns:245px minmax(0,1fr)!important;gap:18px!important}
    #adminNav{background:linear-gradient(180deg,#172b20,#142219)!important;border:1px solid var(--co-line)!important;border-radius:18px!important;padding:12px!important;box-shadow:0 16px 42px #0003}
    #adminNav:before{content:'YÖNETİM MENÜSÜ';font-size:10px;letter-spacing:1.8px;color:#c6a653;padding:12px 12px 14px}
    #adminNav .co-nav-group{padding:13px 11px 5px;color:#8fa394;font-size:10px;font-weight:800;letter-spacing:1.4px}
    #adminNav button{border:1px solid transparent;border-radius:11px!important;min-height:44px;padding:11px 12px!important;transition:background .15s,border-color .15s}
    #adminNav button:hover{background:#ffffff0b;border-color:#405b48}
    #adminNav button[aria-current="page"]{background:linear-gradient(100deg,#e8c96d,#d4a83f)!important;color:#182219!important;box-shadow:0 5px 18px #d4a83f22}
    #adminContent{background:linear-gradient(155deg,#1b2b21,#17241c)!important;border:1px solid var(--co-line)!important;border-radius:20px!important;padding:clamp(14px,2vw,26px)!important;box-shadow:0 18px 50px #0003}
    #adminContent>section,#adminContent>div>section{border-color:#405746}
    #adminContent h2{font-size:clamp(21px,2.3vw,27px);color:#f0ce77}
    #statistics>div{gap:12px!important}
    #statistics>div>div{position:relative;overflow:hidden;border-radius:15px!important;background:linear-gradient(145deg,#263b2d,#1a2a21)!important;border:1px solid #48614d!important;box-shadow:0 8px 22px #0002}
    #statistics>div>div:after{content:'';position:absolute;right:-24px;top:-30px;width:85px;height:85px;border:1px solid #e5bd6526;border-radius:50%}
    #statistics>div>div small{color:#b9c9ba}
    #statistics>div>div h3{color:#f1d27e!important;font-size:clamp(18px,2vw,24px)!important}
    .co-modal-trigger{display:block;width:100%;margin:18px 0;padding:15px 18px;border:1px solid #b99a50!important;border-radius:14px!important;background:linear-gradient(110deg,#d8b64e,#c99c34)!important;color:#172018!important;font-weight:800;font-size:16px}
    .co-admin-dialog{width:min(92vw,620px);max-height:82dvh;overflow:auto;padding:20px;border:1px solid #8e7848;border-radius:20px;background:linear-gradient(155deg,#1d3024,#142119);color:#f5f0df;box-shadow:0 24px 80px #000b}
    .co-admin-dialog::backdrop{background:#000b;backdrop-filter:blur(5px)}
    .co-dialog-head{display:flex;align-items:center;justify-content:space-between;gap:12px;margin-bottom:14px}
    .co-dialog-head h3{margin:0;color:#f2d27e;font-size:20px}
    .co-dialog-head button{width:auto;margin:0;padding:9px 13px;border:1px solid #607563;border-radius:10px;background:#26372b;color:#f3e8c8}
    .co-metrics-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(145px,1fr));gap:10px}.co-metric-card{position:relative;overflow:hidden;border-radius:15px!important;background:linear-gradient(145deg,#263b2d,#1a2a21)!important;border:1px solid #48614d!important;box-shadow:0 8px 22px #0002}.co-metric-card small{color:#b9c9ba}.co-metric-card h3{color:#f1d27e!important;font-size:clamp(18px,2vw,24px)!important;margin-bottom:0}
    .co-admin-dialog .co-quick-grid{margin:0}
    .co-quick-title{margin:24px 0 10px;color:#f2d27e;font-size:18px;font-weight:800}
    .co-quick-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(170px,1fr));gap:10px;margin:12px 0 20px}
    .co-quick-card{display:flex;flex-direction:column;align-items:flex-start;text-align:left;gap:6px;padding:15px!important;min-height:105px;border:1px solid #4b624e!important;border-radius:14px!important;background:linear-gradient(145deg,#24392b,#1a2b21)!important;color:#f5e9c9!important}
    .co-quick-card b{font-size:15px}.co-quick-card small{color:#b8c6b9;font-weight:500}
    .co-quick-card:hover{border-color:#e5bd65!important;transform:translateY(-1px)}
    #status{padding:10px 12px;border-left:3px solid var(--co-gold);background:#1d2c22;border-radius:8px}
    #logout{max-width:100%;margin-top:14px}
    #finance details{background:linear-gradient(145deg,#1e3327,#17271e)!important;border-color:#49634e!important}
    #finance summary{color:#f0d17b;font-size:15px;font-weight:800}
    @media(max-width:700px){
      .co-admin-hero{padding:15px;align-items:flex-start}.co-admin-brand img{width:52px;height:52px}.co-admin-live{font-size:10px;padding:7px 9px}
      #adminLayout{grid-template-columns:1fr!important}
      #adminNav{background:#14251b!important}
      #adminContent{padding:14px!important}
      .co-quick-grid{grid-template-columns:repeat(2,minmax(0,1fr))}
      .co-quick-card{min-height:96px;padding:12px!important}
    }
  `;
  document.head.append(style);
  const dashboard=document.getElementById('dashboard'),layout=document.getElementById('adminLayout'),nav=document.getElementById('adminNav'),stats=document.getElementById('statistics');
  if(!dashboard||!layout||!nav||!stats)return;
  const hero=document.createElement('header');hero.className='co-admin-hero';
  const back=document.createElement('button');back.type='button';back.className='co-admin-back';back.textContent='← Geri';back.onclick=()=>{if(history.length>1)history.back();else location.href='./'};hero.append(back);
  const brand=document.createElement('div');brand.className='co-admin-brand';
  const logo=document.createElement('img');logo.src='./logo.png';logo.alt='Çadır Outlet';
  const copy=document.createElement('div');const title=document.createElement('h1');title.textContent='İşletme kontrol merkezi';const subtitle=document.createElement('p');subtitle.textContent='Operasyon, müşteri ve finans yönetimi';copy.append(title,subtitle);brand.append(logo,copy);
  const live=document.createElement('span');live.className='co-admin-live';live.textContent='● YÖNETİM OTURUMU';hero.append(brand,live);layout.parentElement.insertBefore(hero,layout);
  const groups=[
    ['GENEL',['statistics','finance']],
    ['OPERASYON',['suspensionRequests','callbackRequests','appIssueReports','shipments']],
    ['MÜŞTERİ VE ÜYELİK',['customers','stars']],
    ['MAĞAZA',['catalog','payments','campaign']],
    ['YÖNETİM',['branding','pttIntegration','staff']]
  ];
  const buttons=new Map([...nav.querySelectorAll('button')].map(b=>[b.id.replace('nav-',''),b]));
  for(const [label,ids] of groups){const visible=ids.some(id=>buttons.has(id));if(!visible)continue;const marker=document.createElement('div');marker.className='co-nav-group';marker.textContent=label;const first=ids.map(id=>buttons.get(id)).find(Boolean);if(first)nav.insertBefore(marker,first)}
  const quickTitle=document.createElement('button');quickTitle.type='button';quickTitle.className='co-modal-trigger co-quick-trigger';quickTitle.textContent='Hızlı işlem merkezini aç';
  const quick=document.createElement('div');quick.className='co-quick-grid';
  const shortcuts=[
    ['finance','₺','Finans ve raporlar','Alış, ödeme ve kârlılık'],
    ['shipments','▣','Gönderileri yönet','Tartım ve onay işlemleri'],
    ['customers','♙','Müşteriler','Müşteri geçmişi ve kayıtları'],
    ['stars','★','Yıldız üyelikleri','Üyelik ve ödül yönetimi'],
    ['appIssueReports','⚑','Sorun bildirimleri','Müşteri bildirimlerini incele'],
    ['staff','⚙','Personel yönetimi','Yetki ve erişim kontrolü']
  ];
  const quickDialog=document.createElement('dialog');quickDialog.className='co-admin-dialog';const quickHead=document.createElement('div');quickHead.className='co-dialog-head';const quickHeading=document.createElement('h3');quickHeading.textContent='Hızlı işlem merkezi';const quickClose=document.createElement('button');quickClose.type='button';quickClose.textContent='Kapat';quickClose.onclick=()=>quickDialog.close();quickHead.append(quickHeading,quickClose);quickDialog.append(quickHead,quick);
  for(const [id,icon,label,desc] of shortcuts){const b=document.createElement('button');b.type='button';b.className='co-quick-card';const strong=document.createElement('b');strong.textContent=icon+'  '+label;const small=document.createElement('small');small.textContent=desc;b.append(strong,small);b.onclick=()=>{quickDialog.close();const target=buttons.get(id);if(target&&!target.hidden)target.click();else if(typeof status==='function')status('Bu bölüm için hesabınızda yetki bulunmuyor.')};quick.append(b)}
  quickTitle.onclick=()=>quickDialog.showModal();document.body.append(quickDialog);
  const mountQuick=()=>{if(!quickTitle.isConnected)stats.append(quickTitle)};
  new MutationObserver(mountQuick).observe(stats,{childList:true});
  mountQuick();
})();