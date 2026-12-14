# CADIR-OUTLET

Statik PWA müşteri uygulaması ve yönetim paneli. Veriler Supabase üzerinden okunur ve yazılır.

## Dosyalar

- `index.html`: müşteri uygulaması
- `admin.html`: MFA korumalı yönetim paneli
- `scripts/customer-disposition-v2.js`, `scripts/admin-disposition.js` ve `scripts/admin-staff.js`: Müşteri iade tercihleri, yönetici kuyruğu ve personel erişim yönetimi
- `manifest.webmanifest`: PWA manifest
- `sw.js`: çevrimdışı önbellek
- `logo.png`: uygulama logosu

## Kurulum ve test

Node.js 24, npm ve Python 3 gerekir. Uygulama dosyaları `www/` altında hazırlanır.

```bash
npm ci
npm test
npx playwright install chromium webkit
npm run test:barcode
npm run test:release
npm start
```

- Müşteri uygulaması `http://127.0.0.1:4173/`
- Yönetim paneli `http://127.0.0.1:4173/admin.html`
- Yalnızca statik derleme için `npm run web:prepare` kullanın. Web sunucusunun kökü `www/` olmalıdır.
- Varsayılan yapı mevcut Supabase projesine bağlanır. İzole staging için derlemeden önce `.env.example` içindeki iki değişkeni shell üzerinden dışa aktarın. Yapıya yalnızca Supabase publishable anahtarı girer.
- [Mobil derleme, mağaza teslimatı ve geri dönüş](docs/mobil-yayin-ve-devir.md)

## Yönetimden doldurulacak bilgiler

Yönetim > Marka ve uygulama yönetimi bölümünden girilebilir:

- İletişim e-postası
- İletişim telefonu
- KVKK metni
- Gizlilik politikası
- Kullanım koşulları
- Gönderim koşulları
- Logo, marka renkleri ve duyurular
- Bakım modu ve bakım mesajı

Bu alanlar doldurulmadan çalışma akışında ister yasal metin olarak göstermeyin; boş placeholder metinler kullanıcı arayüzünde gösterilmez.

## PTT ve ödeme

PTT entegrasyonu bilinçli olarak pasif ve otomatik kargo kodu devre dışıdır. Kurumsal API bilgileri, sözleşme ve sunucu tarafı servisi hazır olmadan canlı entegrasyon açılmamalıdır.

Mevcut ödeme akışı gerçek para transferi yapmaz. Ödeme onayı, dekont ve raporlama yönetim ve Supabase RPC/RLS süreçleriyle işletme tarafından doğrulanır.

## Supabase

Uygulama aşağıdaki tabloları/RPC işlevlerini bekler:

- `business_settings`
- `payment_methods`
- `clothing_categories`
- `app_content`
- `profiles`
- `addresses`
- `bank_recipients`
- `shipments`
- `shipment_items`
- `shipment_operations`
- `shipment_archive`
- `star_memberships`
- `business_admins`
- `submit_photo_shipment` RPC
- `admin_photo_storage_usage` RPC

Mevcut migration dizini boş bir projeyi tek başına kuramaz. Baseline envanteri ve staging politikaları geçmişteki tüm migration’ların yerini tutmaz. Aşağıdaki dosya referansları, mevcut veritabanının özellik geçmişini açıklar. Staging ve devir için doğrulanmış tam şema yedeğiyle başlayın.

### Onaylanmayan ürün tercihi kurulumu

İade talebi/feragat özelliğinin veritabanı tarafı için `supabase/migrations/20261206090000_shipment_rejected_dispositions.sql` dosyasını Supabase SQL Editor'de çalıştırın. Bu migration, müşterinin yalnızca kendi tartımı tamamlanmış gönderisi için tek bir karar kaydetmesini sağlar; yönetici panelinde kayıtlı tercihler listelenir. İade seçeneği otomatik kargo/geri ödeme başlatmaz, işletmenin işleme alacağı bir iade talebi oluşturur. Migration daha önce çalıştırıldıysa ve REST API tabloyu bulamıyorsa SQL Editor'de `NOTIFY pgrst, 'reload schema';` komutunu çalıştırarak API şemasını yenileyin.

İade kapsamını (yalnızca onaylanmayanlar / tüm gönderi) kaydetmek için ilk migration'dan sonra `supabase/migrations/20261206092500_add_return_scope.sql` dosyasını da aynı Supabase projesinde çalıştırın.

### Personel ve yetkiler

Personel yetkilerini etkinleştirmek için, `20261206090000_shipment_rejected_dispositions.sql` migration'ından sonra sırasıyla `supabase/migrations/20261206102000_business_staff_permissions.sql` ve `supabase/migrations/20261206105000_staff_usernames_and_passwords.sql` dosyalarını Supabase SQL Editor'de çalıştırın. Ardından Supabase CLI ile projeyi bağlayıp `supabase functions deploy admin-create-staff` komutuyla `supabase/functions/admin-create-staff/index.ts` Edge Function'ını dağıtın. Function, Supabase'in `SUPABASE_URL`, `SUPABASE_ANON_KEY` ve `SUPABASE_SERVICE_ROLE_KEY` sunucu ortam değişkenlerini kullanır; service-role anahtarını tarayıcıya eklemeyin.

Tam yetkili yönetici, **Personel ve yetkiler** bölümünden kullanıcı adı, ilk şifre ve bölüm yetkilerini belirleyerek personel hesabı oluşturabilir; personelin ayrıca Supabase panelinde hesap açması gerekmez. Personel yönetim paneline kullanıcı adı ve şifresiyle giriş yapar. Mevcut personel e-posta girişini kullanmaya devam edebilir. Yetkili yönetici listeden yetki düzenleyebilir, isteğe bağlı olarak şifre yenileyebilir veya hesabı kaldırabilir. Tam yetkili yönetici için MFA/AAL2 zorunludur. Personel modül izinleri rol kaydına göre uygulanır. Ödeme itirazı gibi AAL2 şartı olan işlemler kendi politikalarıyla korunur. Şifreler veritabanında tutulmaz; Supabase Auth tarafından yönetilir.

Yetkiler raporlar, gönderiler/dekontlar, müşteri görüntüleme, yıldızlı üyelikler, kategori/fiyat, ödeme yöntemleri, kampanya/gönderim ayarları ve marka/içerik bölümlerini kapsar. Yetkiler hem paneldeki modülleri hem de veritabanı RLS erişimini sınırlar. Personel yönetimi yalnızca tam yetkili yöneticilere açıktır.

Personelin müşteri profillerindeki telefon ve diğer kişisel alanları görmesini engelleyip yalnızca ad-soyad bilgisini açmak için `supabase/migrations/20261206110000_staff_customer_name_only.sql` dosyasını önceki personel migration'larından sonra çalıştırın. Bu migration, profil tablosunu personel erişimine kapatır ve yetkili personele yalnızca ad-soyad döndüren kısıtlı bir RPC sağlar. Tam yetkili yöneticiler mevcut müşteri bilgilerini görmeye devam eder.

Depodaki eski migration’lar farklı MFA kuralları içerir. Şu anki genel rol yardımcısı `20261210180000_move_rls_permission_helpers_to_private_schema.sql` dosyasındadır. Personel kayıtlarının yöneticilere açılması ayrıca `20261209230000_business_staff_select_requires_aal2.sql` politikasına tabidir.

Gönderi yetkili personelin tamamlanan/reddedilen gönderileri ve ödeme/doküman araçlarını görmemesi, yalnızca "Tartıldı" aşamasına kadar ilerleyebilmesi için `supabase/migrations/20261206113000_staff_shipment_controls.sql` ve ardından `supabase/migrations/20261206114000_hide_terminal_shipments_from_staff.sql` dosyalarını uygulayın. Son migration, tamamlanan/reddedilen ve iptal gönderilerini RLS ile personel API sorgularından da gizler. Yönetici ekranında gönderi kartlarının kayıt kimlikleri altında müşteri adı ve telefon görünür; personel ekranında yalnızca ad-soyad gösterilir.

Müşterinin kendi hesabını ve kişisel verilerini silebilmesi (harici uygulama mağaza gereksinimi) için `supabase/migrations/20261206120000_delete_own_account.sql` dosyasını çalıştırın. Müşteri profil sayfasındaki "Hesabımı sil" düğmesi bu RPC'yi çağırır; yönetici ve personel hesapları bu yöntemle silinemez. Yasal metin taslakları `yasal-metinler.md` dosyasındadır; işletme bilgileri doldurulup yönetim paneline yapıştırılmalıdır.

## Yönetim paneli: Barkod ve QR tarama

Gönderi yönetimi ekranında kamera ile QR/1D barkod tarama ve USB/Bluetooth klavye tipi okuyucu desteği aktiftir. Okutulan gönderi kodu, takip numarası, müşteri telefonu veya kayıt metni mevcut gönderilerde aranır; eşleşen gönderi açılır. Manuel arama korunur ve kısa aralıkta aynı kodun tekrar okutulması engellenir.

EAN/UPC ürün barkodları kod türü olarak tanınır. Ancak mevcut veri modelinde ürün stok/SKU/barkod eşleştirme tablosu bulunmadığı için ürün barkodundan ürün kartı getirme henüz desteklenmez; bunun için ürün barkodu alanı ve ürün kayıt ekranı gerekir. Kamera kullanımı HTTPS ve tarayıcı kamera izni gerektirir.
