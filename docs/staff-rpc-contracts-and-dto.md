# ÇADIR OUTLET — Personel RPC Sözleşmeleri ve Dar DTO Tasarımı

> Tarih: 6 Aralık 2026  
> Dal: `feature/customer-requested-updates`  
> Durum: Uygulama öncesi teknik sözleşme. SQL, migration, RPC veya canlı yetki değişikliği değildir.

## 1. Amaç ve sınırlar

Bu belge, onaylanan Yönetici ataması modelini istemciye güvenli biçimde sunacak RPC yüzeyini ve personel DTO alanlarını tanımlar.

Onaylı iş kuralı:
- Gönderiyi Yönetici personele atar.
- Personel yalnızca kendisine aktif atanmış gönderileri görür.
- Yönetici atamayı değiştirir veya iptal eder.
- Atama geçmişi korunur.

Değişmez güvenlik kuralları:
- Yönetici işlemleri mevcut `business_admins` üyeliği + AAL2 kontrolünü korur.
- Personel yetkisi Auth `user_metadata` veya istemcinin gönderdiği rol/izin bilgisine dayanmaz.
- Personel her RPC çağrısında aktif üyelik, izin ve aktif atama bakımından sunucuda doğrulanır.
- Personel doğrudan hassas tablolara geniş SELECT/INSERT/UPDATE alamaz.
- Personel DTO'sunda müşteri ad-soyadı dışında telefon, e-posta, açık adres, şehir/ilçe, adres etiketi veya müşteri UUID'si bulunmaz.
- Ödeme izni kişisel veri görünürlüğünü genişletmez.
- İstemci yalnızca RPC'den dönen alan allowlist'ini işler.

## 2. RPC isimlendirme ve sürümleme ilkesi

Aşağıdaki adlar önerilen sözleşme adlarıdır; mevcut Supabase projesinde tanımlı fonksiyonlar değildir. Uygulama öncesi katalog çakışması kontrol edilir. RPC'ler mümkünse `private` şemasında uygulanır; PostgREST erişimi gerekiyorsa yalnızca kontrollü API şemasından dar sarmalayıcılar açılır. SECURITY DEFINER gerekiyorsa `search_path = ''`, şema nitelemeli nesne adları ve dar EXECUTE ACL zorunludur.

## 3. Yönetici RPC yüzeyi

Tüm Yönetici RPC'leri:
- `auth.uid()` mevcut olmalı.
- `business_admins` üyeliği doğrulanmalı.
- `auth.jwt() ->> 'aal'` değeri `aal2` olmalı.
- Yetki ve kayıt kapsamı fonksiyon içinde tekrar doğrulanmalı.
- İstemciden gelen actor/user ID yetki kaynağı olarak kullanılmamalı; actor `auth.uid()` üzerinden alınmalı.
- İşlem ve değişiklik geçmişi sunucu zamanıyla kaydedilmeli.

### 3.1 Personel listesi

Önerilen fonksiyon: `manager_list_staff()`

Dönen alanlar:
- `staff_member_id`
- `user_id` (yalnızca Yönetici ekranında personel hesabını ayırt etmek için)
- `full_name`
- `active`
- `created_at`
- `updated_at`

E-posta/telefon gibi alanlar bu ilk sözleşmeye dahil değildir. Personel hesabı oluşturma/davet etme akışı ayrıca tasarlanır; bu RPC mevcut Auth kullanıcısına personel üyeliği bağlamak içindir.

### 3.2 Personel aktiflik durumu

Önerilen fonksiyon: `manager_set_staff_active(p_staff_member_id, p_active)`

- Yalnızca Yönetici AAL2 çağırabilir.
- Pasifleştirme, personelin sonraki görev listeleme/detay/işlem RPC çağrısını derhal engeller.
- Pasifleştirme aktif atamaları silmez; atamaları kapatma/yeniden atama politikası ayrı audit olayı olarak uygulanır.
- Aynı işlemde atama geçmişi korunur.
- Tekrarlanan aynı durum isteği idempotent olmalıdır.

### 3.3 Personel izinleri

Önerilen fonksiyonlar:
- `manager_list_staff_permissions(p_staff_member_id)`
- `manager_set_staff_permission(p_staff_member_id, p_permission_key, p_enabled)`

İzin anahtarları istemciden serbest metin olarak kabul edilmez. Sunucu allowlist'i:
- `shipment.view_assigned`
- `shipment.weigh`
- `shipment.stage_update`
- `returns.process`
- `payments.record`

Kurallar:
- `shipment.view_assigned` diğer görev izinlerinin önkoşuludur.
- `payments.record` varsayılan verilmez.
- İzin değişikliği actor, zaman, önceki değer ve yeni değer ile audit edilir.
- Yetki geri alındığında sonraki işlem RPC'si reddedilir.
- İzin kaydı atamayı veya aktif personel üyeliğini tek başına ikame etmez.

### 3.4 Atanmamış gönderiler ve atama

Önerilen fonksiyonlar:
- `manager_list_unassigned_shipments(p_limit, p_cursor)`
- `manager_assign_shipment(p_shipment_id, p_staff_member_id, p_expected_revision)`
- `manager_revoke_shipment_assignment(p_assignment_id, p_reason)`
- `manager_list_shipment_assignments(p_shipment_id)`

Atanmamış gönderi listesi yalnızca Yöneticiye açıktır. DTO'da Yönetici için gerekli müşteri ve gönderi bilgileri gösterilebilir; personel DTO kuralları bu Yönetici RPC'sine uygulanmaz.

Atama davranışı:
- Gönderi ve personel üyeliği aynı transaction içinde doğrulanır.
- Personel aktif olmalıdır.
- Aynı gönderide tek aktif ana sorumlu önerisi henüz kesin iş kararı değildir. İlk implementasyonda bu kural DB constraint olarak varsayılmaz; yarış koşulu ve çoklu görevli ihtiyacı ayrıca karara bağlanır.
- Atama değiştirilirken eski atama kapatılır ve yeni atama açılır; geçmiş satırı silinmez.
- `p_expected_revision` veya eşdeğer optimistic concurrency kontrolü ile iki Yönetici işleminin sessizce birbirini ezmesi engellenir.
- Aynı istek tekrarlandığında ikinci bir aktif atama üretmeyen idempotent davranış hedeflenir.

## 4. Personel RPC yüzeyi

### 4.1 Kendi görev listesi

Önerilen fonksiyon: `staff_list_my_assignments(p_limit, p_cursor)`

Sunucu kontrolleri:
1. `auth.uid()` mevcut.
2. Kullanıcının aktif personel üyeliği mevcut.
3. `shipment.view_assigned` izni aktif.
4. Yalnızca `auth.uid()` ile ilişkili personel üyeliğinin aktif atamaları sorgulanır.

Dönen liste alanları:
- `assignment_id`
- `shipment_code` (insan tarafından okunabilir; UUID yerine)
- `created_at`
- `stage` (izin verilen operasyon etiketi/kodu)
- `task_summary` (görev için gerekli, kişisel veri içermeyen kısa özet)
- `customer_full_name`

Liste DTO'suna ödeme tutarı, telefon, e-posta, adres, müşteri UUID'si, dekont yolu veya ödeme notu eklenmez.

### 4.2 Atanmış gönderi detayı

Önerilen fonksiyon: `staff_get_assigned_shipment(p_assignment_id)`

- Atama, çağıran personelin aktif üyeliğine bağlı ve aktif olmalıdır.
- Gönderi iptal edilmişse veya atama kapatılmışsa detay dönmez.
- İzinli operasyon görevi için gereken ürün/kategori ve fotoğraf referansları döner.
- Müşteri alanı yalnızca `customer_full_name` olur.
- Fotoğraf erişimi ayrıca Storage policy ile doğrulanır; DTO'da herkese açık URL üretilmez.

Detay DTO'sunda hiçbir koşulda:
- telefon, e-posta, açık adres, ilçe/şehir, adres etiketi;
- `profiles` veya Auth kullanıcı UUID'si;
- IBAN, banka alıcısı, ödeme referansı/notu;
- genel finans özeti, dekont URL/path'i;
- diğer gönderi veya personel kayıtları bulunmaz.

### 4.3 Operasyon yazma RPC'leri

Önerilen fonksiyonlar:
- `staff_record_weighing(p_assignment_id, p_payload, p_expected_revision, p_idempotency_key)`
- `staff_update_shipment_stage(p_assignment_id, p_stage, p_expected_revision, p_idempotency_key)`

Bunlar yalnızca imza/amaç düzeyinde tasarlanmıştır. Kabul-red kilo, fiyat/bonus hesabı ve izinli aşama geçişleri iş sahibi tarafından kesinleştirilmeden payload şeması ve davranışı kilitlenmez.

Her çağrıda:
- aktif üyelik;
- gerekli izin;
- aktif gönderi ataması;
- izin verilen mevcut→hedef aşama geçişi;
- iptal/paid kilitleri;
- revision ve idempotency;
- actor ve sunucu zamanı
doğrulanır.

Personel istemcisi `shipment_operations` tablosuna doğrudan INSERT/UPDATE yapmaz. Eski Yönetici tartım trigger zinciri de personel RPC'si için olduğu gibi kullanılmaz; ayrı sürümlü tartım tasarımıyla uyumlu hale getirilir.

## 5. Ödeme izni — ayrı RPC sınırı

Önerilen fonksiyonlar:
- `staff_create_payment_proof_intent(p_assignment_id, p_file_name, p_content_type, p_size)`
- `staff_finalize_payment_proof(p_upload_intent_id, p_idempotency_key)`
- `staff_mark_shipment_paid(p_assignment_id, p_proof_id, p_expected_revision, p_idempotency_key)`

Bu akış henüz uygulanmış değildir. Storage ve DB atomik olmadığı için intent, yükleme, metadata doğrulama ve paid geçişi ayrı adımlar olarak tasarlanır.

Zorunlu kontroller:
- aktif personel + `payments.record` + aktif atama;
- izinli MIME ve boyut;
- yalnızca sunucunun ürettiği gönderi kapsamlı path;
- Storage nesnesinin gerçekten mevcut olması;
- kanıt metadata'sının aynı gönderiye bağlı olması;
- paid işleminin aynı transaction'da proof'u tekrar doğrulaması;
- uploader actor/time ve paid işaretleyen actor/time ayrı tutulması.

Dekontu yüklemek tek başına `paid` yapmaz. Personelin başka personelin dekontunu okuma/indirme yetkisi varsayılan kapalıdır. Kendi yüklediği dekontu önizleme konusu ayrıca onaylanmalıdır.

## 6. Hata davranışı ve bilgi sızıntısı

- Atama yok, atama başka personele ait veya atama kapalı ise aynı genel `not_authorized_or_not_assigned` hata sınıfı döndürülür; gönderinin varlığı ifşa edilmez.
- Pasif üyelik ve eksik izin, istemciye hassas üyelik/izin kayıtları döndürmeden reddedilir.
- Beklenmeyen DB hataları istemciye SQL metni, tablo adı, policy detayı veya stack trace olarak dönmez.
- Liste ve detay DTO'ları açık alan allowlist'i ile üretilir; `SELECT *` kullanılmaz.
- Pagination sunucu tarafında üst limitlidir; istemci sınırsız kayıt talep edemez.

## 7. Kabul testleri

### Yetki ve atama
- Personel A yalnızca A'ya atanmış gönderileri görür.
- Personel A, Personel B'nin gönderisini UUID/assignment ID bilse de açamaz.
- Atama kapatılınca A'nın sonraki liste/detay/yazma çağrısı reddedilir.
- Pasif personel eski oturumla erişemez.
- İzin geri alınınca ilgili yazma RPC'si ilk sonraki çağrıda reddedilir.
- Yönetici AAL1 ile personel/atama/izin yönetemez.

### Veri minimizasyonu
- Personel DTO'sunda müşteri adı-soyadı dışında PII bulunmaz.
- Personel doğrudan `profiles`, `addresses`, `shipments`, `shipment_operations` sorgusuyla DTO sınırını aşamaz.
- Normal personel ödeme DTO'su veya dekont işlemi çağıramaz.
- Ödeme personeli genel finans, başka gönderi veya başka dekont bilgisi alamaz.

### Tutarlılık
- Eşzamanlı atama değişiklikleri revision/transaction kontrolüyle çakışmayı görünür kılar.
- Aynı idempotency anahtarı aynı sonucu döndürür; yinelenen operasyon üretmez.
- Atama geçmişi ve izin değişiklikleri audit edilebilir kalır.
- Müşteri ve Yönetici mevcut erişim/regresyon davranışları korunur.

## 8. Açık kararlar ve blokajlar

Bu RPC sözleşmesi aşağıdaki ticari/operasyon kararlarını çözmez:
- Tek aktif ana sorumlu mu, çoklu görevli mi?
- Personel AAL2 zorunlu mu?
- Normal personelin kesin tartım/aşama geçiş izinleri hangileri?
- Kabul edilen kg mi, ölçülen kg mi fiyatlandırılır; bonus eşiği hangisine bağlı?
- İade tam/kısmi mi; kargo bedeli ve vazgeçme karşılığı nedir?
- Personel ödeme yöntemini görmeli mi?
- Personel kendi yüklediği dekontu önizleyebilmeli mi?
- Sözleşme metni ve sürümü nedir?

Bu kararlar olmadan ilgili RPC'ler için nihai payload, constraint veya UI eylemi tamamlanmış sayılmaz.

## 9. Güvenli uygulama sırası

1. İzole test ortamında personel üyelik/izin/atama veri modelini uygula.
2. Yalnızca Yönetici AAL2 yönetim RPC'lerini test et.
3. Personel liste/detay RPC'lerini PII negatif testleriyle doğrula.
4. Ayrı `staff.html` ekranını salt RPC DTO'suna bağla.
5. Tartım ve aşama RPC'lerini iş kararları ve trigger uyumluluğu kapandıktan sonra ekle.
6. Ödeme proof-first akışını ayrı paket olarak tamamla.
7. Tüm RLS/GRANT/EXECUTE/Storage ve regresyon testleri geçmeden staging/Production yayını yapma.

## 10. Bu belgede yapılmayanlar

- SQL veya migration dosyası oluşturulmadı/çalıştırılmadı.
- Supabase şeması, veri, grant, RLS, RPC, trigger veya Storage policy değiştirilmedi.
- `staff.html` veya uygulama kodu oluşturulmadı/değiştirilmedi.
- Deploy, PR veya merge yapılmadı.
- Gerçek müşteri verisi kullanılmadı.

**Sonuç:** Personel arayüzünün güvenlik sınırı, kendi aktif atamalarını döndüren RPC + açık DTO allowlist'i + her çağrıda üyelik/izin/atama doğrulamasıdır. UI tek başına yetki mekanizması değildir.