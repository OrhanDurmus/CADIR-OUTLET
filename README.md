# CADIR-OUTLET

Statik PWA müşteri uygulaması ve yönetim paneli. Veriler Supabase üzerinden okunur ve yazılır.

## Dosyalar

- `index.html`: müşteri uygulaması
- `admin.html`: MFA korumalı yönetim paneli
- `scripts/customer-disposition.js`, `scripts/admin-disposition.js` ve `scripts/admin-staff.js`: Müşteri iade tercihleri, yönetici kuyruğu ve personel erişim yönetimi
- `manifest.webmanifest`: PWA manifest
- `sw.js`: çevrimdışı önbellek
- `logo.png`: uygulama logosu

## Çalıştırma

```bash
python3 -m http.server 4173
```

- Müşteri: `http://127.0.0.1:4173/`
- Yönetim: `http://127.0.0.1:4173/admin.html`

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

Tablo, RPC, Storage bucket ve RLS tanımları bu statik depo içinde bulunmuyorsa üretim ortamında ayrı migration dosyalarıyla sürümlendirilmelidir.

### Onaylanmayan ürün tercihi kurulumu

İade talebi/feragat özelliğinin veritabanı tarafı için `supabase/migrations/20261206090000_shipment_rejected_dispositions.sql` dosyasını Supabase SQL Editor'de çalıştırın. Bu migration, müşterinin yalnızca kendi tartımı tamamlanmış gönderisi için tek bir karar kaydetmesini sağlar; yönetici panelinde kayıtlı tercihler listelenir. İade seçeneği otomatik kargo/geri ödeme başlatmaz, işletmenin işleme alacağı bir iade talebi oluşturur. Migration daha önce çalıştırıldıysa ve REST API tabloyu bulamıyorsa SQL Editor'de `NOTIFY pgrst, 'reload schema';` komutunu çalıştırarak API şemasını yenileyin.

İade kapsamını (yalnızca onaylanmayanlar / tüm gönderi) kaydetmek için ilk migration'dan sonra `supabase/migrations/20261206092500_add_return_scope.sql` dosyasını da aynı Supabase projesinde çalıştırın.

### Personel ve yetkiler

Personel yetkilerini etkinleştirmek için, `20261206090000_shipment_rejected_dispositions.sql` migration'ından sonra sırasıyla `supabase/migrations/20261206102000_business_staff_permissions.sql` ve `supabase/migrations/20261206105000_staff_usernames_and_passwords.sql` dosyalarını Supabase SQL Editor'de çalıştırın. Ardından Supabase CLI ile projeyi bağlayıp `supabase functions deploy admin-create-staff` komutuyla `supabase/functions/admin-create-staff/index.ts` Edge Function'ını dağıtın. Function, Supabase'in `SUPABASE_URL`, `SUPABASE_ANON_KEY` ve `SUPABASE_SERVICE_ROLE_KEY` sunucu ortam değişkenlerini kullanır; service-role anahtarını tarayıcıya eklemeyin.

Tam yetkili yönetici, **Personel ve yetkiler** bölümünden kullanıcı adı, ilk şifre ve bölüm yetkilerini belirleyerek personel hesabı oluşturabilir; personelin ayrıca Supabase panelinde hesap açması gerekmez. Personel yönetim paneline kullanıcı adı ve şifresiyle giriş yapar. Mevcut personel e-posta girişini kullanmaya devam edebilir. Yetkili yönetici listeden yetki düzenleyebilir, isteğe bağlı olarak şifre yenileyebilir veya hesabı kaldırabilir. Personel girişi MFA gerektirmez; tam yetkili yönetici işlemleri MFA/AAL2 ile korunur. Şifreler veritabanında tutulmaz; Supabase Auth tarafından yönetilir.

Yetkiler raporlar, gönderiler/dekontlar, müşteri görüntüleme, yıldızlı üyelikler, kategori/fiyat, ödeme yöntemleri, kampanya/gönderim ayarları ve marka/içerik bölümlerini kapsar. Yetkiler hem paneldeki modülleri hem de veritabanı RLS erişimini sınırlar. Personel yönetimi yalnızca tam yetkili yöneticilere açıktır.

Personelin müşteri profillerindeki telefon ve diğer kişisel alanları görmesini engelleyip yalnızca ad-soyad bilgisini açmak için `supabase/migrations/20261206110000_staff_customer_name_only.sql` dosyasını önceki personel migration'larından sonra çalıştırın. Bu migration, profil tablosunu personel erişimine kapatır ve yetkili personele yalnızca ad-soyad döndüren kısıtlı bir RPC sağlar. Tam yetkili yöneticiler mevcut müşteri bilgilerini görmeye devam eder.

Personel girişinde MFA'yı devre dışı bırakıp yönetici MFA'sını korumak için `supabase/migrations/20261206112000_staff_without_mfa.sql` dosyasını çalıştırın. Bu ayar personel bölüm yetkilerini değiştirmez; tam yetkili yönetici işlemleri MFA/AAL2 gerektirmeye devam eder.

Gönderi yetkili personelin tamamlanan/reddedilen gönderileri ve ödeme/doküman araçlarını görmemesi, yalnızca "Tartıldı" aşamasına kadar ilerleyebilmesi için `supabase/migrations/20261206113000_staff_shipment_controls.sql` ve ardından `supabase/migrations/20261206114000_hide_terminal_shipments_from_staff.sql` dosyalarını uygulayın. Son migration, tamamlanan/reddedilen ve iptal gönderilerini RLS ile personel API sorgularından da gizler. Yönetici ekranında gönderi kartlarının kayıt kimlikleri altında müşteri adı ve telefon görünür; personel ekranında yalnızca ad-soyad gösterilir.

Müşterinin kendi hesabını ve kişisel verilerini silebilmesi (harici uygulama mağaza gereksinimi) için `supabase/migrations/20261206120000_delete_own_account.sql` dosyasını çalıştırın. Müşteri profil sayfasındaki "Hesabımı sil" düğmesi bu RPC'yi çağırır; yönetici ve personel hesapları bu yöntemle silinemez. Yasal metin taslakları `yasal-metinler.md` dosyasındadır; işletme bilgileri doldurulup yönetim paneline yapıştırılmalıdır.

## Müşteri talep merkezi ve kalite kuralları

**Müşteriye açılış kapalıdır:** `scripts/customer-request-center.js` içindeki `CUSTOMER_EXPERIENCE_ENABLED` ve `index.html` içindeki `CUSTOMER_SHIPMENT_PROGRESS_ENABLED` bayrakları güvenli varsayılan olarak `false` ayarlanmıştır. Böylece destek menüsü, müşteri talep ekranı, yıldız ilerleme kartı, askı bildirimleri ve yeni gönderi ilerleme çubuğu müşteri arayüzünde etkinleşmez; mevcut gönderi durum listesi korunur. Açılış için ayrıca işletme onayı ve ayrı bir sürüm/değişiklik gerekir. PR birleştirilse bile bu bayraklar kapalı kalır.

Yeni müşteri talep merkezi ve üyelik/fire otomasyonu için `supabase/migrations/20261207200000_customer_request_center_quality_rules.sql` migration dosyası hazırlanmıştır.

Bu migration henüz canlı CADIR-OUTLET veritabanına uygulanmamıştır. Canlı veritabanında geçmiş migration kayıtları ile mevcut nesneler arasında daha önce tespit edilmiş uyuşmazlık bulunduğundan, bu dosya da migration geçmişi ve ön koşullar uzlaştırılmadan SQL Editor'de veya `db push` ile çalıştırılmamalıdır. Önce ayrı bir test veritabanında doğrulanmalı, sonra canlıya geçiş için ayrıca açık onay alınmalıdır.

Migration'ın kapsamı:
- Müşteri taleplerinin tüm türlerinde kullanıcı başına en fazla iki açık talep; sınır veritabanında kilitli/atomik kontrol edilir.
- Aranma, ödeme sorunu, uygulama sorunu, askı kaldırma ve genel talep aynı havuzda sayılır.
- Askıdaki müşteri yeni gönderi oluşturamaz; ancak askı kaldırma başvurusu yanında ödeme/uygulama gibi destek talepleri de gönderebilir.
- Askı kaldırma yalnızca AAL2 doğrulamalı yöneticinin onayıyla hesabı yeniden aktif eder.
- Firesiz gönderi kilogramları 10 kg eşiğine birikimli katkı sağlar.
- Gönderi yalnızca `completed` durumuna geçtiğinde son iki tamamlanmış gönderinin ağırlıklı fire oranı değerlendirilir; `weighed` aşamasında erken değerlendirme yapılmaz.
- Yıldız düşürme eşiği yönetici panelinden değiştirilebilir; varsayılanı %5'tir. Üst üste iki tamamlanmış gönderide de herhangi bir miktarda fire oluşursa hesap askıya alınır.
- Mevcut tek yıldız üyelik rozeti kullanılır; bir yıldız düşürme rozeti pasife alır.
- Personel izinleri yalnızca gönderi kabul ve tartım (`shipments`) ile sınırlandırılır; mevcut personel kayıtları bu izne normalize edilir.
- Personel ödeme alanlarını, yıldız üyeliği, fiyat/kategori ve yönetim ayarlarını değiştiremez; personel menüsü yalnızca gönderi modülünü gösterir.
- Personelin yıldız üyelik ve kalite eşiği yönetim politikaları kaldırılır.

Uygulama dosyaları:
- `scripts/customer-request-center.js`: müşteri destek merkezi, açık talep sayacı, üyelik ilerleme çubuğu ve askı durumu
- `scripts/admin-customer-requests.js`: yönetici talep kuyruğu, ödeme sorunu banner'ı ve dinamik kalite ayarları
- `scripts/customer-quality.test.mjs`: ağırlıklı fire, rolling pencere, 10 kg birikim ve talep limiti kontrolleri

**Geçmiş gönderiler:** Migration, kurulduğu andan sonra tartımı tamamlanan gönderileri kalite değerlendirmesine alır. Eski gönderiler için otomatik geriye dönük ceza veya üyelik kazanımı yapılmaz.
