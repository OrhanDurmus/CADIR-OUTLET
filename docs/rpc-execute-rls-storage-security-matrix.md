# ÇADIR OUTLET — RPC EXECUTE, RLS, Storage ve Negatif Test Güvenlik Sözleşmesi

> Tarih: 6 Aralık 2026  
> Dal: `feature/customer-requested-updates`  
> Tür: Tasarım ve test kabul sözleşmesi; migration veya uygulama kodu değildir.  
> Dayanak: `rpc-screen-data-contract-mapping.md`, `rpc-contracts-and-authorization-design.md`, `current-supabase-access-matrix.md`, `supabase-staff-data-access-audit.md`, `payment-proof-flow-security-review.md` ve `supabase-security-design-validation.md`.

## 1. Amaç ve güvenlik ilkesi

Bu belge, yeni personel ve ödeme iş akışlarının veritabanı/API sınırlarını, RPC EXECUTE erişimini, RLS beklentilerini, Storage erişimini ve uygulama öncesi negatif testlerini tek sözleşmede toplar.

Temel ilkeler:

1. Yetki istemciden gelen `role`, `actor_id`, `user_id`, `is_admin`, `permission_key` veya benzeri alanlarla belirlenmez. Kimlik `auth.uid()` üzerinden alınır.
2. Yönetici işlemleri mevcut `business_admins` üyeliği ve AAL2 koşulunu sunucuda doğrular.
3. Personel işlemleri her çağrıda aktif personel üyeliğini, ilgili sabit izin anahtarını ve hedef gönderiye aktif atamayı doğrular.
4. Müşteri işlemleri gönderi sahipliğini `auth.uid()` ile doğrular.
5. Personel, hassas temel tablolara doğrudan geniş SELECT/INSERT/UPDATE yetkisi almaz; yalnızca açık alan listeli RPC DTO'su kullanır.
6. Ödeme izni, kişisel veri erişimini veya genel finans/dekont okuma yetkisini genişletmez.
7. Dekont Storage'a yüklenmeden `paid` geçişi yapılamaz. Yükleyen ve ödemeyi işaretleyen aktör ayrı kaydedilebilir.
8. Bu belge hiçbir canlı Supabase değişikliğine izin vermez; uygulama öncesi tasarım ve test kriteridir.

## 2. Mevcut durum ile hedef tasarımın ayrımı

### 2.1 Canlı kaynak incelemesinde doğrulanmış mevcut durum

- Mevcut 17 `public` tablosunun tümünde RLS etkin.
- Mevcut şemada personel üyeliği, personel izinleri, gönderi ataması, kabul/red tartım satırı, iade, sözleşme kabulü veya dekont metadata tabloları bulunmuyor.
- `profiles` tablosunda `full_name` ve `phone` aynı tabloda; `addresses` açık adres/şehir/ilçe içeriyor.
- `shipments` ve `shipment_operations` tablolarında authenticated SELECT grant'i mevcut; `shipment_operations` için INSERT/UPDATE grant'leri de mevcut.
- `shipment_operations` finansal ve ödeme referansı/notu alanları içeriyor.
- Personel için mevcut Storage policy'si yok.
- `payment-receipts` yükleme politikası Yönetici AAL2 ve ödeme durumunun zaten `paid` olmasını gerektiriyor. Bu, istenen proof-first akışıyla çelişiyor.
- Mevcut müşteri dekont okuma politikası kendi gönderisi + `paid` koşuluna bağlı.
- `calculate_shipment_weighing` mevcut haliyle Yönetici AAL2 + `business_admins` kontrolü yapıyor; doğrudan personel tartım RPC'si olarak kullanılamaz.

### 2.2 Hedef tasarım

Aşağıdaki roller ve RPC'ler önerilen hedeftir; mevcut canlı yetki veya fonksiyon olarak kabul edilmemelidir. Kesin grant/policy değişiklikleri, kod ve migration tasarımı ayrıca gözden geçirildikten sonra yapılabilir.

## 3. Rol tanımları

| Rol | Tanım | Güvenlik dayanağı |
|---|---|---|
| Anon | Oturumsuz API çağrısı | Yalnızca açıkça anonim olması gereken katalog/validasyon yüzeyi |
| Müşteri | Oturum açmış gönderi sahibi | `auth.uid()` + sahiplik |
| Normal personel | Aktif personel hesabı | Aktif üyelik + her RPC için sabit izin + gönderi ataması |
| Ödeme yetkili personel | Ödeme izni verilmiş aktif personel | Normal personel koşulları + `payments.record` + gönderi ataması |
| Yönetici AAL1 | Yönetici hesabı, MFA seviyesi yetersiz | Korunan yönetici işlemlerine erişemez |
| Yönetici AAL2 | Yönetici hesabı ve MFA seviyesi AAL2 | `business_admins` üyeliği + AAL2 |
| service_role | Güvenilir sunucu/operasyon anahtarı | Yalnızca sunucu ortamı; tarayıcıya hiçbir koşulda verilmez |

## 4. Doğrudan tablo erişimi hedef matrisi

Bu bölüm yeni bir izin verme talimatı değil, uygulama sonrası beklenen erişim testidir.

| Tablo/kaynak | Anon | Müşteri | Normal personel | Ödeme personeli | Yönetici AAL2 |
|---|---|---|---|---|---|
| `profiles` | Yok | Yalnızca kendi satırı, mevcut model | Doğrudan yok | Doğrudan yok | Mevcut Yönetici sınırı |
| `addresses` | Yok | Yalnızca kendi adresi | Yok | Yok | Mevcut Yönetici akışı ayrıca korunur |
| `shipments` | Yok | Yalnızca kendi gönderileri | Doğrudan yok | Doğrudan yok | Mevcut Yönetici sınırı |
| `shipment_operations` | Yok | Yalnızca kendi gönderisinin mevcut müşteri yüzeyi | Doğrudan yok | Doğrudan yok | Mevcut Yönetici sınırı |
| `shipment_items` | Yok | Kendi gönderisi | Doğrudan yok; dar DTO | Doğrudan yok; dar DTO | Mevcut Yönetici sınırı |
| `shipment_photos` | Yok | Kendi gönderisi | Yalnızca atanmış iş için kontrollü fotoğraf erişimi; karar/policy ayrıca tasarlanmalı | Aynı | Mevcut Yönetici sınırı |
| `shipment_bank_recipients` | Yok | Mevcut müşteri kapsamı | Yok | Yok | Mevcut Yönetici sınırı |
| `settings_audit` | Yok | Yok | Yok | Yok | AAL2 |
| Yeni personel tabloları | Yok | Yok | Yalnızca kendi üyelik/izin/atama kapsamı; doğrudan tablo yerine RPC tercih | Aynı | AAL2 yönetim RPC'leri |
| Dekont metadata tablosu | Yok | Kendi gönderisi için müşteri DTO'sunda sınırlı durum | Yok | Kendi atanmış işi için metadata yazma RPC'si; doğrudan tablo yok | AAL2 |
| `payment-receipts` Storage | Yok | Kendi gönderisi ve mevcut paid sonrası okuma koşulu | Yok | Yalnızca atanmış gönderiye proof upload; okuma/indirme varsayılan kapalı | Mevcut AAL2 okuma/yükleme, yeni akışla uyarlanmış |

**Kolon gizliliği notu:** RLS satırları sınırlar; aynı tablo SELECT grant'i içindeki kolonları rol bazında ayırmaz. Personel için `profiles` SELECT policy'si ekleyerek yalnızca `full_name` göstermeye çalışmak güvenli değildir; `phone` aynı SELECT yüzeyinde kalır. Personel adı, dar DTO/RPC üzerinden tek `full_name` alanı olarak sunulmalıdır. Otomatik ad/soyad bölme yapılmamalıdır.

## 5. RPC EXECUTE sözleşmesi

### 5.1 Genel ACL ilkesi

- Yeni istemci RPC'lerinde EXECUTE yalnızca gerçekten çağırması gereken role verilir.
- Her yeni fonksiyon için PostgreSQL'in varsayılan PUBLIC EXECUTE davranışı açıkça ele alınır; gereksiz PUBLIC/anon erişimi bırakılmaz.
- `private` yardımcı fonksiyonları istemcinin doğrudan çağıracağı API olarak tasarlanmaz.
- Trigger fonksiyonları, audit yardımcıları ve temizlik fonksiyonları istemci RPC yüzeyine açılmaz.
- `service_role` yalnızca sunucu tarafında kullanılır; tarayıcı bundle'ına veya istemci konfigürasyonuna konulmaz.
- EXECUTE izni tek başına yeterli değildir. Fonksiyon gövdesi rol, sahiplik, izin, atama, durum, revision ve idempotency kontrollerini yapmalıdır.

### 5.2 Hedef RPC rol matrisi

| RPC grubu / örnek | Anon | Müşteri | Normal personel | Ödeme personeli | Yönetici AAL1 | Yönetici AAL2 |
|---|---:|---:|---:|---:|---:|---:|
| `staff_get_assigned_shipments` | Reddet | Reddet | Aktif üyelik + `shipment.view_assigned` | Aynı | Reddet | Yönetici ekranı için ayrı RPC |
| `staff_get_shipment_detail` | Reddet | Reddet | İzin + aktif atama | İzin + aktif atama | Reddet | Yönetici ekranı için ayrı RPC |
| `staff_record_weighing` | Reddet | Reddet | `shipment.weigh` + aktif atama | Yalnızca ayrıca bu izin verilmişse | Reddet | Ayrı Yönetici tartım işlemi |
| `staff_update_shipment_stage` | Reddet | Reddet | `shipment.stage_update` + aktif atama | Yalnızca ayrıca bu izin verilmişse | Reddet | Ayrı Yönetici işlemi |
| `staff_process_return` | Reddet | Reddet | `returns.process` + aktif atama | Varsayılan reddet | Reddet | AAL2 |
| `staff_register_payment_proof` | Reddet | Reddet | Reddet | `payments.record` + aktif atama | Reddet | AAL2 eşdeğeri ayrı yönetici yolu |
| `staff_mark_shipment_paid` | Reddet | Reddet | Reddet | `payments.record` + aktif atama | Reddet | AAL2 eşdeğeri ayrı yönetici yolu |
| `customer_set_rejected_goods_decision` | Reddet | Yalnızca kendi gönderisi | Reddet | Reddet | Reddet | Yönetici için ayrı destek/işlem yolu |
| `customer_get_shipment_detail` | Reddet | Yalnızca kendi gönderisi | Reddet | Reddet | Reddet | Yönetici için ayrı DTO |
| Gönderi oluşturma / sözleşme kabulü | Reddet | Authenticated müşteri; mevcut doğrulamalar + kabul kanıtı | Reddet | Reddet | Reddet | Yönetici adına müşteri oluşturma varsayılmaz |
| `admin_*` personel/izin/atama RPC'leri | Reddet | Reddet | Reddet | Reddet | Reddet | `business_admins` + AAL2 |
| `private.require_*` yardımcıları | Reddet | Doğrudan reddet | Doğrudan reddet | Doğrudan reddet | Doğrudan reddet | Doğrudan reddet |
| Trigger/audit/cleanup fonksiyonları | Doğrudan çağrı yok | Doğrudan çağrı yok | Doğrudan çağrı yok | Doğrudan çağrı yok | Doğrudan çağrı yok | Doğrudan çağrı yok |

Bu matris hedef RPC erişim davranışıdır; PostgreSQL ACL ifadeleri veya kesin migration değildir. Özellikle mevcut `submit_photo_shipment` ve diğer fonksiyonların ACL'leri, yeni sözleşme akışı tasarlanırken mevcut müşteri akışını bozmayacak şekilde ayrı incelenmelidir.

### 5.3 SECURITY INVOKER / DEFINER sınıflandırması

1. Varsayılan yaklaşım SECURITY INVOKER olmalıdır.
2. SECURITY DEFINER yalnızca çağıranın doğrudan erişmemesi gereken hassas tabloyu kontrollü biçimde işlemek için gerçekten gerekliyse kullanılmalıdır.
3. SECURITY DEFINER seçilirse:
   - Fonksiyon sahibi ve RLS bypass etkisi belgelenir.
   - `auth.uid()` ile gerçek çağıran doğrulanır.
   - Üyelik, sabit izin, atama ve kayıt sahipliği fonksiyon içinde kontrol edilir.
   - `search_path` sabitlenir; tüm tablo/fonksiyon referansları schema-qualified yazılır.
   - EXECUTE ACL açıkça sınırlandırılır.
   - Private helper'ın çağrı zinciri ve gerekli iç EXECUTE izinleri test edilir.
4. Bir fonksiyonun SECURITY DEFINER olması, içindeki kontrolü gereksiz kılmaz. Fonksiyon sahibi yetkisiyle çalışmak, yetki kontrolünü atlama izni değildir.
5. Mevcut `calculate_shipment_weighing` Yönetici AAL2 kontrolü taşıdığından personel için bu kontrolü gevşetmek yerine ayrı personel tartım RPC'si ve hesaplama yardımcı sınırı tasarlanmalıdır.
6. Mevcut trigger zinciri atlanmamalı veya yalnızca personel işlemi için sessizce devre dışı bırakılmamalıdır.

## 6. Dekont Storage güvenlik sözleşmesi — proof-first

### 6.1 Zorunlu iş sırası

1. Yetkili kişi ilgili gönderi için upload intent başlatır.
2. Sunucu aktif kullanıcıyı, Yönetici AAL2 veya personel `payments.record` iznini ve personel için aktif atamayı doğrular.
3. Sunucu tek kullanımlık, kısa ömürlü ve gönderi/personel kapsamına bağlı upload token veya eşdeğer kontrollü hedef üretir.
4. Dosya `payment-receipts` private bucket'ına yüklenir.
5. Kayıt RPC'si Storage nesnesinin varlığını, beklenen path'i, bucket'ı, MIME/boyut sınırını ve token'ın kullanılabilirliğini doğrular; proof metadata'sını kaydeder.
6. Ayrı paid RPC'si geçerli proof metadata'sını ve nesne varlığını yeniden doğrular; tartım/tutar koşullarını ve ödeme yetkisini kontrol eder.
7. Paid durumu, `paid_at`, ödemeyi işaretleyen actor ve audit olayı tek DB transaction içinde yazılır.
8. Müşteri, yalnızca kendi gönderisi için mevcut paid sonrası okuma koşulu sağlandığında dekontu görür.

Dekont metadata kaydı olmadan `paid` geçişi kesin olarak reddedilmelidir.

### 6.2 Storage path ve politika sınırları

- İstemci serbest path, başka gönderi UUID'si veya başka personel kimliği seçerek kapsam genişletemez.
- Path sunucu tarafından verilen intent ile bağlanmalı; gönderi + upload eden üyelik/actor + tekil proof referansı eşleşmelidir.
- Dosya boyutu ve MIME allowlist'i bucket ve RPC katmanında tutarlı doğrulanmalıdır.
- Yeni yükleme `upsert:false` ile tasarlanırsa yalnızca gerekli INSERT erişimi hedeflenir; SELECT/UPDATE gereksiz yere açılmaz.
- Personel için genel bucket SELECT, listeleme, signed URL üretimi veya dekont indirme hakkı verilmez.
- Dekontu yükleyenin kendi dosyasını önizleme/indirme hakkı ayrı iş kararıdır; bu belge varsayılan olarak kapalı tutar.
- Yönetici AAL2 erişimi ve müşterinin kendi paid gönderisi için mevcut okuma davranışı regresyon testleriyle korunur.
- `storage.objects` metadata'sı SQL ile doğrudan INSERT/UPDATE/DELETE edilmez; dosya işlemleri Storage API üzerinden yapılır.

### 6.3 Storage ve DB atomiklik sınırı

Storage yüklemesi ile PostgreSQL transaction tek atomik işlem değildir. Bu nedenle:
- Yükleme başarılı, metadata yazımı başarısız olursa nesne yetim kalabilir.
- Yetim nesne için süre/işaret/temizlik politikası tanımlanmalıdır.
- Metadata olmadan paid olamaz.
- Aynı idempotency anahtarı ve aynı payload tekrarlandığında ikinci proof/paid kaydı üretilmemelidir.
- Aynı gönderiye eşzamanlı upload yarışında tek aktif proof veya açıkça tanımlı çoklu proof sürümleme kuralı uygulanmalıdır.
- Paid sonrası proof normal personel akışında değiştirilemez/silinemez; düzeltme gerekiyorsa ayrı Yönetici AAL2 ve audit'li süreç gerekir.

**Mevcut politika çelişkisi:** Şu anki `receipt_admin_upload` koşulu gönderinin zaten `paid` olmasını bekliyor. Bu koşul hedef akışta aynı haliyle korunamaz; ancak yeni Storage ve metadata tasarımı hazır olmadan canlı politika değiştirilmemelidir.

## 7. RLS ve hassas DTO kuralları

### 7.1 Personel DTO allowlist

Görev ve operasyon ihtiyacına göre dönebilecek alanlar:
- İnsan-okur gönderi kodu
- Oluşturulma zamanı ve operasyon aşaması
- Müşteri `full_name` gösterimi
- Kategori/ürün etiketi ve beyan edilen kilo
- Tartım için gerekli measured/accepted/rejected kilo alanları
- Revision ve opaque atama referansı
- Yalnızca görev için zorunluysa sınırlı işlem durumu

Personel DTO'suna girmemesi gereken alanlar:
- Telefon, e-posta, auth metadata
- Açık adres, şehir, ilçe, adres etiketi
- Müşteri UUID'si, gereksiz auth/user referansları
- IBAN ve banka alıcısı bilgileri
- Ödeme referansı/notu ve genel finans kayıtları
- Dekont object path, signed URL ve dekont dosya içeriği (ayrı onay yoksa)
- Genel audit JSON, eski/yeni hassas değerler
- İstemcinin belirlediği finansal hesap değerleri

Ödeme yetkisi bu yasaklı kişisel veri alanlarından hiçbirini açmaz. Müşteri ad-soyad gösterimi tek `full_name` alanıdır; mevcut veriyi otomatik parçalama yapılmaz.

### 7.2 Finansal alanların kaynağı

Personel istemcisinden `unit_price`, `bonus`, `approved_amount`, `total_amount`, `payment_status` veya `paid_at` kabul edilmez. Bunlar sunucu tarafında hesaplanır veya özel ödeme RPC'si tarafından yönetilir. Personel tartım girdisi yalnızca izinli kategori kilo alanları, expected revision ve idempotency anahtarıyla sınırlanır.

## 8. Negatif test sözleşmesi

Her yeni RPC, Storage policy ve DTO için aşağıdaki testler staging/test ortamında gerçek müşteri verisi kullanılmadan geçmelidir.

### 8.1 Kimlik ve rol sahteciliği

- Anon çağrı tüm personel, müşteri-özel ve Yönetici RPC'lerinde reddedilir.
- İstemci payload'ına `role=admin`, `is_admin=true`, `actor_id` veya `payments.record` eklemek yetki sağlamaz.
- Başka kullanıcının UUID'sini `user_id` olarak göndermek kimliği değiştirmez.
- Yönetici AAL1, Yönetici AAL2 RPC'sini çağıramaz.
- Yönetici AAL2 olmayan oturumda mevcut yönetici yetkili UI veya API davranışı korumalı işlem yapamaz.
- Personel rolü `business_admins` üyeliği gibi kabul edilmez.

### 8.2 Personel üyelik, izin ve atama

- Pasif/iptal edilmiş personel tüm yeni personel RPC çağrılarında reddedilir.
- İzin iptalinden sonraki ilk çağrı reddedilir; eski JWT claim'i erişimi sürdürmez.
- Atama iptalinden sonraki ilk çağrı reddedilir.
- Başka personele atanmış gönderi için görev listesi/detay/tartım/aşama/iade/ödeme çağrıları reddedilir.
- Normal personel `payments.record` izni olmadan proof upload veya paid çağrısı yapamaz.
- Ödeme yetkili personel de yalnızca atanmış gönderide işlem yapabilir.
- İzin anahtarı istemciden serbestçe seçilemez; RPC'nin sabit izin anahtarı dışında işlem yapılamaz.

### 8.3 Kişisel veri sızıntısı

- Normal ve ödeme yetkili personel DTO'sunda telefon, e-posta, açık adres, ilçe/şehir, IBAN, müşteri UUID'si, ödeme referansı/notu bulunmaz.
- Personel doğrudan `profiles` SELECT ile `phone` alamaz.
- Personel doğrudan `addresses` SELECT ile başka müşterinin adresini alamaz.
- Personel `shipments` veya `shipment_operations` üzerinden atanmadığı gönderiyi veya finansal alanları okuyamaz.
- Arama, sayfalama, export, hata yanıtı, audit/log ve browser network payload'ları da aynı alan allowlist'ine uyar.
- Ödeme izni, müşteri PII alanlarının görünürlüğünü artırmaz.

### 8.4 Tartım, revision ve idempotency

- Gönderide bulunmayan kategori reddedilir.
- Negatif, aşırı veya izin verilmeyen hassasiyette kilo reddedilir.
- Her satır için ölçülen kilo = kabul + red koşulu sağlanmıyorsa işlem reddedilir.
- Stale `expected_revision` reddedilir ve mevcut kayıt ezilmez.
- Aynı idempotency anahtarı aynı payload ile tekrarlandığında tek işlem sonucu döner.
- Aynı idempotency anahtarı farklı payload ile kullanılırsa reddedilir.
- Paid/iptal/tamamlanmış veya tartıma kapalı gönderide tartım değişikliği reddedilir.
- Personel çağrısı mevcut trigger ve paid korumalarını atlayamaz.

### 8.5 Dekont ve ödeme

- Dekont yokken paid işaretleme reddedilir.
- Başka gönderinin proof ID'si veya Storage path'i kullanılamaz.
- Başka personelin upload intent/token'ı kullanılamaz.
- Süresi dolmuş, kullanılmış veya iptal edilmiş token reddedilir.
- İzin verilmeyen MIME türü veya boyut aşımı reddedilir.
- Storage nesnesi yoksa metadata kaydı ve paid işlemi reddedilir.
- Metadata yazımı başarısız olduğunda yetim dosya temizlik senaryosu çalışır.
- Normal personel upload ve paid işlemlerinde reddedilir.
- Ödeme yetkili ama atanmamış personel reddedilir.
- Personel dekontu listeleyemez/indiremez/signed URL alamaz (ayrı onay gelmedikçe).
- Uploader ID/time ile paid actor ID/time doğru kaydedilir; iki aktör farklı olabilir.
- Paid sonrası dosya değişikliği/silme normal akışta reddedilir.
- Müşteri yalnızca kendi gönderisinin dekontunu paid koşulu sağlandığında okuyabilir.
- Yönetici AAL2 dekont okuma/yükleme yetkisi regresyona uğramaz.

### 8.6 Müşteri sözleşme ve sahiplik

- Sözleşme kabul referansı olmadan gönderi oluşturma reddedilir.
- İstemci eski/başka sözleşme sürümünü dayatamaz; sunucu etkin sürüm/hash'i belirler.
- Kabul kanıtı ile gönderi oluşturma aynı transaction içinde tamamlanır; kısmi kayıt bırakılmaz.
- Müşteri başka kullanıcının shipment ID'siyle detay veya iade kararı alamaz.
- Müşteri yalnızca kendi gönderisinde red ürün return/forfeit kararı verebilir.
- Mevcut fotoğraf, adres sahipliği, kategori ve idempotency kontrolleri korunur.

### 8.7 Mevcut müşteri ve Yönetici regresyonları

- Müşteri gönderi oluşturma akışı mevcut kategori/fotoğraf/adres kontrolleriyle çalışır.
- Müşteri yalnızca kendi gönderilerini ve mevcut paid sonrası dekontunu görür.
- Yönetici AAL2 mevcut gönderi/finans/ayar/audit işlevlerini kaybetmez.
- Yönetici AAL1 korumalı işlemlere erişemez.
- Mevcut tartım trigger'ları, paid kilitleri, iptal korumaları ve audit kayıtları personel RPC'si eklenince de çalışır.
- Eski gönderiler yeni kabul/red alanlarına varsayımla/backfill tahminiyle dönüştürülmez.

## 9. Uygulama öncesi çözülmesi gereken kararlar

Aşağıdaki kararlar güvenlik sözleşmesinde açık bırakılmıştır; varsayımla kodlanmamalıdır:

1. Personel oturumları için AAL2/MFA zorunluluğu.
2. Dekontu yükleyen personelin kendi yüklediği dosyayı önizleme/indirme hakkı.
3. Personelin ödeme yöntemini görüp görmeyeceği.
4. Tartımda ölçülen/kabul/red kilogramlarının ödeme formülüne ve bonus eşiğine etkisi.
5. İade kısmi mi tam mı; kargo bedelinin tutarı, tahsilatı ve iade durum makinesi.
6. Etkin müşteri sözleşmesinin metni, sürümü ve yürürlük kuralı.
7. Personel atama modeli ve stage geçişlerinin tam allowlist'i.
8. Bir gönderide aynı anda birden çok proof kaydına izin verilip verilmeyeceği.

Kararlar verilene kadar ilgili RPC/DTO alanı veya state geçişi varsayımla genişletilmez.

## 10. Uygulama sırası ve durdurma kapıları

1. Hedef veri modeli ve mevcut tartım/trigger uyumu kesinleştirilir.
2. Her RPC için INVOKER/DEFINER kararı, fonksiyon sahibi, search_path, EXECUTE ACL ve iç helper zinciri hazırlanır.
3. RLS/grant/Storage tasarımı bu sözleşmeye göre migration taslağına dönüştürülür; önce yalnızca yerel/test ortamı planlanır.
4. Personel DTO'su ve negatif testler staging/test ortamında sentetik verilerle doğrulanır.
5. Proof-first upload/metadata/paid akışı Storage ve DB telafi senaryolarıyla test edilir.
6. Müşteri ve Yönetici regresyonları geçmeden sürüm adayı kabul edilmez.
7. Canlı migration, deploy, PR veya merge ayrı açık onay gerektirir.

## 11. Bu çalışmada yapılmayanlar

- Hiçbir Supabase tablo, veri, grant, RLS policy, function, trigger veya Storage policy değiştirilmedi.
- Hiçbir migration oluşturulup uygulanmadı.
- Uygulama kodu değiştirilmedi.
- Deploy, PR veya merge yapılmadı.
- Gerçek müşteri kaydı üzerinde test yapılmadı.

**Sonuç:** Güvenlik sınırı, doğrudan personel tablo erişimi yerine dar RPC/DTO'dur. Ödeme izni yalnızca atanmış gönderide proof yükleme ve paid işleme yetkisi verir; dekont okuma ve kişisel veri erişimi ayrı ve kapalı kalır. Proof-first sırası mevcut Storage politikasıyla çeliştiğinden, metadata ve telafi tasarımı tamamlanmadan canlı policy değişikliği yapılmamalıdır.
