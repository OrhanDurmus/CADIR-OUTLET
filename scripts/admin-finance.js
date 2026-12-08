(() => {
  const root = document.getElementById('finance');
  if (!root || typeof db === 'undefined') return;
  const money = n => Number(n || 0).toLocaleString('tr-TR',{minimumFractionDigits:2,maximumFractionDigits:2})+' ₺';
  const today = new Intl.DateTimeFormat('sv-SE',{timeZone:'Europe/Istanbul'}).format(new Date());
  let entries = [], revenue = 0, channel = null;
  const make = (tag, text, cls) => { const n=document.createElement(tag); if(text!==undefined)n.textContent=text; if(cls)n.className=cls; return n; };
  const panel = make('section'); panel.className='finance-extra'; panel.style.cssText='padding:16px;margin-top:16px';
  const heading=make('h3','İşletme finans kayıtları'); panel.append(heading);
  const note=make('p','Alış ve gider kayıtları buradan girilir. Tahsilat, mevcut onaylı gönderi ödeme kayıtlarından hesaplanır.'); panel.append(note);
  const summary=make('div'); summary.style.cssText='display:grid;grid-template-columns:repeat(auto-fit,minmax(145px,1fr));gap:10px'; panel.append(summary);
  const sections=make('div'); panel.append(sections);
  const section=(title)=>{const d=make('details');d.open=true;d.style.cssText='margin:12px 0;padding:14px;background:#14241b;border:1px solid #405344;border-radius:12px';d.append(make('summary',title));const body=make('div');body.style.marginTop='12px';d.append(body);sections.append(d);return body};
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
    form.onsubmit=async e=>{e.preventDefault();try{const amount=Number(total.value),paidValue=Number(paid.value);if(!desc.value.trim()||!date.value||amount<0||paidValue<0||paidValue>amount)throw Error('Açıklama, tarih ve tutarları kontrol edin.');save.disabled=true;const result=await db.from('business_finance_entries').insert({entry_type:type,description:desc.value.trim(),supplier:supplier.value.trim()||null,quantity:Number(qty.value)||0,unit:unit.value.trim()||'adet',unit_cost:Number(cost.value)||0,total_amount:amount,paid_amount:paidValue,payment_method:method.value.trim()||null,entry_date:date.value,notes:memo.value.trim()||null}).select('id').single();if(result.error)throw result.error;form.reset();qty.value='1';date.value=today;await refresh();}catch(err){if(typeof status==='function')status('Finans kaydı eklenemedi: '+(err.message||'Hata'));}finally{save.disabled=false}};
    target.append(form);
  }
  addEntryForm('purchase',purchases);addEntryForm('expense',expenses);
  const renderRows=(target,rows)=>{target.replaceChildren();if(!rows.length){target.append(make('p','Henüz kayıt yok.'));return}for(const x of rows.slice(0,100)){const p=make('p');p.className='financeEntry';p.append(make('strong',x.description+' · '+money(x.total_amount)),make('small',(x.entry_date||'')+' · '+(x.supplier||'Tedarikçi belirtilmedi')+' · Ödenen '+money(x.paid_amount)+' / Kalan '+money(Number(x.total_amount)-Number(x.paid_amount))+' · '+x.quantity+' '+x.unit));target.append(p)}};
  function render(){
    const buys=entries.filter(x=>x.entry_type==='purchase'), costs=entries.filter(x=>x.entry_type==='expense');
    const purchaseTotal=buys.reduce((n,x)=>n+Number(x.total_amount),0), purchasePaid=buys.reduce((n,x)=>n+Number(x.paid_amount),0);
    const expenseTotal=costs.reduce((n,x)=>n+Number(x.total_amount),0), expensePaid=costs.reduce((n,x)=>n+Number(x.paid_amount),0);
    const totalQty=buys.reduce((n,x)=>n+Number(x.quantity),0);
    const paidOut=purchasePaid+expensePaid, estimate=revenue-purchaseTotal-expenseTotal;
    summary.replaceChildren();
    for(const [k,v] of [['Alınan ürün miktarı',totalQty.toLocaleString('tr-TR')+' '+(new Set(buys.map(x=>x.unit)).size===1?(buys[0]?.unit||'birim'):'(farklı birimler)')],['Ürün alış toplamı',money(purchaseTotal)],['Toplam yapılan ödeme',money(paidOut)],['Tahsil edilen gönderi tutarı',money(revenue)],['Gider toplamı',money(expenseTotal)],['Tahmini nakit farkı',money(estimate)]]){const c=make('div');c.style.cssText='padding:12px;border:1px solid #526b56;border-radius:10px';c.append(make('small',k),make('h3',v));summary.append(c)}
    renderRows(purchases,buys);renderRows(expenses,costs);
    payments.replaceChildren(make('p','Ürün ve gider kayıtları için yapılan ödemeler: '+money(paidOut)),make('p','Ürün alış ödemesi: '+money(purchasePaid)),make('p','Gider ödemesi: '+money(expensePaid)),make('small','Bu değerler kayıt formunda girilen fiili ödenen tutarların toplamıdır.'));
    profitability.replaceChildren(make('p','Tahsil edilen gönderi tutarı: '+money(revenue)),make('p','Ürün alış maliyeti (stok dahil): − '+money(purchaseTotal)),make('p','İşletme giderleri: − '+money(expenseTotal)),make('h3','Tahmini nakit farkı: '+money(estimate)),make('small','Bu gösterge stok maliyetini satın alma anında gider yazar; satılan ürünün gerçek maliyetine dayalı muhasebe kârı değildir. Stok ve satış maliyeti takibi eklenmeden kesin net kâr olarak yorumlanmamalıdır.'));
    history.replaceChildren();renderRows(history,entries.slice().sort((a,b)=>String(b.entry_date).localeCompare(String(a.entry_date))));
    report.replaceChildren();const from=input(report,'Başlangıç tarihi','date',today.slice(0,7)+'-01'),to=input(report,'Bitiş tarihi','date',today);const out=make('div');report.append(out);const renderPeriod=()=>{out.replaceChildren();const rows=entries.filter(x=>x.entry_date>=from.value&&x.entry_date<=to.value);const paid=rows.reduce((n,x)=>n+Number(x.paid_amount),0),sum=rows.reduce((n,x)=>n+Number(x.total_amount),0);out.append(make('p',rows.length+' kayıt · Toplam '+money(sum)+' · Ödenen '+money(paid)));};from.onchange=to.onchange=renderPeriod;renderPeriod();const csv=make('button','Finans kayıtlarını CSV indir');csv.type='button';csv.onclick=()=>{const rows=[['Tür','Açıklama','Tedarikçi','Miktar','Birim','Birim maliyet','Toplam','Ödenen','Tarih','Ödeme yöntemi','Not'],...entries.map(x=>[x.entry_type,x.description,x.supplier||'',x.quantity,x.unit,x.unit_cost,x.total_amount,x.paid_amount,x.entry_date,x.payment_method||'',x.notes||''])];const data='\uFEFF'+rows.map(r=>r.map(v=>'"'+String(v??'').replaceAll('"','""')+'"').join(';')).join('\r\n');const a=make('a');a.href=URL.createObjectURL(new Blob([data],{type:'text/csv;charset=utf-8'}));a.download='cadir-finans-'+today+'.csv';a.click();setTimeout(()=>URL.revokeObjectURL(a.href),1000)};report.append(csv);
  }
  async function refresh(){const [e,o]=await Promise.all([db.from('business_finance_entries').select('*').order('entry_date',{ascending:false}),db.from('shipment_operations').select('approved_amount,payment_status,stage').eq('payment_status','paid').neq('stage','rejected')]);if(e.error)throw e.error;if(o.error)throw o.error;entries=e.data||[];revenue=(o.data||[]).reduce((n,x)=>n+Number(x.approved_amount||0),0);render();}
  const original=typeof loadStatistics==='function'?loadStatistics:null;
  if(original){window.loadStatistics=async function(...args){const result=await original.apply(this,args);if(!panel.isConnected)root.append(panel);await refresh();return result;};}
  const refreshButton=make('button','Finans kayıtlarını yenile');refreshButton.type='button';refreshButton.onclick=()=>refresh().catch(e=>status('Finans verisi alınamadı: '+e.message));panel.append(refreshButton);
  root.append(panel);
  refresh().catch(e=>{const p=make('p','Finans kayıtları yüklenemedi. Yetki veya veritabanı kontrolü gerekli: '+(e.message||''));panel.append(p)});
  try{channel=db.channel('business-finance-live').on('postgres_changes',{event:'*',schema:'public',table:'business_finance_entries'},()=>refresh()).on('postgres_changes',{event:'*',schema:'public',table:'shipment_operations'},()=>refresh()).subscribe();}catch{}
})();