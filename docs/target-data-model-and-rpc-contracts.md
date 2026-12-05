# ÇADIR OUTLET — Hedef Veri Modeli ve RPC Sözleşmeleri

> Durum: Teknik taslak. SQL migration veya uygulama kodu değildir. Canlı Supabase üzerinde değişiklik yapılmamıştır. Fonksiyon ve kolon adları öneridir; uygulama öncesi mevcut şema ve Supabase dokümantasyonuyla doğrulanmalıdır.

## 1. Tasarım sınırları

- Personel, hassas tablolara doğrudan geniş SELECT/UPDATE almaz.
- Personel ekranı dar RPC yanıtlarıyla beslenir.
- Müşteri için personelin görebileceği tek kimlik alanı `full_name` olur; telefon, e-posta ve açık adres dönmez.
- Ödeme yetkisi `payments.record` ayrı izindir; personel ataması bu izni kendiliğinden vermez.
- Yönetici işlemleri `business_admins` üyeliği ve AAL2 ile doğrulanır.
- Müşteri akışındaki mevcut dekont görüntüleme ve gönderi görüntüleme kuralları korunur.
- Her değişiklik, rol/izin/atama ve durum geçişini sunucu tarafında doğrular.
- İstemci tarafından gönderilen rol, izin, kullanıcı kimliği veya yönetici bayrağı yetki kanıtı sayılmaz.

## 2. Önerilen tablo sözleşmeleri

### 2.1 `staff_members`

Amaç: Auth kullanıcısının personel üyeliğini ve aktiflik durumunu tutmak.

| Alan | Önerilen tür | Kural |
|---|---|---|
| `id` | uuid | PK |
| `user_id` | uuid | auth.users FK, unique |
| `is_active` | boolean | default false veya yönetici aktivasyonu |
| `created_at` | timestamptz | sunucu zamanı |
| `created_by` | uuid | Yönetici kullanıcı kimliği |
| `updated_at` | timestamptz | sunucu zamanı |

Personel görünen adı gerekiyorsa müşteri profiline erişim açmak yerine personel kaydında ayrı bir ad alanı veya yönetici tarafından tutulan personel dizini değerlendirilir.

### 2.2 `staff_permissions`

Amaç: Personel izinlerini ayrı ve denetlenebilir biçimde vermek/geri almak.

| Alan | Önerilen tür | Kural |
|---|---|---|
| `id` | uuid | PK |
| `staff_id` | uuid | staff_members FK |
| `permission_code` | text | sabit izin listesi |
| `granted_by` | uuid | Yönetici |
| `granted_at` | timestamptz | sunucu zamanı |
| `revoked_by` | uuid nullable | geri alan Yönetici |
| `revoked_at` | timestamptz nullable | null ise aktif |

Aynı personel ve izin kodu için aynı anda tek aktif kayıt bulunması veritabanında garanti edilmelidir. İzin kodları serbest kullanıcı girdisi değildir.

### 2.3 `shipment_staff_assignments`

Amaç: Gönderi sorumluluğu ve atama geçmişi.

| Alan | Önerilen tür | Kural |
|---|---|---|
| `id` | uuid | PK |
| `shipment_id` | uuid | shipments FK |
| `staff_id` | uuid | staff_members FK |
| `assigned_by` | uuid | Yönetici |
| `assigned_at` | timestamptz | sunucu zamanı |
| `revoked_by` | uuid nullable | Yönetici |
| `revoked_at` | timestamptz nullable | null ise aktif |
| `assignment_note` | text nullable | kişisel veri içermemeli |

İlk sürüm varsayımı tek aktif ana sorumludur. Birden fazla eşzamanlı görevli gereksinimi çıkarsa kısıt ve görev kapsamı ayrıca tasarlanmalıdır. Eski atamalar silinmez.

### 2.4 `shipment_assessments`

Amaç: Talep edilen, kabul edilen ve reddedilen ürün/kilo miktarlarını izlenebilir biçimde kaydetmek.

Önerilen alanlar:
- `id`, `shipment_id`, `shipment_item_id`
- `requested_kg`, `accepted_kg`, `rejected_kg`
- `assessed_by`, `assessed_at`
- `assessment_note` (müşteriye gösterilecek metin ile iç not ayrılmalı)
- `created_at`

Kurallar:
- `accepted_kg >= 0`, `rejected_kg >= 0`.
- İş kuralı gereği `accepted_kg + rejected_kg = requested_kg) olmalı; yuvarlama ve ölçü hassasiyeti açıkça tanımlanmalı.
- Aynı ürün satırında yeni değerlendirme mevcut kaydı ezip geçmişi kaybettirmemeli; revizyon veya değerlendirme geçmişi tutulmalı.
- Mevcut `shipment_items` ve `shipment_operations.actual_items` hesaplamalarıyla çakışma analizi yapılmadan üretim modeline bağlanmamalı.

### 2.5 `shipment_return_requests`

Amaç: Reddedilen ürünler için müşterinin iade veya vazgeçme kararını kaydetmek.

Önerilen alanlar:
- `id`, `shipment_id`, `customer_user_id`
- `decision`: `return` veya `forfeit`
- `requested_kg` veya değerlendirme satırlarına bağlı miktar
- `status`: `requested`, `approved`, `preparing`, `shipped`, `completed`, `cancelled`
- `shipping_fee_amount` ve para birimi; yalnızca ücret politikası kararlaştırılırsa
- `created_at`, `updated_at`, işlem yapan kimlikler

Kısmi/tam iade, kargo ücreti tahsilatı ve vazgeçme mahsuplaşması karara bağlanmadan bu alanların kesin constraint ve hesaplama mantığı belirlenmemelidir.

### 2.6 `contract_acceptances`

Amaç: Müşterinin gönderi oluşturma öncesi kabul ettiği sözleşme sürümünü ispatlanabilir biçimde kaydetmek.

Önerilen alanlar:
- `id`, `user_id`, `shipment_id` veya başvuru referansı
- `contract_version`, `contract_hash`
- `accepted_at` (sunucu zamanı)
- `accepted_ip` yalnızca hukuki ve gizlilik değerlendirmesi sonrası; varsayılan kapsam dışı

Sözleşme metni henüz teslim edilmedi. Kabul kaydı yalnızca checkbox boolean'ı olarak tutulmamalı. Gönderi oluşturma RPC'si geçerli sürüm kabulü yoksa ödeme adımını başlatmamalıdır.

### 2.7 `shipment_payment_proofs`

Amaç: Dekont dosyası metadata'sı ve ödeme işlemini yapan kişileri kaydetmek.

Önerilen alanlar:
- `id`, `shipment_id`
- `storage_path`, `mime_type`, `file_size`, isteğe bağlı `sha256`
- `uploaded_by`, `uploaded_at` (sunucu zamanı)
- `marked_paid_by`, `marked_paid_at` (sunucu zamanı)
- `created_at`

Dekontu yükleyen kişi ile ödemeyi `paid` yapan kişi farklı olabilir. Aynı dekont kaydıyla birden fazla ödeme işaretleme girişimi idempotent olmalı; mevcut ödeme sonrası kilitler korunmalıdır. Müşterinin mevcut dekont okuma davranışı ayrıca korunmalıdır.

## 3. RPC sözleşmeleri

Aşağıdaki fonksiyonlar öneri adlarıdır. Her biri transaction sınırları, EXECUTE grant'leri, search_path, RLS etkileşimi ve hata mesajları uygulama öncesi ayrıca incelenmelidir.

### Yönetici RPC'leri — AAL2 zorunlu

| RPC | Girdi | Çıktı | Kontrol / etki |
|---|---|---|---|
| `admin_create_staff` | Auth kullanıcı referansı | personel ID | Çağıran business_admins + AAL2; aynı kullanıcıya mükerrer üyelik yok |
| `admin_set_staff_active` | staff_id, is_active | güncel durum | AAL2; pasifleştirme yeni personel çağrılarını anında kapatır |
| `admin_set_staff_permission` | staff_id, sabit permission_code, active | güncel izin | AAL2; yalnızca allowlist izin kodları |
| `admin_assign_shipment` | shipment_id, staff_id | assignment_id | AAL2; personel aktif olmalı; eski aktif atama transaction içinde revoke edilir |
| `admin_revoke_shipment_assignment` | assignment_id | revoke durumu | AAL2; geçmiş korunur |
| `admin_list_staff` | filtre/sayfalama | personel listesi | AAL2; yalnızca yönetici arayüzü için gereken personel alanları |
| `admin_list_assignments` | filtre/sayfalama | atama listesi | AAL2; gönderi/personel atama geçmişi |

### Personel RPC'leri — aktif üyelik + izin + atama

| RPC | Girdi | Çıktı | Kontrol / etki |
|---|---|---|---|
| `staff_list_my_tasks` | durum/sayfalama | dar görev DTO listesi | aktif personel; aktif atama; yalnızca izinli operasyon alanları |
| `staff_get_task_detail` | shipment_id | dar görev DTO | aktif üyelik + aktif atama; ID değiştirme ile kapsam aşımı yok |
| `staff_update_stage` | shipment_id, yeni aşama | güncel operasyon durumu | `shipments.update_stage` + atama + izinli geçiş |
| `staff_record_weighing` | shipment_id, tartım girdileri | hesaplanan sonuç | `weighing.record` + atama; mevcut hesaplama ve kilit kuralları |
| `staff_record_assessment` | shipment_id, ürün değerlendirmeleri | değerlendirme özeti | `assessment.record` + atama; miktar toplamı kontrolleri |
| `staff_process_return` | return_request_id, izinli aksiyon | güncel iade durumu | `returns.process` + gönderi ataması; ücret kuralı onaylı olmalı |

Personel RPC yanıtları müşteri `full_name` dışında telefon, e-posta, adres, banka bilgisi, ödeme referansı/notu veya genel audit JSON'u içermez.

### Ödeme RPC'leri — ayrı `payments.record` izni

| RPC | Girdi | Çıktı | Kontrol / etki |
|---|---|---|---|
| `staff_register_payment_proof` | shipment_id, storage_path, dosya metadata'sı | proof_id, uploaded_at | aktif personel + `payments.record` + aktif atama; path gönderiyle eşleşmeli; sunucu metadata'yı doğrular |
| `staff_mark_payment_paid` | shipment_id, proof_id | ödeme durumu, paid_at | aynı personel/aktif atama/izin; geçerli proof var; mevcut ödeme constraint ve trigger'ları korunur |

Ödeme iki adımda dosya yükleme + metadata kaydı + paid işaretleme olarak tasarlanabilir; ancak istemci tek akış sunar. Dosya yüklenip metadata RPC başarısız olursa sahipsiz dosya temizliği için telafi süreci gerekir. `paid` işaretleme ve proof ilişkilendirme mümkün olduğunca tek veritabanı transaction'ında yapılmalıdır.

### Müşteri RPC / mevcut gönderi oluşturma entegrasyonu

| RPC / akış | Girdi | Çıktı | Kontrol / etki |
|---|---|---|---|
| Mevcut gönderi oluşturma RPC'si | mevcut alanlar + contract version/hash veya kabul token'ı | gönderi referansı | Auth kullanıcı kendi kabulünü yapmış olmalı; geçerli sözleşme kabulü yoksa ödeme akışı başlatılmaz |
| `customer_choose_rejected_items` | shipment_id, decision, miktar | iade/vazgeçme talebi | yalnızca kendi gönderisi; reddedilmiş miktarı aşamaz; ücret kuralı uygulanır |
| Mevcut müşteri gönderi detay akışı | shipment_id | müşteri DTO'su | yalnızca sahip olduğu gönderi; anlaşılır gönderi kodu, onaylanan/reddedilen sekmeleri |

Mevcut `submit_photo_shipment` / `submit_catalog_shipment` fonksiyonları doğrudan değiştirilmeden önce istemci çağrı sözleşmesi ve tüm mevcut doğrulamalar incelenmelidir. Yeni sözleşme kabul kontrolü eski güvenlik kontrollerini zayıflatmamalıdır.

## 4. İnsan tarafından gözden geçirilmesi gereken DTO alanları

### Personel görev DTO'su
- Gönderi için insan tarafından okunabilir kod.
- Oluşturulma tarihi ve operasyon durumu.
- Müşteri `full_name`.
- Atanmış görev için gerekli ürün kategorisi, kilo ve fotoğraf referansları.
- İzinli aksiyonları belirten sunucu kaynaklı durum/kapasite.

Hariç tutulacaklar:
- Telefon, e-posta, adres, şehir/ilçe.
- Banka alıcısı, ödeme referansı ve ödeme notu.
- Dekont içeriği (ayrı açık karar olmadan).
- Genel audit kayıtları ve ham JSON.

### Yönetici DTO'su
Yönetici mevcut AAL2 kapsamındaki ayrıntılı verileri görmeye devam eder. Yeni alanlar mevcut `admin.html` sözleşmesine geriye uyumlu biçimde eklenmeli; müşteri ve personel DTO'larıyla karıştırılmamalıdır.

## 5. İşlem bütünlüğü ve hata sözleşmesi

- Yetkisiz çağrılar güvenli ve tutarlı hata döndürür; başka gönderi varlığını açığa çıkaran ayrıntı verilmez.
- Yetki/atama kontrolü ile yazma işlemi aynı transaction içinde yapılır.
- Durum geçişleri açık allowlist üzerinden doğrulanır.
- Aynı RPC tekrarlandığında mükerrer ödeme, mükerrer iade veya mükerrer değerlendirme oluşmaz.
- Tarih alanları istemciden alınmaz; sunucu zamanı kullanılır.
- Storage dosyası metadata kaydı olmadan ödeme kanıtı sayılmaz.
- Silme yerine revoke/iptal ve audit izi tercih edilir.
- Hata yanıtlarında SQL hata ayrıntısı, tablo/kolon isimleri veya kişisel veri sızdırılmaz.

## 6. Uygulamadan önce kapatılacak kararlar

1. Atama modeli: Yönetici ataması onayı.
2. Operasyon izinleri: hangi personelde hangi izin kodları olacak?
3. Tartım ve kabul/red kararı aynı kişide birleşebilir mi?
4. İade: kısmi/tam kapsam, kargo bedeli ve vazgeçme mahsuplaşması.
5. Sözleşme: tam metin, sürüm ve yürürlük tarihi.
6. Dekont: ödeme personeli kendi yüklediği dosyayı sonradan görebilecek mi?
7. Personel MFA: AAL2 zorunlu mu?
8. İnsan tarafından okunabilir gönderi kodunun biçimi ve mevcut kayıtlar için geriye dönük üretimi.

Bu kararlar verilmeden tablo constraint'leri, ödeme geçişi veya müşteri iade tutarları kesinleştirilmemelidir.

## 7. Sonraki doğrulama adımı

Bu taslak, güncel Supabase şeması ve resmi Supabase dokümantasyonuyla yeniden karşılaştırılmalı; özellikle SECURITY DEFINER fonksiyonları, search_path, EXECUTE grant'leri, Storage policy kapsamı, RLS ve transaction davranışı doğrulanmalıdır. Ardından migration planı ve test matrisi hazırlanabilir. Hiçbir canlı değişiklik kullanıcıdan ayrı açık onay almadan yapılmaz.
