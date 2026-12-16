import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { extname, resolve, sep } from 'node:path';
import { setTimeout as delay } from 'node:timers/promises';
import { createClient } from '@supabase/supabase-js';
import { chromium } from 'playwright';

const config = process.argv[2] ? JSON.parse(await readFile(process.argv[2], 'utf8')) : null;
const api = new URL(config?.API_URL || 'http://127.0.0.1:1');
const mailbox = new URL(config?.MAILPIT_URL || config?.INBUCKET_URL || 'http://127.0.0.1:58924');
const isLocal = url => url.protocol === 'http:' && ['127.0.0.1', 'localhost'].includes(url.hostname);
assert.ok(isLocal(api) && isLocal(mailbox), 'Recovery checks may only use local QA services');
const publicKey = config ? config.ANON_KEY || config.PUBLISHABLE_KEY : 'sb_publishable_recovery_fixture';
const serviceKey = config?.SERVICE_ROLE_KEY || config?.SECRET_KEY;
assert.ok(publicKey && (!config || serviceKey), 'Local Auth needs its test keys');

const mount = '/CADIR-OUTLET/';
const root = resolve('www');
const mime = { '.html': 'text/html', '.js': 'text/javascript', '.svg': 'image/svg+xml', '.webmanifest': 'application/manifest+json' };
const server = createServer(async (request, response) => {
  const path = new URL(request.url, 'http://localhost').pathname;
  if (!path.startsWith(mount)) return response.writeHead(404).end();
  const name = path.slice(mount.length) || 'index.html';
  if (name === 'app-config.js') {
    return response.writeHead(200, { 'Content-Type': 'text/javascript' })
      .end('window.cadirConfig = ' + JSON.stringify({ url: api.origin, key: publicKey }) + ';');
  }
  const file = resolve(root, name);
  if (!file.startsWith(root + sep)) return response.writeHead(404).end();
  try {
    const content = await readFile(file);
    response.writeHead(200, { 'Content-Type': mime[extname(file)] || 'application/octet-stream' }).end(content);
  } catch {
    response.writeHead(404).end();
  }
});
await new Promise((accept, reject) => {
  server.once('error', reject).listen(config ? 58925 : 0, '127.0.0.1', accept);
});
const origin = 'http://127.0.0.1:' + server.address().port;
const target = origin + mount;

function ok({ data, error }, step) {
  assert.ok(!error, step + (error ? ' · ' + error.message : ''));
  return data;
}

async function findRecoveryLink(email) {
  let entry;
  for (let attempt = 0; attempt < 30 && !entry; attempt++) {
    const response = await fetch(new URL('/api/v1/messages', mailbox));
    assert.ok(response.ok, 'Local Mailpit is reachable');
    entry = (await response.json()).messages?.find(item => item.To.some(to => to.Address === email));
    if (!entry) await delay(300);
  }
  assert.ok(entry, 'Local Mailpit received the synthetic message');
  const response = await fetch(new URL('/api/v1/message/' + entry.ID, mailbox));
  assert.ok(response.ok, 'Local Mailpit message can be read');
  const mail = await response.json();
  const link = mail.Text?.match(/https?:\/\/[^\s<>]*\/auth\/v1\/verify\?[^\s<>]+/)?.[0]
    || mail.HTML?.match(/https?:\/\/[^"<>]*\/auth\/v1\/verify\?[^"<>]+/)?.[0]?.replaceAll('&amp;', '&');
  assert.ok(link, 'The recovery email has a verification link');
  const url = new URL(link);
  assert.ok(url.origin === api.origin && url.pathname === '/auth/v1/verify', 'Verify tokens only on local Auth');
  return url;
}

let browser;
try {
  browser = await chromium.launch({ executablePath: process.env.CADIR_CHROMIUM_PATH });
  const context = await browser.newContext({ serviceWorkers: 'block' });
  await context.route('**/*', route => {
    const requestOrigin = new URL(route.request().url()).origin;
    if (requestOrigin === origin || (config && requestOrigin === api.origin)) return route.continue();
    return route.abort();
  });
  const page = await context.newPage();
  await page.goto(target);
  for (const [path, expected] of [
    ['/CADIR-OUTLET', mount], ['/CADIR-OUTLET/?from=web#section', mount],
    ['/CADIR-OUTLET/index.html?from=web#section', mount], ['/index.html?from=web#section', '/'],
    ['/', '/'], ['/preview/CADIR-OUTLET/index.html', '/preview/CADIR-OUTLET/']
  ]) {
    const redirect = await page.evaluate(path => {
      history.replaceState(null, '', path);
      return authRedirectUrl();
    }, path);
    assert.equal(redirect, origin + expected, 'Web redirect for ' + path);
  }
  console.log('PASS Web redirects retain project and nested paths, drop queries and fragments, and support the origin root');

  const android = await readFile('scripts/configure-android-deeplinks.mjs', 'utf8');
  const ios = await readFile('scripts/configure-ios.mjs', 'utf8');
  assert.ok(android.includes('android:scheme="cadiroutlet" android:host="auth" android:path="/callback"'));
  assert.ok(ios.includes('<key>CFBundleURLSchemes</key>') && ios.includes('<string>cadiroutlet</string>'));
  assert.equal(await page.evaluate(() => {
    window.cadirNativeApp = true;
    const redirect = authRedirectUrl();
    delete window.cadirNativeApp;
    return redirect;
  }), 'cadiroutlet://auth/callback');
  console.log('PASS Android and iOS declarations and the native redirect agree on the existing deep link');
  await page.evaluate(() => {
    window.dispatchEvent(new Event('cadir-password-recovery'));
    document.querySelector('#newpass').value = 'synthetic-draft';
    render();
  });
  assert.equal(await page.locator('#newpass').inputValue({ timeout: 3000 }), 'synthetic-draft');
  console.log('PASS The native recovery event opens a form that survives an app render');

  if (config) {
    const auth = { autoRefreshToken: false, persistSession: false, detectSessionInUrl: false };
    const fixture = createClient(api.origin, serviceKey, { auth });
    const signIn = () => createClient(api.origin, publicKey, { auth });
    const email = randomUUID() + '@example.com';
    const oldPassword = 'QA-before-' + randomUUID();
    const newPassword = 'QA-after-' + randomUUID();
    ok(await fixture.auth.admin.createUser({ email, password: oldPassword, email_confirm: true }), 'Create synthetic account');
    ok(await fixture.from('business_settings').insert({ id: true }), 'Seed settings for normal app startup');
    ok(await fixture.from('app_content').insert({ id: true }), 'Seed content for normal app startup');

    await page.goto(target);
    await page.waitForFunction(() => settingsReady);
    await page.getByRole('button', { name: 'Hesabım' }).click();
    await page.locator('#email').fill(email);
    await page.evaluate(path => history.replaceState(null, '', path), mount.slice(0, -1));
    const recoverRequest = page.waitForRequest(request => new URL(request.url()).pathname === '/auth/v1/recover');
    await page.getByRole('button', { name: 'Şifremi unuttum' }).click();
    assert.equal(new URL((await recoverRequest).url()).searchParams.get('redirect_to'), target);
    await page.getByText('E-posta kutunuzu kontrol edin.').waitFor();

    const recoveryLink = await findRecoveryLink(email);
    assert.equal(recoveryLink.searchParams.get('redirect_to'), target, 'Email points to the project directory');
    const recovery = await context.newPage();
    let allowSettings;
    const settingsGate = new Promise(resolve => { allowSettings = resolve; });
    await recovery.route('**/rest/v1/business_settings?*', async route => {
      await settingsGate;
      await route.continue();
    });
    try {
      const landed = await recovery.goto(recoveryLink.href, { waitUntil: 'domcontentloaded' }).catch(() => {
        throw Error('The local reset link could not be opened in Chromium');
      });
      assert.equal(landed.status(), 200, 'GitHub Pages project-path fixture returns HTTP 200');
      assert.equal(new URL(recovery.url()).pathname, mount);
      const password = recovery.locator('#newpass');
      await recovery.getByRole('heading', { name: 'Yeni şifre' }).waitFor();
      await password.fill(newPassword);
      // A delayed startup request must not replace the form or erase a password being entered.
      allowSettings();
      await recovery.waitForFunction(() => settingsReady);
      assert.equal(await password.inputValue(), newPassword);
      const confirmation = recovery.waitForEvent('dialog').then(async dialog => {
        const message = dialog.message();
        await dialog.accept();
        return message;
      });
      await recovery.getByRole('button', { name: 'Kaydet', exact: true }).click();
      assert.equal(await confirmation, 'Şifre güncellendi.');
      assert.ok((await signIn().auth.signInWithPassword({ email, password: oldPassword })).error, 'Old password is rejected');
      ok(await signIn().auth.signInWithPassword({ email, password: newPassword }), 'New password signs in');
      console.log('PASS The local email opens the project pathname, survives a delayed settings load, and changes the password');
      // Enroll a real TOTP factor on the synthetic account, then recover again.
      const enrolledClient=signIn();
      ok(await enrolledClient.auth.signInWithPassword({email,password:newPassword}),'Sign in for MFA enrollment');
      const factor=ok(await enrolledClient.auth.mfa.enroll({factorType:'totp'}),'Enroll TOTP');
      const {createHmac}=await import('node:crypto');
      function totp(secret){
        let bits=0,value=0;const bytes=[];
        for(const ch of secret.toUpperCase().replace(/=+$/,'')){const n='ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'.indexOf(ch);assert.ok(n>=0);value=(value<<5)|n;bits+=5;if(bits>=8){bytes.push((value>>>(bits-8))&255);bits-=8;}}
        const counter=Buffer.alloc(8);counter.writeBigUInt64BE(BigInt(Math.floor(Date.now()/30000)));
        const hash=createHmac('sha1',Buffer.from(bytes)).update(counter).digest();const offset=hash[hash.length-1]&15;
        return String((hash.readUInt32BE(offset)&0x7fffffff)%1000000).padStart(6,'0');
      }
      ok(await enrolledClient.auth.mfa.challengeAndVerify({factorId:factor.id,code:totp(factor.totp.secret)}),'Verify enrollment');
      // Generate a fresh recovery link without depending on Mailpit ordering or rate limits.
      const link=ok(await fixture.auth.admin.generateLink({type:'recovery',email,options:{redirectTo:target}}),'Generate MFA recovery link');
      const isolated=await browser.newContext({serviceWorkers:'block'});
      try{
        await isolated.route('**/*',route=>[origin,api.origin].includes(new URL(route.request().url()).origin)?route.continue():route.abort());
        const mfaPage=await isolated.newPage();await mfaPage.goto(link.properties.action_link);
        await mfaPage.locator('#newpass').fill('QA-MFA-'+newPassword);
        const save=mfaPage.getByRole('button',{name:'Kaydet',exact:true});
        await save.click();await mfaPage.locator('#recoveryMfaCode').waitFor();
        const invalid=totp(factor.totp.secret)==='000000'?'111111':'000000';
        await mfaPage.locator('#recoveryMfaCode').fill(invalid);
        const denied=mfaPage.waitForEvent('dialog').then(async d=>{const msg=d.message();await d.accept();return msg;});
        await save.click();assert.match(await denied,/Doğrulama başarısız/);
        ok(await signIn().auth.signInWithPassword({email,password:newPassword}),'Password unchanged after invalid MFA');
        await mfaPage.locator('#recoveryMfaCode').fill(totp(factor.totp.secret));
        const accepted=mfaPage.waitForEvent('dialog').then(async d=>{const msg=d.message();await d.accept();return msg;});
        await save.click();assert.equal(await accepted,'Şifre güncellendi.');
        assert.ok((await signIn().auth.signInWithPassword({email,password:newPassword})).error);
        ok(await signIn().auth.signInWithPassword({email,password:'QA-MFA-'+newPassword}),'MFA recovery new password works');
        console.log('PASS Real TOTP recovery rejects incorrect code and accepts verified AAL2 password update');
      }finally{await isolated.close();}

    } finally {
      allowSettings();
    }
  }
} finally {
  await browser?.close();
  await new Promise(resolve => server.close(resolve));
}
