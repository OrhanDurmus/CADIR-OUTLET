// Security integration validation: staff AAL1 and admin AAL2 checks are intentionally asserted below.
import { createServer } from 'node:http';
import { readFile, stat } from 'node:fs/promises';
import { extname, resolve, sep } from 'node:path';

// Keep the smoke-test server inside this Node process; this avoids subprocess
// lifecycle and HTTP parser issues across supported Node versions.
const testPort = 40000 + (process.pid % 20000);
const baseUrl = `http://127.0.0.1:${testPort}`;
const projectRoot = process.cwd();

const contentTypes = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.webmanifest': 'application/manifest+json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png'
};

const server = createServer(async (request, response) => {
  try {
    const pathname = decodeURIComponent(new URL(request.url, baseUrl).pathname);
    let filePath = resolve(projectRoot, `.${pathname}`);
    if (filePath !== projectRoot && !filePath.startsWith(projectRoot + sep)) {
      response.writeHead(403).end('Forbidden');
      return;
    }
    try {
      if ((await stat(filePath)).isDirectory()) filePath = resolve(filePath, 'index.html');
    } catch {
      // The read below returns the normal 404 response.
    }
    const body = await readFile(filePath);
    response.writeHead(200, {
      'content-type': contentTypes[extname(filePath)] || 'application/octet-stream',
      'content-length': body.length
    });
    response.end(body);
  } catch {
    response.writeHead(404).end('Not found');
  }
});

const wait = ms => new Promise(resolve => setTimeout(resolve, ms));

async function waitForServer() {
  await new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(testPort, '127.0.0.1', resolve);
  });
  for (let attempt = 0; attempt < 50; attempt++) {
    try {
      const response = await fetch(baseUrl + '/');
      if (response.ok) return;
    } catch {
      // server not ready yet
    }
    await wait(100);
  }
  throw new Error('Local server did not start on ' + baseUrl);
}

try {
  await waitForServer();
  for (const path of ['/', '/admin.html', '/manifest.webmanifest', '/sw.js', '/logo.svg', '/logo.png', '/icon-192.png', '/icon-512.png', '/icon-maskable-192.png', '/icon-maskable-512.png', '/.well-known/assetlinks.json', '/scripts/customer-disposition-v2.js', '/scripts/admin-disposition.js', '/scripts/admin-staff.js', '/scripts/admin-finance.js', '/scripts/admin-ui.js', '/scripts/admin-barcode.js']) {
    const response = await fetch(baseUrl + path);
    if (!response.ok) throw new Error(`${path} returned ${response.status}`);
  }

  const [index, admin, serviceWorker] = await Promise.all([
    readFile('index.html', 'utf8'),
    readFile('admin.html', 'utf8'),
    readFile('sw.js', 'utf8')
  ]);

  if (!/<title>Çadır Outlet<\/title>/.test(index)) throw new Error('Customer page title is missing');
  if (/Örnek demo|cadir-demo-orders-v3|<title>.*Demo/.test(index)) throw new Error('Legacy demo content remains');
  if (!index.includes('function usableText')) throw new Error('Placeholder text guard is missing');
  if (!index.includes('id="salesContract"') || !index.includes('Satış sözleşmesini okuyup kabul edin')) throw new Error('Sales contract requirement is missing');
  if (!index.includes('Satış sözleşmesini oku') || !index.includes('Satış sözleşmesini okudum ve onaylıyorum')) throw new Error('Photo-step sales contract acceptance is missing');
  const photoStepStart = index.indexOf('function garmentPreview()');
  const renderStart = index.indexOf('function render()', photoStepStart);
  if (photoStepStart < 0 || renderStart < 0 || !index.slice(photoStepStart, renderStart).includes('contract-accept')) {
    throw new Error('Sales contract is missing from the photo step');
  }
  if (!index.includes('function garmentNext(){const terms=usableText(appContent?.terms_text);') ||
      !index.includes('if(acceptedTerms!==terms)return alert(')) {
    throw new Error('Photo step does not require sales contract acceptance');
  }
  const adminUi = await readFile('scripts/admin-ui.js', 'utf8');
  if (admin.includes('Fotoğraf depolama') || admin.includes('admin_photo_storage_usage')) throw new Error('Passive photo storage panel should not be displayed');
  if (!admin.includes('İstatistikleri görüntüle') || !admin.includes('metricsDialog.showModal()')) throw new Error('Statistics must be opened in a modal');
  if (!adminUi.includes('Hızlı işlem merkezini aç') || !adminUi.includes('quickDialog.showModal()')) throw new Error('Quick actions must be opened in a modal');
  if (!index.includes('class="profile-logout customer-danger" onclick="deleteAccount()">Hesabımı sil</button>')) throw new Error('Account deletion button must use destructive styling');
  const adminFinance = await readFile('scripts/admin-finance.js', 'utf8');
  const adminBarcode = await readFile('scripts/admin-barcode.js', 'utf8');
  if (!adminFinance.includes("const d=make('details');d.open=false;")) throw new Error('Finance report sections must be collapsed by default');
  if (adminUi.includes('co-admin-back') || adminUi.includes('← Geri') || adminUi.includes('history.back()')) throw new Error('Admin dashboard must not display a redundant back button');
  if (!admin.includes('Müşteri adı veya telefon') || !admin.includes('Seçili müşteri:') || admin.includes('Müşteri hesap kimliği (UUID)')) throw new Error('Star membership customer search is missing');
  if (!admin.includes('Bugün') || !admin.includes('Son 7 gün') || !admin.includes('Bu ay') || !admin.includes('Tüm yöntemler')) throw new Error('Finance quick date filters or concise payment method label are missing');
  if (!adminBarcode.includes("camera.textContent='Kamerayı kapat'") || !adminBarcode.includes("camera.textContent='Kamerayı aç'") || !adminBarcode.includes('note.hidden=true')) throw new Error('Single camera toggle or hidden product-mapping note is missing');
  if (!adminBarcode.includes("facingMode:{exact:'environment'}") || !adminBarcode.includes('openRearCamera') || !adminBarcode.includes('Ön kamera otomatik olarak kullanılmadı')) throw new Error('Barcode scanner must require the rear camera and never silently fall back to the front camera');
  if (!adminBarcode.includes("camera.setAttribute('aria-pressed','true');camera.disabled=false") || !adminBarcode.includes("camera.setAttribute('aria-pressed','false');camera.disabled=false")) throw new Error('Barcode camera toggle must be re-enabled after start and stop');
  if (!admin.includes('Marka ve uygulama yönetimi')) throw new Error('Branding administration module is missing');
  if (/src=["']\/scripts\//.test(admin) || !/src=["']\.\/scripts\/admin-disposition\.js(?:\?[^"']*)?["']/.test(admin) || !admin.includes('href="./">Müşteri uygulamasına dön')) throw new Error('Admin assets or customer-home link are not compatible with a GitHub Pages subpath');
  if (!admin.includes("window.addEventListener('load',()=>run(check))")) {
    throw new Error('Admin modules start before the disposition queue script is loaded');
  }

  if (!index.includes('function approvalBreakdown') || !index.includes('Onaylanan (' ) || !index.includes('Onaylanmayan (' )) throw new Error('Customer approval split is missing');
  if (!admin.includes('Standart uygunluk') || !admin.includes('Onaylanmış') || !admin.includes('Onaylanmamış') || !admin.includes('if(item.shipment_items.length)')) throw new Error('Admin approval split is missing');
  const [customerDisposition, adminDisposition, staffAccess, migration, scopeMigration, paymentProofMigration, receiptPolicyMigration, staffPermissionsMigration, staffCredentialsMigration, staffFunction, staffPrivacyMigration, staffRpcFixMigration, staffNoMfaMigration, staffShipmentControlsMigration, staffShipmentVisibilityMigration, aal2StaffMigration, adminFinanceSource] = await Promise.all([
    readFile('scripts/customer-disposition-v2.js', 'utf8'),
    readFile('scripts/admin-disposition.js', 'utf8'),
    readFile('scripts/admin-staff.js', 'utf8'),
    readFile('supabase/migrations/20261206090000_shipment_rejected_dispositions.sql', 'utf8'),
    readFile('supabase/migrations/20261206092500_add_return_scope.sql', 'utf8'),
    readFile('supabase/migrations/20261206094000_require_payment_proof_for_paid_shipments.sql', 'utf8'),
    readFile('supabase/migrations/20261206100000_allow_admin_payment_receipts.sql', 'utf8'),
    readFile('supabase/migrations/20261206102000_business_staff_permissions.sql', 'utf8'),
    readFile('supabase/migrations/20261206105000_staff_usernames_and_passwords.sql', 'utf8'),
    readFile('supabase/functions/admin-create-staff/index.ts', 'utf8'),
    readFile('supabase/migrations/20261206110000_staff_customer_name_only.sql', 'utf8'),
    readFile('supabase/migrations/20261206111000_fix_staff_permission_update_rpc.sql', 'utf8'),
    readFile('supabase/migrations/20261206112000_staff_without_mfa.sql', 'utf8'),
    readFile('supabase/migrations/20261206113000_staff_shipment_controls.sql', 'utf8'),
    readFile('supabase/migrations/20261206114000_hide_terminal_shipments_from_staff.sql', 'utf8'),
    readFile('supabase/migrations/20261209222000_enforce_aal2_for_all_staff_permissions.sql', 'utf8'),
    readFile('scripts/admin-finance.js', 'utf8')
  ]);
  if (!adminFinanceSource.includes('Bekleyen ödemeler') || !adminFinanceSource.includes('finance-pending-count')) throw new Error('Finance pending payment badge is missing');
  if (!/cadir-pwa-v\d+/.test(serviceWorker) || !serviceWorker.includes('/admin.html') ||
      !serviceWorker.includes('scripts/customer-disposition-v2.js') ||
      !serviceWorker.includes('scripts/admin-staff.js')) throw new Error('PWA cache is incomplete');
  if (!/iade talebi oluştur/i.test(customerDisposition) || !/feragat et/i.test(customerDisposition) ||
      !customerDisposition.includes('submit_shipment_rejected_disposition') ||
      !customerDisposition.includes('satış/ödeme kapsamında kalacak') ||
      !customerDisposition.includes('Yalnızca onaylanmayan')) {
    throw new Error('Customer rejected-disposition flow or approved/rejected distinction is missing');
  }
  if (!index.includes('/scripts/customer-disposition-v2.js') || !admin.includes('/scripts/admin-disposition.js')) {
    throw new Error('Rejected-disposition scripts are not loaded by the pages');
  }
  if (!admin.includes('<div id="staff"></div>') ||
      !admin.includes('/scripts/admin-staff.js') ||
      !admin.includes("window.adminStaffPermissions.includes('shipments')") ||
      !admin.includes('window.resolveBusinessStaffAccess()')) {
    throw new Error('Staff access is not integrated into the admin panel');
  }
  if (!adminDisposition.includes('Onaylanmayan ürün tercihleri')) throw new Error('Admin rejected-disposition queue is missing');
  if (!customerDisposition.includes('İade kapsamını seç') || !customerDisposition.includes('Tüm gönderi') ||
      !customerDisposition.includes('Onaylanmayanlar') || !customerDisposition.includes("p_scope: returnScope") ||
      !customerDisposition.includes("role', 'tablist'")) {
    throw new Error('Customer return scope selection is incomplete');
  }
  if (!adminDisposition.includes('Tüm gönderi için iade talebi') ||
      !adminDisposition.includes('Tercihleri yenile') || !adminDisposition.includes('root.prepend(section)') ||
      !scopeMigration.includes('add column if not exists return_scope') ||
      !scopeMigration.includes('submit_shipment_rejected_disposition(uuid, text, text)')) {
    throw new Error('Return scope is not persisted and visible to admins');
  }
  if (!admin.includes("form.dataset.shipmentId=item.id") ||
      !admin.includes("form.dataset.paymentMethod=item.payment_method||''") ||
      !admin.includes("Müşterinin seçtiği ödeme yöntemi:") ||
      !admin.includes("if(item.payment_method==='BİM alışveriş kartı')") ||
      !admin.includes("proof.dataset.hasProof=String(files.length>0)") ||
      !admin.includes("item.id+'/'+proofName") ||
      !admin.includes("if(data.payment_status==='paid'&&m?.payment_status!=='paid')") ||
      !adminDisposition.includes("const proofName = isBim ? 'bim-card' : 'receipt'") ||
      !adminDisposition.includes("const validCardNumber = () =>") ||
      !adminDisposition.includes("const hasPaymentEvidence = () =>") ||
      !adminDisposition.includes("event.stopImmediatePropagation()")) {
    throw new Error('Admin paid-status update is not gated by method-specific payment proof');
  }
  if (!paymentProofMigration.includes('BEFORE INSERT OR UPDATE ON public.shipment_operations') ||
      !paymentProofMigration.includes("bucket_id = 'payment-receipts'") ||
      !paymentProofMigration.includes("NEW.payment_status = 'paid'") ||
      !paymentProofMigration.includes('NEW.payment_reference')) {
    throw new Error('Database payment-proof enforcement is incomplete');
  }
  if (!receiptPolicyMigration.includes('FOR INSERT') ||
      !receiptPolicyMigration.includes('FOR SELECT') ||
      !receiptPolicyMigration.includes("bucket_id = 'payment-receipts'") ||
      !receiptPolicyMigration.includes('is_business_admin_for_rejected_dispositions()') ||
      !receiptPolicyMigration.includes('/receipt$')) {
    throw new Error('Admin-only receipt storage policies are incomplete');
  }
  if (!staffPermissionsMigration.includes('business_staff_permissions_check') ||
      !staffPermissionsMigration.includes('admin_upsert_business_staff_by_email') ||
      !staffPermissionsMigration.includes('admin_remove_business_staff') ||
      !staffPermissionsMigration.includes('auth.jwt() ->> \'aal\' = \'aal2\'') ||
      !staffPermissionsMigration.includes("has_business_staff_permission('shipments')") ||
      !staffPermissionsMigration.includes("has_business_staff_permission('branding')") ||
      !staffPermissionsMigration.includes('FOR UPDATE')) {
    throw new Error('Staff permissions are not managed and enforced by the database');
  }
  if (!staffCredentialsMigration.includes('ADD COLUMN IF NOT EXISTS username') ||
      !staffCredentialsMigration.includes('admin_update_business_staff_permissions') ||
      !staffCredentialsMigration.includes('DROP FUNCTION IF EXISTS public.admin_upsert_business_staff_by_email') ||
      !staffFunction.includes("payload.action === 'create'") ||
      !staffFunction.includes("payload.action === 'set-password'") ||
      !staffFunction.includes("payload.action === 'remove'") ||
      !staffFunction.includes("claimsData?.claims?.aal !== 'aal2'") ||
      !staffFunction.includes("app_metadata: { staff_managed: true") ||
      !staffFunction.includes("app_metadata?.staff_managed === true") ||
      !staffAccess.includes("db.functions.invoke('admin-create-staff'") ||
      !staffAccess.includes("admin_update_business_staff_permissions") ||
      !admin.includes('E-posta veya kullanıcı adı') ||
      !admin.includes("'@staff.invalid'")) {
    throw new Error('Username/password staff management is incomplete');
  }
  if (!staffPrivacyMigration.includes('DROP POLICY IF EXISTS "Staff can read customer profiles"') ||
      !staffPrivacyMigration.includes('AS RESTRICTIVE') ||
      !staffPrivacyMigration.includes('RETURNS TABLE(user_id uuid, full_name text)') ||
      !staffPrivacyMigration.includes("COALESCE(auth.jwt() ->> 'aal', '') = 'aal2'") ||
      !staffPrivacyMigration.includes("public.has_business_staff_permission('customers')") ||
      !staffPrivacyMigration.includes('admin_customer_profile_count') ||
      staffPrivacyMigration.includes('phone') ||
      !staffAccess.includes("db.rpc('admin_list_customer_names'") ||
      !staffAccess.includes("if (!window.businessAdminMode)") ||
      !admin.includes('phone.hidden=!window.businessAdminMode') ||
      !admin.includes("ts.textContent='Kayıt kimlikleri'") ||
      !admin.includes("customerName.textContent='Müşteri adı soyadı: '+(customer?.full_name||'Kayıtlı değil')") ||
      !admin.includes("customerPhone.textContent='Telefon: '+(customer?.phone||'Kayıtlı değil')") ||
      !admin.includes("db.rpc('admin_customer_profile_count')")) {
    throw new Error('Staff customer personal information is not restricted to names');
  }
  if (!admin.includes("shipmentColumns=window.businessAdminMode?") ||
    !admin.includes("window.businessAdminMode?'Gönderi yönetimi · Yönetici görünümü':'Gönderi yönetimi · Personel görünümü'") ||
    !admin.includes("shipment_operations(stage,tracking_number,actual_kg,actual_items,photo_retention_hold)") ||
    !admin.includes("if(!window.businessAdminMode&&(item.cancelled||['completed','rejected'].includes(m?.stage)))continue") ||
    !admin.includes("visibleStages=window.businessAdminMode?stages:Object.fromEntries(Object.entries(stages).filter(([k])=>['pending','in_transit','received','weighed'].includes(k)))") ||
    !admin.includes("if(!window.businessAdminMode&&k==='payment_status')continue") ||
    !admin.includes("if(item.payment_method==='BİM alışveriş kartı'){const l=document.createElement('label')") ||
    !admin.includes('if(!item.cancelled&&window.businessAdminMode)') ||
    !admin.includes("if(window.businessAdminMode){customerPhone.textContent='Telefon: '") ||
    !admin.includes("else{shipmentId.textContent='Gönderi kodu: CO-'") ||
    !admin.includes("Gönderi durumu · Kontrol sonrası güncelle") ||
    !admin.includes('Kontrol bittikten sonra durumu seçip Gönderiyi güncelleye basın.') ||
    !admin.includes("rows.push(...pageRows.filter(x=>{if(window.businessAdminMode)return true;") ||
    !admin.includes("db.rpc('admin_upsert_shipment_operation',{p_operation:data})") ||
    !admin.includes("const staffData={shipment_id:item.id}") ||
    !admin.includes("'actual_items','weighed_items'") ||
    !admin.includes("db.rpc('admin_shipment_operations')") ||
    !admin.includes("db.from('shipment_operations').select('shipment_id,stage,actual_kg')") ||
    !admin.includes("const columns='id,created_at,cancelled'+(window.businessAdminMode?',payment_method':'');") ||
    !admin.includes("bank.hidden=!window.businessAdminMode") ||
    !admin.includes("if(window.businessAdminMode){const payment") ||
    !admin.includes("if(!window.businessAdminMode&&k==='approved_amount')") ||
    staffShipmentControlsMigration.includes("NEW.stage NOT IN ('pending', 'in_transit', 'received', 'weighed')") === false ||
    !staffShipmentControlsMigration.includes('NEW.payment_status IS DISTINCT FROM OLD.payment_status') ||
    !staffShipmentControlsMigration.includes('DROP POLICY IF EXISTS "Staff can read payment receipts"') ||
    !staffShipmentControlsMigration.includes('DROP POLICY IF EXISTS "Staff can upload payment receipts"') ||
    !staffShipmentControlsMigration.includes('NEW.payment_reference')) {
    throw new Error('Staff shipment visibility, payment controls, or stage limits are incomplete');
  }
  if (!staffShipmentVisibilityMigration.includes('AS RESTRICTIVE') ||
      !staffShipmentVisibilityMigration.includes('public.staff_can_view_shipment(shipment_id)') ||
      !staffShipmentVisibilityMigration.includes("stage IN ('pending', 'in_transit', 'received', 'weighed')") ||
      !staffShipmentVisibilityMigration.includes("o.stage IN ('completed', 'rejected')") ||
      !staffShipmentVisibilityMigration.includes('NOT COALESCE(s.cancelled, false)')) {
    throw new Error('Staff terminal shipment rows are not restricted by database RLS');
  }
      if (!staffRpcFixMigration.includes('CREATE OR REPLACE FUNCTION public.admin_update_business_staff_permissions') ||
          !staffRpcFixMigration.includes('REVOKE ALL ON FUNCTION public.admin_update_business_staff_permissions(uuid, text[])') ||
          !staffRpcFixMigration.includes('GRANT EXECUTE ON FUNCTION public.admin_update_business_staff_permissions(uuid, text[])')) {
        throw new Error('Staff permission update RPC repair migration is incomplete');
      }
      if (!staffNoMfaMigration.includes('CREATE OR REPLACE FUNCTION public.has_business_staff_permission') ||
          !staffNoMfaMigration.includes("public.is_business_admin_for_rejected_dispositions()\n    AND auth.jwt() ->> 'aal' = 'aal2'") ||
          !staffNoMfaMigration.includes('WHERE s.user_id = auth.uid()\n        AND p_permission = ANY(s.permissions)') ||
          !staffNoMfaMigration.includes('admin_list_customer_names') ||
          !staffNoMfaMigration.includes('admin_customer_profile_count') ||
          !staffNoMfaMigration.includes("public.is_business_admin_for_rejected_dispositions()\n     AND COALESCE(auth.jwt() ->> 'aal', '') <> 'aal2'") ||
          !admin.includes("if(!window.businessAdminMode){screen('dashboard');status('');await loadModules();return}") ||
          !admin.includes("if(a.data.currentLevel==='aal2'){screen('dashboard');status('');await loadModules();return}") ||
          !admin.includes('Yönetici güvenlik doğrulaması') ||
          !aal2StaffMigration.includes('public.has_business_staff_permission')) {
        throw new Error('Staff login bypasses MFA or administrator MFA is not enforced');
      }
  for (const permission of ['reports', 'shipments', 'customers', 'memberships', 'catalog', 'payments', 'settings', 'branding']) {
    if (!staffAccess.includes(`['${permission}'`) || !staffPermissionsMigration.includes(`'${permission}'`)) {
      throw new Error(`Staff permission "${permission}" is missing from the UI or database allowlist`);
    }
  }
  if (!migration.includes('enable row level security') || !migration.includes('auth.uid()') ||
      !migration.includes('submit_shipment_rejected_disposition') || !migration.includes('actual_items') ||
      !migration.includes("notify pgrst, 'reload schema'")) {
    throw new Error('Rejected-disposition migration security or weighing validation is incomplete');
  }
  for (const [label, source] of [
    ['customer disposition', customerDisposition],
    ['admin disposition', adminDisposition],
    ['admin staff', staffAccess],
    ['admin inline', admin.match(/<script>\s*([\s\S]*?)<\/script>/)?.[1] || '']
  ]) {
    try {
      new Function(source);
    } catch (error) {
      throw new Error(`${label} script syntax error: ${error.message}`);
    }
  }

  if (!index.includes('function starMembershipBar()') ||
      !index.includes('star-member-rule') ||
      !index.includes('Gönderi tamamlanmalı; en az 10 kg ve sıfır fire olmalı.') ||
      index.includes('star-member-track-fill') ||
      index.includes('approvedShipmentCount()')) {
    throw new Error('Star membership display must show the actual reward rule, not shipment-count progress');
  }

  if (!adminFinanceSource.includes('financeSectionsObserver') ||
      !adminFinanceSource.includes('finance-pending-count') ||
      !adminFinanceSource.includes('bekleyen ödeme')) {
    throw new Error('Collapsible finance sections or pending-payment indicator is missing');
  }

  if (!index.includes("customer-ghost") || !index.includes("customer-danger") || !index.includes("customer-primary")) throw new Error('Customer primary/secondary action styles are missing');
  if (!index.includes("Satış sözleşmesini okudum ve onaylıyorum") || index.slice(index.indexOf("if(page==='pay')b="), index.indexOf("if(page==='orders')")).includes("contractView()")) throw new Error('Sales contract acceptance must be on photo step only');
  if (!index.includes("openQuickAddress") || !index.includes("Yeni adres ekle")) throw new Error('Quick address creation is missing');
  if (!index.includes("F4C84A") || index.slice(index.indexOf("function shipmentTimeline"),index.indexOf("async function refreshShipmentStatus")).includes("#FF3B4D")) throw new Error('Shipment progress palette must not use red');
  if (!index.includes("payment-issue-accordion") || !index.includes("weighed") || !index.includes("payment_status==='paid'")) throw new Error('Payment issue notice stage gating is missing');
  const nativeAuth = await readFile('scripts/native-auth.js', 'utf8');
  const androidDeepLinks = await readFile('scripts/configure-android-deeplinks.mjs', 'utf8');
  const androidCameraPermission = await readFile('scripts/configure-android-camera-permission.mjs', 'utf8');
  const iosConfiguration = await readFile('scripts/configure-ios.mjs', 'utf8');
  const barcodeScanner = await readFile('scripts/admin-barcode.js', 'utf8');
  const adminHtml = await readFile('admin.html', 'utf8');
  if (!index.includes("cadiroutlet://auth/callback") ||
      !index.includes("window.cadirSupabase=db") ||
      !index.includes("cadir-password-recovery") ||
      !index.includes("resetPasswordForEmail(email,{redirectTo:authRedirectUrl()})")) {
    throw new Error('Customer page is missing native Supabase auth redirect/recovery integration');
  }
  if (!nativeAuth.includes("App.addListener('appUrlOpen'") ||
      !nativeAuth.includes('App.getLaunchUrl()') ||
      !nativeAuth.includes('exchangeCodeForSession') ||
      !nativeAuth.includes('verifyOtp') ||
      !nativeAuth.includes('setSession') ||
      !nativeAuth.includes("type === 'recovery'") ||
      !nativeAuth.includes("url.protocol !== CALLBACK_SCHEME") ||
      !nativeAuth.includes("url.hostname !== CALLBACK_HOST")) {
    throw new Error('Native auth handler is missing deep-link/session handling or callback validation');
  }
  if (!androidDeepLinks.includes('android.intent.action.VIEW') ||
      !androidDeepLinks.includes('android.intent.category.BROWSABLE') ||
      !androidDeepLinks.includes('android:scheme="cadiroutlet"') ||
      !androidDeepLinks.includes('android:host="auth"') ||
      !androidDeepLinks.includes('android:path="/callback"')) {
    throw new Error('Android deep-link manifest configuration is incomplete');
  }

  if (!androidCameraPermission.includes('android.permission.CAMERA') ||
      !androidCameraPermission.includes('duplicate CAMERA permissions') ||
      !androidCameraPermission.includes('CAMERA permission verification failed')) {
    throw new Error('Android camera permission declaration/verification is incomplete');
  }
  if (!adminHtml.includes("const netItems=Object.fromEntries(entries.map(([k,i])=>[k,Number(i.value)]))") ||
      !adminHtml.includes("data.actual_items=Object.fromEntries(entries.map(([k,i])=>[k,Number(i.value)]))") ||
      !adminHtml.includes("requestedKg-data.actual_kg") ||
      adminHtml.includes("Number(i.value)*(1-fireRate/100)")) {
    throw new Error('Shipment weighing must preserve entered approved net weight and count request difference only once');
  }
  if (!iosConfiguration.includes('NSCameraUsageDescription') ||
      !iosConfiguration.includes('gönderi barkodlarını ve QR kodlarını okutmak için kamerayı kullanır') ||
      !barcodeScanner.includes("html5Scanner.start({facingMode:'environment'}") ||
      !barcodeScanner.includes("formatsToSupport:supportedFormats") ||
      barcodeScanner.includes("qrbox:{width:250,height:180}") {
    throw new Error('iOS camera privacy declaration or rear-camera barcode fallback is incomplete');
  }
  if (!barcodeScanner.includes('media.getUserMedia') ||
      !barcodeScanner.includes('NotAllowedError') ||
      !barcodeScanner.includes('Android Ayarlar > Uygulamalar > Çadır Outlet > İzinler')) {
    throw new Error('Android barcode scanner camera access or permission-denial guidance is missing');
  }

  const packageJson = JSON.parse(await readFile('package.json', 'utf8'));
  const capacitorConfig = JSON.parse(await readFile('capacitor.config.json', 'utf8'));
  if (packageJson.dependencies?.['@capacitor/core'] !== '8.6.3' ||
      packageJson.dependencies?.['@capacitor/android'] !== '8.6.3' ||
      packageJson.devDependencies?.['@capacitor/cli'] !== '8.6.3' ||
      packageJson.devDependencies?.['esbuild'] !== '0.28.2' ||
      packageJson.dependencies?.['@capacitor/app'] !== '8.1.2' ||
      packageJson.scripts?.['android:prepare'] !== 'node scripts/prepare-android.mjs && node scripts/build-native-auth.mjs' ||
      capacitorConfig.appId !== 'com.cadiroutlet.app' ||
      capacitorConfig.webDir !== 'www') {
    throw new Error('Capacitor Android build configuration is incomplete or inconsistent');
  }

  console.log('Smoke test passed');
} finally {
  await new Promise(resolve => server.close(resolve));
}
