import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { createClient } from '@supabase/supabase-js';
import sharp from 'sharp';
const c=JSON.parse(await readFile(process.argv[2],'utf8'));
assert.ok(['127.0.0.1','localhost'].includes(new URL(c.API_URL).hostname));
const client=(key=c.ANON_KEY||c.PUBLISHABLE_KEY)=>createClient(c.API_URL,key,{auth:{persistSession:false,autoRefreshToken:false,detectSessionInUrl:false}});
const fixture=client(c.SERVICE_ROLE_KEY||c.SECRET_KEY);
const ok=(r,label)=>{assert.ok(!r.error,label+': '+(r.error?.message||''));return r.data;};
const suffix=randomUUID(),password='QA-only-'+suffix;
const metadata={adult_confirmed:true,signup_contract_accepted:true,signup_contract_text:'Synthetic membership v1'};
for(const [label,data] of [['missing',{}],['age',{...metadata,adult_confirmed:false}],['spoof',{staff_managed:true,staff_username:'spoof'}],['stale',{...metadata,signup_contract_text:'stale'}]]){
  assert.ok((await client().auth.signUp({email:label+'-'+suffix+'@example.com',password,options:{data}})).error,label+' signup must fail');
}
const staff=ok(await fixture.auth.admin.createUser({email:'qa-'+suffix+'@staff.invalid',password,email_confirm:true,app_metadata:{staff_managed:true,staff_username:'qa-'+suffix}}),'Trusted staff creation');
assert.ok(staff.user.id);
const email='customer-'+suffix+'@example.com';
const created=ok(await fixture.auth.admin.createUser({email,password,email_confirm:true,user_metadata:metadata}),'Valid customer creation');
const uid=created.user.id,api=client();
ok(await api.auth.signInWithPassword({email,password}),'Customer login');
const bankBody='0'.repeat(22),checksum=String(98n-BigInt(bankBody+'292700')%97n).padStart(2,'0');
ok(await api.from('bank_recipients').insert({account_holder:'Synthetic QA',iban:'TR'+checksum+bankBody}),'Bank recipient');
const methods=ok(await api.from('payment_methods').select('code,enabled'),'Payment methods');
assert.equal(methods.find(x=>x.code==='PTT havale')?.enabled,false);
assert.equal(methods.find(x=>x.code==='Banka havalesi')?.enabled,true);
assert.ok(!methods.some(x=>x.code==='BİM alışveriş kartı'&&x.enabled));
const photo=await sharp({create:{width:16,height:16,channels:3,background:'#2277aa'}}).jpeg().toBuffer();
for(const payment of ['PTT havale','BİM alışveriş kartı','Banka havalesi']){
  const id=randomUUID(),path=[uid,id,'women',randomUUID()+'.jpg'].join('/');
  ok(await api.storage.from('garment-photos').upload(path,photo,{contentType:'image/jpeg'}),'Upload QA photo');
  const result=await api.rpc('submit_photo_shipment_with_terms',{p_request:id,p_address:null,p_payment:payment,p_items:{women:3},p_counts:{women:1},p_photos:{women:[path]},p_terms:'Synthetic purchase terms v2'});
  if(payment==='Banka havalesi')ok(result,'Enabled bank payment');
  else {assert.match(result.error?.message||'',/Ödeme yöntemi kullanılamıyor/);assert.deepEqual(ok(await fixture.from('shipment_requests').select('shipment_id').eq('request_id',id),'Rejected payment leaves no request'),[]);}
}
console.log('PASS strict signup and disabled payment API checks after cutover');
