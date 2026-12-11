(() => {
  const style=document.createElement('style');
  style.textContent=`
    :root{color-scheme:dark;--co-blue:#087BFF;--co-green:#00E88A;--co-yellow:#FFE600;--co-bg:#07131B;--co-panel:#0D1D27;--co-line:#18516A}
    body{background:radial-gradient(ellipse at 10% 0%,#082c50 0,transparent 34%),radial-gradient(ellipse at 90% 30%,#063b2d 0,transparent 36%),#07131B!important;color:#F2FAFF}
    main{position:relative;max-width:1440px!important;padding:clamp(14px,2.5vw,34px)!important;overflow:hidden}
    main>small{display:block;color:#55B9FF!important;letter-spacing:3px!important;font-size:11px!important}
    main>h1{font-size:clamp(27px,4vw,44px)!important;letter-spacing:-1.5px!important;margin:10px 0 24px!important;background:linear-gradient(90deg,#087BFF,#00E88A 55%,#FFE600);-webkit-background-clip:text;background-clip:text;color:transparent!important}
    #dashboard{padding:0!important;background:transparent!important}
    .co-admin-masthead{position:absolute;right:clamp(14px,2.5vw,34px);top:clamp(30px,4vw,48px);width:104px;height:104px;object-fit:contain;filter:drop-shadow(0 0 14px #087BFF66);pointer-events:none}
    .co-admin-hero{position:relative;display:flex;align-items:center;justify-content:space-between;gap:18px;padding:28px 30px;margin:8px 0 24px;border:1px solid #087BFF;border-radius:24px;background:linear-gradient(110deg,#082B4A 0%,#073D37 68%,#263000 100%);box-shadow:0 0 22px #087BFF28,0 0 28px #00E88A17,inset 0 0 24px #00E88A0b}
    .co-admin-hero:after{content:'';position:absolute;inset:0;border-radius:inherit;pointer-events:none;background:linear-gradient(110deg,transparent 35%,#00E88A12 65%,#FFE60012)}
    .co-admin-brand{display:flex;align-items:center;gap:22px;min-width:0;position:relative;z-index:1}
    .co-admin-brand img{width:116px;height:116px;object-fit:contain;border-radius:22px;image-rendering:auto;filter:drop-shadow(0 3px 14px #e5bd6555)}
    .co-admin-brand>div{border-left:2px solid #00E88A;padding-left:24px}
    .co-admin-brand h1{font-size:clamp(26px,3.4vw,42px);line-height:1.12;margin:0 0 10px;background:linear-gradient(90deg,#FFE600,#00E88A);-webkit-background-clip:text;background-clip:text;color:transparent;letter-spacing:-1px}
    .co-admin-brand p{margin:0;color:#B8D9EA;font-size:17px}
    .co-admin-live{position:relative;z-index:1;white-space:nowrap;border:1px solid #00E88A;border-radius:999px;padding:12px 17px;color:#C6FFE8;background:#063D2C;font-size:13px;font-weight:800;box-shadow:0 0 18px #00E88A35}
    #adminLayout{grid-template-columns:280px minmax(0,1fr)!important;gap:22px!important;align-items:stretch!important}
    #adminNav{background:linear-gradient(180deg,#061E2B,#071722)!important;border:1px solid #087BFF!important;border-radius:24px!important;padding:14px!important;box-shadow:0 0 22px #087BFF2b,inset 0 0 20px #087BFF0c}
    #adminNav:before{content:' ';display:block;height:150px;margin:4px 6px 10px;background:url('./logo.svg') center/contain no-repeat;filter:drop-shadow(0 0 12px #087BFF66)}
    #adminNav .co-nav-group{padding:14px 12px 6px;color:#55B9FF;font-size:10px;font-weight:800;letter-spacing:1.6px}
    #adminNav button{border:1px solid transparent;border-radius:13px!important;min-height:52px;padding:12px 14px!important;color:#E6F5FF!important;transition:background .15s,border-color .15s,box-shadow .15s}
    #adminNav button:hover{background:#087BFF18!important;border-color:#087BFF66!important;box-shadow:0 0 12px #087BFF22}
    #adminNav button[aria-current="page"]{background:linear-gradient(100deg,#8DDB00,#FFE600)!important;color:#07131B!important;border-color:#FFE600!important;box-shadow:0 0 18px #FFE60055}
    #adminContent{min-width:0;background:linear-gradient(155deg,#0D2634,#0A1B25)!important;border:1px solid #087BFF!important;border-radius:24px!important;padding:clamp(16px,2.3vw,30px)!important;box-shadow:0 0 20px #087BFF20,0 18px 50px #0005}
    #adminContent>section,#adminContent>div>section{border-color:#18516A!important;background:linear-gradient(145deg,#102B38,#0A1D28)!important}
    #adminContent h2{font-size:clamp(21px,2.3vw,29px);background:linear-gradient(90deg,#B6FFE0,#FFE600);-webkit-background-clip:text;background-clip:text;color:transparent}
    #statistics{position:relative;display:flex;flex-direction:column}#statistics>h2{order:0}#statistics>button.co-quick-trigger{order:1}#statistics>button.co-stat-view{order:2}#statistics>button.co-stat-refresh{order:3}
    #statistics>h2{font-size:clamp(23px,2.5vw,30px)!important;margin:0 0 20px!important}
    #statistics>button{display:block;width:100%;min-height:76px;margin:12px 0!important;padding:18px 22px!important;border-radius:19px!important;font-size:clamp(16px,2vw,21px)!important;font-weight:800!important;text-align:center!important;box-shadow:0 0 18px #087BFF33!important}
    #statistics>button.co-quick-trigger{background:linear-gradient(100deg,#087BFF,#0754B8)!important;color:#fff!important;border:2px solid #27B8FF!important;box-shadow:0 0 18px #087BFF88,inset 0 0 18px #55B9FF22!important}
    #statistics>button.co-stat-view{background:linear-gradient(100deg,#006A36,#00B85C)!important;color:#fff!important;border:2px solid #00E88A!important;box-shadow:0 0 18px #00E88A77,inset 0 0 18px #00E88A22!important}
    #statistics>button.co-stat-refresh{background:linear-gradient(100deg,#B6A900,#FFE600)!important;color:#07131B!important;border:2px solid #FFE600!important;box-shadow:0 0 18px #FFE60077,inset 0 0 18px #FFE60022!important}
    #statistics>button:hover{transform:translateY(-1px);filter:brightness(1.08)}
    .co-metrics-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(145px,1fr));gap:10px}
    .co-metric-card{position:relative;overflow:hidden;border-radius:15px!important;background:linear-gradient(145deg,#0B3450,#0D2C29)!important;border:1px solid #087BFF!important;box-shadow:0 0 14px #087BFF22!important}
    .co-metric-card small{color:#B8CBD8!important}.co-metric-card h3{color:#FFE600!important;font-size:clamp(18px,2vw,24px)!important;margin-bottom:0}
    .co-modal-trigger{display:block;width:100%;margin:18px 0;padding:15px 18px;border:1px solid #087BFF!important;border-radius:14px!important;background:linear-gradient(110deg,#087BFF,#0754B8)!important;color:#fff!important;font-weight:800;font-size:16px}
    .co-admin-dialog{width:min(92vw,620px);max-height:82dvh;overflow:auto;padding:20px;border:1px solid #087BFF;border-radius:20px;background:linear-gradient(155deg,#102936,#081923);color:#F2FAFF;box-shadow:0 0 24px #087BFF33,0 24px 80px #000b}
    .co-admin-dialog::backdrop{background:#000b;backdrop-filter:blur(5px)}
    .co-dialog-head{display:flex;align-items:center;justify-content:space-between;gap:12px;margin-bottom:14px}
    .co-dialog-head h3{margin:0;color:#FFE600;font-size:20px}
    .co-dialog-head button{width:auto;margin:0;padding:9px 13px;border:1px solid #087BFF;border-radius:10px;background:#0A2635;color:#55B9FF}
    .co-quick-title{margin:24px 0 10px;color:#FFE600;font-size:18px;font-weight:800}
    .co-quick-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(170px,1fr));gap:10px;margin:12px 0 20px}
    .co-quick-card{display:flex;flex-direction:column;align-items:flex-start;text-align:left;gap:6px;padding:15px!important;min-height:105px;border:1px solid #087BFF!important;border-radius:14px!important;background:linear-gradient(145deg,#0B3450,#0D2C29)!important;color:#F2FAFF!important}
    .co-quick-card b{font-size:15px;color:#FFE600}.co-quick-card small{color:#B8CBD8;font-weight:500}
    .co-quick-card:hover{border-color:#00E88A!important;box-shadow:0 0 14px #00E88A33;transform:translateY(-1px)}
    #status{padding:10px 12px;border-left:3px solid #00E88A;background:#0B2A2A;border-radius:8px;color:#FFE600!important}
    #logout{max-width:100%;margin-top:14px;background:transparent!important;color:#FFE600!important;border:1px solid #FFE600!important;box-shadow:0 0 12px #FFE60022}
    #finance details{background:linear-gradient(145deg,#0B2B39,#0A1D28)!important;border-color:#18516A!important}
    #finance summary{color:#FFE600;font-size:15px;font-weight:800}
    .co-admin-wave{height:74px;margin:16px 0 4px;pointer-events:none;background:center/100% 100% no-repeat url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 1200 90' preserveAspectRatio='none'%3E%3Cdefs%3E%3ClinearGradient id='g' x1='0' x2='1'%3E%3Cstop stop-color='%23087BFF'/%3E%3Cstop offset='.5' stop-color='%2300E88A'/%3E%3Cstop offset='1' stop-color='%23FFE600'/%3E%3C/linearGradient%3E%3Cfilter id='b'%3E%3CfeGaussianBlur stdDeviation='5'/%3E%3C/filter%3E%3C/defs%3E%3Cpath d='M0 58 C180 -8 250 110 440 56 S700 10 850 58 S1060 12 1200 25' fill='none' stroke='url(%23g)' stroke-width='9' opacity='.35' filter='url(%23b)'/%3E%3Cpath d='M0 58 C180 -8 250 110 440 56 S700 10 850 58 S1060 12 1200 25' fill='none' stroke='url(%23g)' stroke-width='3'/%3E%3C/svg%3E")}
    #adminNav button:focus-visible,button:focus-visible,a:focus-visible,input:focus-visible,select:focus-visible,textarea:focus-visible{outline:2px solid #00E88A;outline-offset:3px}
    @media(max-width:700px){
      main{padding:14px 14px 28px!important}
      main>h1{max-width:calc(100% - 72px);font-size:27px!important}
      .co-admin-masthead{width:64px;height:64px;top:24px;right:14px}
      .co-admin-hero{padding:16px;align-items:flex-start;gap:8px;border-radius:18px}
      .co-admin-brand{gap:12px}.co-admin-brand img{width:82px;height:82px;border-radius:16px}
      .co-admin-brand>div{padding-left:12px}.co-admin-brand h1{font-size:23px}.co-admin-brand p{font-size:12px}
      .co-admin-live{font-size:9px;padding:7px 8px;max-width:120px;white-space:normal;text-align:center}
      #adminLayout{grid-template-columns:1fr!important;gap:12px!important}
      #adminNav{background:linear-gradient(180deg,#061E2B,#071722)!important}
      #adminNav:before{height:90px}
      #adminContent{padding:14px!important}
      #statistics>button{min-height:66px;padding:14px!important}
      .co-quick-grid{grid-template-columns:repeat(2,minmax(0,1fr))}
      .co-quick-card{min-height:96px;padding:12px!important}
      .co-admin-wave{height:48px}
    }
    .co-compact-tool{margin:10px 0!important;padding:0!important;border:1px solid #18516A!important;border-radius:13px!important;background:#0B202B!important}
    .co-compact-tool>summary{padding:12px 14px;color:#BDEBFF;font-size:14px;font-weight:750;list-style:none}
    .co-compact-tool>summary::-webkit-details-marker{display:none}
    .co-compact-tool>summary:before{content:'＋';display:inline-block;margin-right:9px;color:#FFE600}
    .co-compact-tool[open]>summary:before{content:'−'}
    .co-compact-tool-body{padding:0 14px 14px}
    #rejectedDispositionQueue>button{width:auto!important;min-height:38px!important;margin:8px 0!important;padding:8px 12px!important;font-size:13px!important}
    #rejectedDispositionQueue>p{margin:8px 0;font-size:13px;line-height:1.4;color:#C5D8E2}
    #barcodeScannerPanel p{margin:8px 0;font-size:13px}
    #barcodeScannerPanel button{width:100%;min-height:44px;margin:8px 0!important;padding:10px!important;font-size:14px!important}
    #barcodeScannerPanel label{display:block;font-size:13px;font-weight:700;color:#B8D9EA}
    #barcodeScannerPanel input{margin:6px 0 0}
    #shipments>.financeFilters{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:8px;margin:12px 0!important}
    #shipments>.financeFilters>*{margin:0!important}
    #shipments>.financeFilters button{min-height:42px!important;padding:8px!important;font-size:14px!important}
    #shipments>p{margin:8px 0;font-size:13px;color:#B8CBD8}
    @media(max-width:700px){#shipments>.financeFilters{gap:7px;margin:9px 0!important}#rejectedDispositionQueue>summary,#barcodeScannerPanel>summary{padding:11px 12px}}
    /* EXPERIMENT: LIGHT ADMIN THEME — preserve action button colors */
    :root{color-scheme:light;--co-bg:#F5F7FA;--co-panel:#FFFFFF;--co-line:#DCE4EC}
    body{background:#F5F7FA!important;color:#172B3A!important}
    #adminLayout,#dashboard{color:#172B3A!important}
    #adminNav,#adminContent,.co-admin-hero,.co-admin-dialog{background:#FFFFFF!important;color:#172B3A!important;border-color:#D6E0E9!important;box-shadow:0 5px 20px #19324a12!important}
    #adminNav:before{filter:none!important}
    #adminNav .co-nav-group{color:#087BFF!important}
    #adminNav button{color:#33485C!important}
    #adminNav button[aria-current="page"]{background:linear-gradient(100deg,#087BFF,#0754B8)!important;color:#FFFFFF!important;border-color:#087BFF!important;box-shadow:none!important}
    #adminContent>section,#adminContent>div>section,#adminContent details,.co-compact-tool{background:#FFFFFF!important;border-color:#DCE4EC!important;box-shadow:none!important}
    #adminContent h2,#adminContent h3,#adminContent label,#adminContent summary{color:#24394D!important}
    #adminContent p,#adminContent small,.approvalFilterHelp{color:#627386!important}
    #adminContent input:not([type=checkbox]),#adminContent select,#adminContent textarea,#barcodeScannerPanel input{background:#FFFFFF!important;color:#172B3A!important;border-color:#C9D5E0!important}
    #adminContent input::placeholder,#adminContent textarea::placeholder{color:#8795A3!important}
    #adminContent button:not(.co-stat-view):not(.co-quick-trigger):not(.co-stat-refresh):not(.co-quick-card):not(#logout){box-shadow:none}
    .co-admin-hero{background:linear-gradient(110deg,#FFFFFF,#F0F7FC)!important}
    .co-admin-brand>div{border-left-color:#00B878!important}
    .co-admin-brand h1{background:none!important;color:#172B3A!important}
    .co-admin-brand p{color:#627386!important}
    .co-admin-live{background:#E8FFF4!important;color:#087C51!important;box-shadow:none!important}
    #statistics>div>div,.co-metric-card,.co-quick-card{background:#F7FAFC!important;border:1px solid #DCE4EC!important;box-shadow:none!important;color:#172B3A!important}
    .co-metric-card small,.co-quick-card small{color:#627386!important}
    .co-metric-card h3,.co-quick-card b{color:#087BFF!important}
    .co-quick-card{color:#172B3A!important}
    .co-admin-dialog{color:#172B3A!important}
    .co-dialog-head h3{color:#172B3A!important}
    #status{background:#E8FFF4!important;color:#126B4C!important;border-left-color:#00B878!important}
    #logout{background:#FFFFFF!important;color:#A07800!important;border-color:#D6B638!important}
    #barcodeScannerPanel>summary,#rejectedDispositionQueue>summary{color:#24394D!important}
    #barcodeScannerPanel p,#barcodeScannerPanel label,#rejectedDispositionQueue>p,#shipments>p{color:#627386!important}
    #adminContent .financeEntry{border-bottom-color:#E4EAF0!important}
    #adminContent .financeEntry strong{color:#087BFF!important}
    #adminContent .receipt-upload-picker{background:#F7FAFC!important;color:#087BFF!important;border-color:#087BFF!important}
    #adminContent .receipt-upload-picker input{background:#FFFFFF!important;color:#172B3A!important}
    .co-admin-wave{opacity:.45}
  `;


    /* FINAL LIGHT THEME POLISH */
    #adminContent>section,#adminContent>div>section,#adminNav,.co-admin-hero,.co-admin-dialog{
      border:1.5px solid #CBD8E4!important;
    }
    #statistics .co-quick-trigger,
    #statistics .co-stat-view,
    #statistics .co-stat-refresh,
    #adminContent .co-quick-card{
      box-shadow:0 3px 10px #17324a12!important;
      filter:none!important;
    }
    #statistics .co-quick-trigger{
      box-shadow:0 3px 10px #087BFF20!important;
    }
    #statistics .co-stat-view{
      box-shadow:0 3px 10px #00A86B20!important;
    }
    #statistics .co-stat-refresh{
      box-shadow:0 3px 10px #D8B90020!important;
    }
    .co-admin-brand img{
      filter:drop-shadow(0 0 7px #D8B63855)!important;
    }
    #adminContent .co-compact-tool,
    #adminContent details,
    #adminContent .co-metric-card{
      border:1.5px solid #D1DDE7!important;
    }
  document.head.append(style);
  const dashboard=document.getElementById('dashboard'),layout=document.getElementById('adminLayout'),nav=document.getElementById('adminNav'),stats=document.getElementById('statistics');
  if(!dashboard||!layout||!nav||!stats)return;
  const hero=document.createElement('header');hero.className='co-admin-hero';
  const brand=document.createElement('div');brand.className='co-admin-brand';
  const logo=document.createElement('img');logo.src='./logo.svg';logo.alt='Çadır Outlet';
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
  const quickTitle=document.createElement('button');quickTitle.type='button';quickTitle.className='co-modal-trigger co-quick-trigger';if(quickTitle.textContent!=='⚡  Hızlı işlem merkezini aç')quickTitle.textContent='⚡  Hızlı işlem merkezini aç';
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
  const mountQuick=()=>{
    if(!quickTitle.isConnected)stats.append(quickTitle);
    const view=[...stats.querySelectorAll('button')].find(b=>b.textContent.trim()==='İstatistikleri görüntüle');
    const refresh=[...stats.querySelectorAll('button')].find(b=>b.textContent.toLocaleLowerCase('tr').includes('istatistikleri yenile'));
    if(view){view.classList.add('co-stat-view');if(view.textContent!=='▥  İstatistikleri görüntüle')view.textContent='▥  İstatistikleri görüntüle'}
    if(refresh){refresh.classList.add('co-stat-refresh');if(refresh.textContent!=='↻  İstatistikleri yenile')refresh.textContent='↻  İstatistikleri yenile'}
    if(quickTitle.textContent!=='⚡  Hızlı işlem merkezini aç')quickTitle.textContent='⚡  Hızlı işlem merkezini aç';
  };
  new MutationObserver(mountQuick).observe(stats,{childList:true,subtree:true});
  mountQuick();
  const wave=document.createElement('div');wave.className='co-admin-wave';layout.parentElement.insertBefore(wave,layout.nextSibling);
})();