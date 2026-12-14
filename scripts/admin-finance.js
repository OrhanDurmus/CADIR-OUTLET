(() => {
  const root = document.getElementById('finance');
  if (!root || typeof db === 'undefined') return;
  const money = n => Number(n || 0).toLocaleString('tr-TR',{minimumFractionDigits:2,maximumFractionDigits:2})+' ₺';
  const today = new Intl.DateTimeFormat('sv-SE',{timeZone:'Europe/Istanbul'}).format(new Date());
  let entries = [], revenue = 0, channel = null;
  let refreshTimer, refreshGeneration = 0;
  const canRefresh = () => window.businessAdminMode && !document.getElementById('dashboard')?.hidden;
  function refreshSoon() {
    if (!canRefresh()) return;
    clearTimeout(refreshTimer);
    refreshTimer = setTimeout(() => {
      if (canRefresh()) refresh().catch(() => {});
    }, 150);
  }
  function stopRealtime() {
    refreshGeneration++;
    clearTimeout(refreshTimer);
    if (!channel) return;
    const oldChannel = channel;
    channel = null;
    void db.removeChannel(oldChannel);
  }
  function startRealtime() {
    if (channel || !canRefresh()) return;
    channel = db.channel('cadir:finance', { config: { private: true } });
    channel.on('broadcast', { event: 'changed' }, refreshSoon).subscribe((status, error) => {
      if (status === 'SUBSCRIBED') refreshSoon();
      if (status === 'CHANNEL_ERROR' && !error?.message?.includes('permission')) refreshSoon();
    });
  }
  window.stopCadirFinanceRealtime = stopRealtime;
  window.addEventListener('online', () => { startRealtime(); refreshSoon(); });
  document.addEventListener('visibilitychange', () => {
    if (!document.hidden) { startRealtime(); refreshSoon(); }
  });
  const make = (tag, text, cls) => { const n=document.createElement(tag); if(text!==undefined)n.textContent=text; if(cls)n.className=cls; return n; };
  const panel = make('section'); panel.className='finance-extra'; panel.style.cssText='padding:16px;margin-top:16px';
  const heading=make('h3','İşletme finans kayıtları'); panel.append(heading);
  const note=make('p','Alış ve gider kayıtları buradan girilir. Tahsilat, mevcut onaylı gönderi ödeme kayıtlarından hesaplanır.'); panel.append(note);
  const summary=make('div'); summary.style.cssText='display:grid;grid-template-columns:repeat(auto-fit,minmax(145px,1fr));gap:10px'; panel.append(summary);
  const sections=make('div'); panel.append(sections);
  const section=(title)=>{const d=make('details');d.open=false;d.style.cssText='margin:12px 0;padding:14px;background:#14241b;border:1px solid #405344;border-radius:12px';d.append(make('summary',title));const body=make('div');body.style.marginTop='12px';d.append(body);sections.append(d);return body};
  const purchases=section('01 · Ürün alımları');
  const payments=section('02 · Yapılan ödemeler');
  const expenses=section('03 · İşletme giderleri');
  const profitability=section('04 · Kârlılık özeti');
  const history=section('05 · Tüm finans kayıtları');
  const report=section('06 · Dönem raporu ve dışa aktarma');
  function input(form,label,type,value,required=true){const l=make('label',label);l.style.display='block';const i=make('input');i.type=type;i.value=value??'';i.required=required;i.style.width='100%';i.style.margin='6px 0 12px';l.append(i);form.append(l);return i}
  function addEntryForm(type, target){
    const form=make('form');form.style.cssText='border:1px solid #405344;border-radius:10px;padding:12px;margin-bottom:14px';
    const desc=input(form,type==='purchase'?'Ürün / malzeme adı':'Gider açıklaması','text','');
    const supplier=input(form,'Tedarikçi / alıcı','text','',false);
    const qty=input(form,'Miktar','number','1');qty.min='0';qty.step='0.001';
    const unit=input(form,'Birim (kg, adet, paket vb.)','text',type==='purchase'?'kg':'adet');
    const cost=input(form,'Birim maliyet (₺)','number','0');cost.min='0';cost.step='0.01';
    const total=input(form,'Toplam tutar (₺)','number','0');total.min='0';total.step='0.01';
    const paid=input(form,'Bu kayıt için yapılan ödeme (₺)','number','0');paid.min='0';paid.step='0.01';
    const date=input(form,'İşlem tarihi','date',today);
    const method=input(form,'Ödeme yöntemi','text','',false);
    const memo=input(form,'Not','text','',false);
    const calc=()=>{if(document.activeElement===total)return;total.value=(Math.max(0,Number(qty.value))*Math.max(0,Number(cost.value))).toFixed(2)};
    qty.oninput=cost.oninput=calc;
    const save=make('button','Kaydı ekle');save.type='submit';form.append(save);
    let pendingEntry;
    form.onsubmit=async e=>{
      e.preventDefault();
      if(save.disabled)return;
      try{
        const amount=Number(total.value),paidValue=Number(paid.value);
        if(!desc.value.trim()||!date.value||!Number.isFinite(amount)||!Number.isFinite(paidValue)||
            amount<0||paidValue<0||paidValue>amount)throw Error('Açıklama, tarih ve tutarları kontrol edin.');
        const entry={entry_type:type,description:desc.value.trim(),supplier:supplier.value.trim()||null,
          quantity:Number(qty.value)||0,unit:unit.value.trim()||'adet',unit_cost:Number(cost.value)||0,
          total_amount:amount,paid_amount:paidValue,payment_method:method.value.trim()||null,
          entry_date:date.value,notes:memo.value.trim()||null};
        const signature=JSON.stringify(entry);
        if(pendingEntry?.signature!==signature)pendingEntry={id:crypto.randomUUID(),signature};
        save.disabled=true;
        const result=await db.from('business_finance_entries').upsert(
          {id:pendingEntry.id,...entry},{onConflict:'id',ignoreDuplicates:true});
        if(result.error)throw result.error;
        pendingEntry=null;
        form.reset();
        qty.value='1';
        date.value=today;
        try{await refresh()}catch{status('Finans kaydı eklendi. Liste yenilenemedi.')}
      }catch(err){
        if(typeof status==='function')status('Finans kaydı eklenemedi: '+(err.message||'Hata'));
      }finally{save.disabled=false}
    };
    target.append(form);
  }
  addEntryForm('purchase',purchases);addEntryForm('expense',expenses);
  const purchaseRows=make('div'), expenseRows=make('div');
  purchases.append(purchaseRows);
  expenses.append(expenseRows);
  const renderRows=(target,rows)=>{target.replaceChildren();if(!rows.length){target.append(make('p','Henüz kayıt yok.'));return}for(const x of rows.slice(0,100)){const p=make('p');p.className='financeEntry';p.append(make('strong',x.description+' · '+money(x.total_amount)),make('small',(x.entry_date||'')+' · '+(x.supplier||'Tedarikçi belirtilmedi')+' · Ödenen '+money(x.paid_amount)+' / Kalan '+money(Number(x.total_amount)-Number(x.paid_amount))+' · '+x.quantity+' '+x.unit));target.append(p)}};
  function render(){
    const buys=entries.filter(x=>x.entry_type==='purchase'), costs=entries.filter(x=>x.entry_type==='expense');
    const purchaseTotal=buys.reduce((n,x)=>n+Number(x.total_amount),0), purchasePaid=buys.reduce((n,x)=>n+Number(x.paid_amount),0);
    const expenseTotal=costs.reduce((n,x)=>n+Number(x.total_amount),0), expensePaid=costs.reduce((n,x)=>n+Number(x.paid_amount),0);
    const totalQty=buys.reduce((n,x)=>n+Number(x.quantity),0);
    const paidOut=purchasePaid+expensePaid, estimate=revenue-purchaseTotal-expenseTotal;
    summary.replaceChildren();
    for(const [k,v] of [['Alınan ürün miktarı',totalQty.toLocaleString('tr-TR')+' '+(new Set(buys.map(x=>x.unit)).size===1?(buys[0]?.unit||'birim'):'(farklı birimler)')],['Ürün alış toplamı',money(purchaseTotal)],['Toplam yapılan ödeme',money(paidOut)],['Tahsil edilen gönderi tutarı',money(revenue)],['Gider toplamı',money(expenseTotal)],['Tahmini nakit farkı',money(estimate)]]){const c=make('div');c.style.cssText='padding:12px;border:1px solid #526b56;border-radius:10px';c.append(make('small',k),make('h3',v));summary.append(c)}
    renderRows(purchaseRows,buys);renderRows(expenseRows,costs);
    payments.replaceChildren(make('p','Ürün ve gider kayıtları için yapılan ödemeler: '+money(paidOut)),make('p','Ürün alış ödemesi: '+money(purchasePaid)),make('p','Gider ödemesi: '+money(expensePaid)),make('small','Bu değerler kayıt formunda girilen fiili ödenen tutarların toplamıdır.'));
    profitability.replaceChildren(make('p','Tahsil edilen gönderi tutarı: '+money(revenue)),make('p','Ürün alış maliyeti (stok dahil): − '+money(purchaseTotal)),make('p','İşletme giderleri: − '+money(expenseTotal)),make('h3','Tahmini nakit farkı: '+money(estimate)),make('small','Bu gösterge stok maliyetini satın alma anında gider yazar; satılan ürünün gerçek maliyetine dayalı muhasebe kârı değildir. Stok ve satış maliyeti takibi eklenmeden kesin net kâr olarak yorumlanmamalıdır.'));
    history.replaceChildren();renderRows(history,entries.slice().sort((a,b)=>String(b.entry_date).localeCompare(String(a.entry_date))));
    report.replaceChildren();const from=input(report,'Başlangıç tarihi','date',today.slice(0,7)+'-01'),to=input(report,'Bitiş tarihi','date',today);const out=make('div');report.append(out);const renderPeriod=()=>{out.replaceChildren();const rows=entries.filter(x=>x.entry_date>=from.value&&x.entry_date<=to.value);const paid=rows.reduce((n,x)=>n+Number(x.paid_amount),0),sum=rows.reduce((n,x)=>n+Number(x.total_amount),0);out.append(make('p',rows.length+' kayıt · Toplam '+money(sum)+' · Ödenen '+money(paid)));};from.onchange=to.onchange=renderPeriod;renderPeriod();const csv=make('button','Finans kayıtlarını CSV indir');csv.type='button';csv.onclick=()=>{const rows=[['Tür','Açıklama','Tedarikçi','Miktar','Birim','Birim maliyet','Toplam','Ödenen','Tarih','Ödeme yöntemi','Not'],...entries.map(x=>[x.entry_type,x.description,x.supplier||'',x.quantity,x.unit,x.unit_cost,x.total_amount,x.paid_amount,x.entry_date,x.payment_method||'',x.notes||''])];const data='\uFEFF'+rows.map(r=>r.map(v=>'"'+String(v??'').replaceAll('"','""')+'"').join(';')).join('\r\n');const a=make('a');a.href=URL.createObjectURL(new Blob([data],{type:'text/csv;charset=utf-8'}));a.download='cadir-finans-'+today+'.csv';a.click();setTimeout(()=>URL.revokeObjectURL(a.href),1000)};report.append(csv);
  }
  async function refresh(){const generation=++refreshGeneration;const [e,o]=await Promise.all([db.from('business_finance_entries').select('*').order('entry_date',{ascending:false}),db.rpc('admin_shipment_operations')]);if(generation!==refreshGeneration)return;if(e.error)throw e.error;if(o.error)throw o.error;entries=e.data||[];revenue=(o.data||[]).filter(x=>x.payment_status==='paid'&&x.stage!=='rejected').reduce((n,x)=>n+Number(x.approved_amount||0),0);render();}
  const financeSectionsObserver = new MutationObserver(() => {
    const targets = [...root.querySelectorAll(':scope > section')].filter(node => !node.dataset.collapsible);
    for (const section of targets) {
      const heading = section.querySelector('h3');
      if (!heading) continue;
      const title = heading.textContent.trim();
      const isPending = /Bekleyen ödenecek tutarlar/i.test(title);
      const isPayments = /Ödeme kayıtları/i.test(title);
      const isReport = /Finans raporu/i.test(title);
      if (!isPending && !isPayments && !isReport) continue;
      const details = document.createElement('details');
      details.dataset.financeFold = isPending ? 'pending' : isPayments ? 'payments' : 'report';
      details.open = false;
      details.style.cssText = 'margin:12px 0;padding:14px;border:1px solid '+(isPending?'#c99b37':'#49634e')+';border-radius:14px;background:'+(isPending?'linear-gradient(135deg,#3a3018,#20291f)':'linear-gradient(145deg,#1e3327,#17271e)');
      const summaryNode = document.createElement('summary');
      summaryNode.style.cssText = 'display:flex;align-items:center;justify-content:space-between;gap:10px;min-height:38px;color:'+(isPending?'#ffd56e':'#f0d17b')+';font-weight:850;font-size:16px;cursor:pointer;list-style:none';
      const label = document.createElement('span');
      const count = document.createElement('span');
      count.className = 'finance-pending-count';
      if (isPending) count.style.cssText='flex:none;padding:6px 11px;border-radius:999px;background:#f0c34f;color:#201a08;font-size:13px;font-weight:900;box-shadow:0 0 0 2px #f0c34f33,0 4px 14px #d9a52c44';
      summaryNode.append(label,count);
      const body=document.createElement('div');
      body.style.marginTop='12px';
      section.dataset.collapsible='true';
      section.parentNode.insertBefore(details,section);
      details.append(summaryNode,body);
      body.append(section);
      const update=()=>{
        const text=section.innerText||'';
        if(isPending){
          const match=text.match(/(\d+)\s+bekleyen ödeme/i);
          const n=match?Number(match[1]):0;
          label.textContent='Bekleyen ödemeler';
          count.textContent=n>0?n+' bekleyen':'Bekleyen yok';
          count.hidden=n===0;
          details.style.borderColor=n>0?'#f0c34f':'#49634e';
          details.style.background=n>0?'linear-gradient(135deg,#493817,#202a20)':'linear-gradient(145deg,#1e3327,#17271e)';
          summaryNode.style.color=n>0?'#ffdf83':'#f0d17b';
        } else {
          label.textContent=title;
          count.hidden=true;
        }
      };
      update();
      new MutationObserver(update).observe(section,{childList:true,subtree:true,characterData:true});
    }
  });
  financeSectionsObserver.observe(root,{childList:true,subtree:true});
  const original=typeof loadStatistics==='function'?loadStatistics:null;
  if(original){window.loadStatistics=async function(...args){const result=await original.apply(this,args);if(!panel.isConnected)root.append(panel);startRealtime();await refresh();return result;};}
  const refreshButton=make('button','Finans kayıtlarını yenile');refreshButton.type='button';refreshButton.onclick=()=>refresh().catch(e=>status('Finans verisi alınamadı: '+e.message));panel.append(refreshButton);
  root.append(panel);
})();