# ÇADIR OUTLET — Gerçek Supabase Erişim Matrisi ve RPC Güvenlik Sınıflandırması

> İnceleme tarihi: 5 Aralık 2026  
> Proje: `eircjxzqaphmenssvqwt`  
> Dal: `feature/customer-requested-updates`  
> Kaynak: Projeye bağlı Supabase üzerinde salt okunur katalog sorguları.  
> **Değişiklik yapılmadı:** Bu incelemede tablo, veri, grant, RLS, fonksiyon, Storage veya uygulama kodu değiştirilmedi.

## 1. Mevcut şema fotoğrafı

Mevcut `public` şemasında 17 tablo bulundu. Sorgulanan tabloların tamamında RLS etkin:

`addresses`, `app_content`, `bank_recipients`, `business_admins`, `business_settings`, `clothing_categories`, `payment_methods`, `profiles`, `settings_audit`, `shipment_archive`, `shipment_bank_recipients`, `shipment_items`, `shipment_operations`, `shipment_photos`, `shipment_requests`, `shipments`, `star_memberships`.

Yeni tasarım için henüz mevcut olmayan yapılar:
- `staff_members`
- `staff_permissions`
- `shipment_staff_assignments`
- ürün değerlendirme/kabul-red kayıtları
- iade/vazgeçme talepleri
- sözleşme kabul kayıtları
- ödeme kanıtı metadata kayıtları

## 2. Mevcut doğrudan tablo grant'leri ve etkileri

| Tablo | anon | authenticated | Tasarım sonucu |
|---|---|---|---|
| `profiles` | — | SELECT, INSERT, UPDATE | Personel için doğrudan SELECT açılmamalı; aynı satırda `full_name` ve `phone` var |
| `addresses` | — | SELECT, INSERT, UPDATE | Personel erişimi verilmemeli; açık adres alanları içeriyor |
| `shipments` | — | SELECT | Personel doğrudan sorgulamamalı |
| `shipment_operations` | — | SELECT, INSERT, UPDATE | Ödeme referansı/notu ve finansal alanlar içeriyor; personel doğrudan kullanmamalı |
| `shipment_items` | — | SELECT | Dar görev DTO'su tercih edilmeli |
| `shipment_photos` | — | SELECT | Atama ve gönderi sahipliği kontrolüyle dar erişim |
| `shipment_bank_recipients` | — | SELECT | IBAN ve hesap sahibi içerir; personel erişimi yok |
| `settings_audit` | — | SELECT | JSON eski/yeni değerleri hassas veri içerebilir; sadece Yönetici |
| `business_admins` | — | SELECT | Personel bu tabloya eklenmemeli |
| `shipment_archive` | — | SELECT, INSERT, DELETE | RLS ile Yönetici AAL2 sınırında |
| `payment_methods` | SELECT | SELECT, INSERT, UPDATE | Müşteriye açık ödeme yöntemi kataloğu; yönetim değişiklikleri AAL2 |
| `bank_recipients` | — | SELECT, INSERT, UPDATE | Sahip ve Yönetici AAL2 kapsamı |
| `clothing_categories` | SELECT | SELECT, INSERT, UPDATE | Kategori kataloğu; yazma Yönetici AAL2 |
| `business_settings` | SELECT | SELECT, UPDATE | Okuma herkese açık; güncelleme Yönetici AAL2 |
| `app_content` | SELECT | SELECT, UPDATE | Okuma herkese açık; güncelleme Yönetici AAL2 |
| `star_memberships` | — | SELECT, INSERT, UPDATE | Müşteri sahipliği ve Yönetici AAL2 |

Tablo grant'leri tek başına veri erişimini belirlemez; RLS de uygulanır. Bununla birlikte, personel için geniş tablo grant'leri eklemek yerine dar RPC yüzeyi tasarlanmalıdır.

## 3. Mevcut RLS politika grupları

### Müşteri sahipliği
- `profiles`: kendi satırı; Yönetici AAL2 için birleşik okuma.
- `addresses`: yalnızca kendi adres satırı.
- `shipments`: kendi gönderisi; Yönetici AAL2 birleşik okuma.
- `shipment_items`, `shipment_photos`, `shipment_bank_recipients`: gönderi sahibine veya Yönetici AAL2'ye göre okuma.
- `shipment_operations`: gönderi sahibine veya Yönetici AAL2'ye göre okuma.
- `star_memberships`: kendi kaydı veya Yönetici AAL2.

### Yönetici AAL2
- `business_admins` üyeliği ve JWT `aal2` kontrolü; ayar, kategori, ödeme yöntemi, arşiv, audit ve operasyon yazma/okuma politikalarında kullanılıyor.
- Bu yapı personel üyeliği için yeniden kullanılmamalı; personel ayrı tabloda tutulmalı.

### Genel/katalog okuması
- `app_content`, `business_settings`, `clothing_categories`, `payment_methods` için anon/authenticated okuma politikaları mevcut.
- Bu katalog okuma hakları personelin hassas müşteri verilerine erişim hakkı anlamına gelmez.

## 4. Hassas veri sınırları

| Veri | Mevcut konum | Personel hedefi |
|---|---|---|
| Müşteri ad-soyad | `profiles.full_name` | Dar görev DTO'sunda göster |
| Telefon | `profiles.phone` | Gizli |
| Açık adres/ilçe/şehir | `addresses` | Gizli |
| Banka alıcısı/IBAN | `shipment_bank_recipients` | Gizli |
| Ödeme yöntemi | `shipments.payment_method`, `payment_label` | Personel DTO'sunda varsayılan gizli |
| Ödeme durumu/tutar | `shipment_operations` | Sadece iş akışının gerektirdiği sınırlı alan |
| Ödeme referansı/notu | `shipment_operations.payment_reference/payment_note` | Gizli |
| Audit eski/yeni JSON | `settings_audit.old_values/new_values` | Gizli |
| Dekont dosyası | `payment-receipts` Storage | Personel okuması varsayılan kapalı |

**Önemli:** `profiles` üzerinde RLS, satır düzeyinde erişim sağlar; `full_name` ve `phone` sütunlarını aynı SELECT grant'i içinden birbirinden ayırmaz. Personel doğrudan bu tabloyu sorgulamamalıdır.

## 5. Storage envanteri

İki bucket mevcut ve ikisi de private:

| Bucket | Boyut sınırı | MIME türleri | Mevcut erişim |
|---|---:|---|---|
| `garment-photos` | 1 MiB | JPEG, WebP | Müşteri kendi yüklediği/ilişkili fotoğrafları; Yönetici AAL2 kayıtlı fotoğrafları okuyabilir |
| `payment-receipts` | 2 MiB | PDF, JPEG, PNG | Yönetici AAL2 okur/yükler; müşteri kendi gönderisinin ödemesi `paid` olduktan sonra okur |

Dekont Storage politikaları:
- `receipt_admin_read`: Yönetici AAL2.
- `receipt_admin_upload`: Yönetici AAL2, path biçimi `<shipment_id>/receipt`, ödeme `paid` koşulu.
- `receipt_customer_read`: müşteri kendi gönderisi + ödeme `paid`.
- Personel için mevcut bir Storage politikası yok.

### Yeni ödeme akışı için sonuç
Mevcut Yönetici yükleme politikası, ödemenin zaten `paid` olmasını şart koşuyor. Yeni hedefte dekontun yüklenmesi `paid` işaretlemesinden önce gerçekleşmeli. Bu nedenle mevcut Yönetici yükleme politikasını değiştirmek gerekebilir; fakat bunu canlıda değiştirmeden önce yeni akışın dosya yükleme/metadata/ödeme transaction tasarımı tamamlanmalıdır. Müşteri dekont okuma politikası korunmalıdır.

Personel dekont yükleme yetkisi eklenecekse yalnızca:
- aktif personel üyeliği,
- `payments.record` izni,
- ilgili gönderide aktif atama,
- gönderiyle eşleşen sabit Storage path'i,
- izinli MIME/boyut sınırı
kontrolleri sağlanmalı. Personel SELECT/indirme yetkisi ayrıca onaylanmadıkça eklenmemeli.

## 6. Mevcut fonksiyonların güvenlik sınıflandırması

### Yönetici/servis tarafından çağrılması beklenen SECURITY DEFINER fonksiyonları
- `admin_photo_storage_usage`: authenticated EXECUTE mevcut; fonksiyon içi Yönetici AAL2/üyelik kontrolü test edilmeli ve korunmalı.
- `submit_catalog_shipment`, `submit_catalog_shipment_once`, `submit_photo_shipment`: gönderi oluşturma akışının güvenlik sınırı. `auth.uid()`, sahiplik, payload doğrulaması ve idempotency korunmalı.
- `capture_bank_recipient`, `audit_business_settings`, `audit_payment_insert`, `audit_shipment_operation`, `audit_star_membership`, `capture_legacy_items`, `guard_operation_cancelled`, `guard_shipment_cancellation`, `record_photo_cleanup`, `sync_legacy_category_prices`: trigger/özel iç işlevler; doğrudan istemci RPC yüzeyine açılmamalı.

### SECURITY INVOKER / trigger hesaplama ve doğrulama
- `calculate_shipment_weighing`: authenticated EXECUTE mevcut; tartım hesaplaması ve Yönetici yetki kontrolü ayrıştırılmadan personel akışına bağlanmamalı.
- `enforce_catalog_weighing`, `guard_paid_shipment`, `set_shipment_paid_at`, `guard_payment_reference`, `guard_operation_cancelled`: trigger/iş kuralı korumaları olarak kalmalı; personel yeni yazma yolları bunları atlamamalı.
- `apply_shipment_settings`, `check_maintenance`, `validate_categories`, `validate_payment_method`: PUBLIC/anon/authenticated EXECUTE ACL görüldü; içerikleri ve döndürdükleri veri ayrı incelemeden sonra sınıflandırılmalı. İsimlerinden hareketle zararsız oldukları varsayılmamalı.
- `abandoned_photo_candidates`, `photo_retention_candidates`, `record_photo_cleanup`: servis/temizlik amaçlı; istemci çağrı yüzeyine açılmamalı.

Bu liste katalogdaki fonksiyon güvenlik bayrağı ve EXECUTE ACL görünümüne dayanır; fonksiyon gövdelerinin tam güvenlik denetimi değildir. Özellikle SECURITY DEFINER fonksiyonlarının gövdeleri ayrıca okunmalı.

## 7. Yeni personel modeli için hedef erişim matrisi

| Kaynak | Müşteri | Normal personel | Ödeme yetkili personel | Yönetici |
|---|---|---|---|---|
| `profiles` | Kendi satırı | Doğrudan yok | Doğrudan yok | AAL2 |
| `addresses` | Kendi satırı | Yok | Yok | AAL2 |
| `shipments` | Kendi gönderileri | Doğrudan yok | Doğrudan yok | AAL2 |
| `shipment_operations` | Kendi gönderisi için mevcut akış | Doğrudan yok | Doğrudan yok | AAL2 |
| `shipment_items` | Kendi gönderisi | Dar RPC DTO | Dar RPC DTO | AAL2 |
| `shipment_photos` | Kendi gönderisi | Atanmış iş için dar fotoğraf referansı | Aynı | AAL2 |
| `shipment_bank_recipients` | Kendi gönderisi | Yok | Yok | AAL2 |
| `settings_audit` | Yok | Yok | Yok | AAL2 |
| `payment-receipts` | Kendi gönderisi paid ise mevcut okuma | Yok | Yükleme; okuma ayrı karar | AAL2 |
| Yeni personel tabloları | Yok | Yalnızca kendi görev/izin kapsamı | Kendi görev + ödeme izni | AAL2 yönetim |

Bu hedef matris, yeni RLS/grant/RPC tasarımıdır; henüz uygulanmamıştır.

## 8. Tespit edilen entegrasyon riskleri

1. **Dekont yükleme sırası:** Mevcut Storage insert politikası ödeme `paid` olduktan sonra upload'a izin veriyor. Yeni akışta upload önce gelmeli. Tasarım değişikliği şart.
2. **Ödeme durumunun tek transaction'da işaretlenmesi:** Storage upload ile PostgreSQL transaction atomik değildir. Önce upload, sonra DB proof metadata ve paid işlemi için telafi/temizlik/idempotency gerekir.
3. **Tartım trigger'ı:** Mevcut hesaplama fonksiyonu ve trigger zinciri Yönetici/AAL2 varsayımı taşıyor; personel tartım RPC'si bu zincirle uyumlu tasarlanmadan açılamaz.
4. **Profil sütunları:** Personel doğrudan `profiles` SELECT alırsa `phone` da açılabilir; dar RPC/DTO şart.
5. **Operasyon tablosu:** Ödeme referansı/notu ve finansal alanlar aynı tabloda. Personel doğrudan SELECT/UPDATE alamaz.
6. **Public RPC ACL:** Bazı invoker doğrulama/katalog fonksiyonları PUBLIC EXECUTE almış. Tam gövde denetimi olmadan ACL değiştirilmemeli; önce çağrı yerleri ve anonim kullanım ihtiyacı doğrulanmalı.
7. **Mevcut müşteri akışı:** Yeni sözleşme kabulü ve dekont kanıtı eklenirken mevcut gönderi oluşturma, müşteri dekont okuma ve Yönetici AAL2 erişimi regresyon testleriyle korunmalı.

## 9. Sonraki adım

Bir sonraki inceleme, yukarıda işaretlenen PUBLIC EXECUTE fonksiyonları ile SECURITY DEFINER RPC'lerinin kaynak gövdelerini ve trigger bağlantılarını tek tek okumak olmalı. Ardından yeni personel RPC'lerinin hangi fonksiyonları çağırabileceği ve hangi mevcut fonksiyonlara dokunulmaması gerektiği kesinleştirilir.

**Bu belge salt okunur katalog incelemesine dayanır. Canlı projede hiçbir değişiklik yapılmadı.**
