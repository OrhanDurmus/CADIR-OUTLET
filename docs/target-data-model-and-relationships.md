# ÇADIR OUTLET — Hedef Veri Modeli ve İlişki Tasarımı

> Tarih: 5 Aralık 2026  
> Hedef dal: `feature/customer-requested-updates`  
> Tür: Mimari tasarım belgesi; migration veya uygulanmış şema değildir.

## 1. Tasarım ilkeleri

1. Mevcut müşteri/gönderi tabloları korunur; yeni ihtiyaçlar kontrollü ilişkili tablolarla eklenir.
2. Personel yetkisi kullanıcı rolünden ibaret değildir: aktif üyelik, işlem izni ve gönderi ataması birlikte kontrol edilir.
3. Ödeme yetkisi ayrı ve dar bir izin alanıdır.
4. Personel API yanıtlarında yalnızca gerekli müşteri adı-soyadı ve operasyon verisi bulunur. Telefon, e-posta, açık adres, IBAN, ödeme referansı/notu ve audit JSON varsayılan olarak dönmez.
5. Kilo/tutar hesaplaması istemcide güvenilir kabul edilmez; sunucu hesaplar.
6. Dekont dosyası private Storage'da, dosya metadata'sı ilişkisel tabloda tutulur.
7. Her hassas durum geçişi aktör ve sunucu zamanı ile denetlenebilir olmalıdır.
8. Bu tasarım mevcut canlı şemaya uygulanmış değildir. İsimler ve kolonlar hedef öneridir.

## 2. İlişki haritası

```mermaid
erDiagram
  profiles ||--o| staff_memberships : "user_id"
  staff_memberships ||--o{ staff_permission_grants : "membership_id"
  staff_memberships ||--o{ shipment_assignments : "staff_membership_id"
  shipments ||--o{ shipment_assignments : "shipment_id"
  shipments ||--o{ shipment_weighing_lines : "shipment_id"
  shipments ||--o| rejected_goods_decisions : "shipment_id"
  shipments ||--o{ rejected_goods_returns : "shipment_id"
  shipments ||--o{ shipment_contract_acceptances : "shipment_id"
  shipments ||--o{ payment_proofs : "shipment_id"
  staff_memberships ||--o{ payment_proofs : "uploaded_by_membership_id"
  staff_memberships ||--o{ shipment_payment_events : "actor_membership_id"
  payment_proofs ||--o{ shipment_payment_events : "proof_id"
```

Not: `profiles` ve `shipments` mevcut tablolardır. Diğer tablolar hedef tasarım önerisidir. İlişki diyagramı kavramsaldır; gerçek FK ve silme davranışları migration öncesi doğrulanmalıdır.

## 3. Önerilen tablolar

### 3.1 `staff_memberships` — Personel üyeliği

Amaç: Bir auth kullanıcısının işletme personeli olarak aktif/pasif durumunu yönetmek.

| Alan | Önerilen tür | Açıklama |
|---|---|---|
| `id` | uuid PK | Üyelik kimliği |
| `user_id` | uuid FK → auth.users | Personel hesabı |
| `status` | text/enum | `active`, `suspended`, `revoked` |
| `created_at` | timestamptz | Sunucu zamanı |
| `created_by` | uuid | Oluşturan Yönetici |
| `updated_at` | timestamptz | Son değişiklik |
| `revoked_at` | timestamptz nullable | İptal zamanı |
| `revoked_by` | uuid nullable | İptal eden Yönetici |

Kısıtlar:
- Aynı kullanıcı için aynı işletmede tek etkin üyelik.
- Personel kaydı müşteri profiline telefon/e-posta kopyalamaz.
- Yönetici üyelik değişikliği audit edilir.
- Üyelik iptali mevcut atamaları da etkisiz kılar; geçmiş kayıtlar silinmez.

### 3.2 `staff_permission_grants` — Personel izinleri

Amaç: Üyeye dar ve ayrı ayrı geri alınabilir işlem izinleri vermek.

| Alan | Önerilen tür | Açıklama |
|---|---|---|
| `id` | uuid PK | İzin kaydı |
| `membership_id` | uuid FK | Personel üyeliği |
| `permission_key` | text | Sabit izin anahtarı |
| `granted_at` | timestamptz | Verilme zamanı |
| `granted_by` | uuid | Veren Yönetici |
| `revoked_at` | timestamptz nullable | Geri alma zamanı |
| `revoked_by` | uuid nullable | Geri alan Yönetici |

Başlangıç izin anahtarı önerileri:
- `shipment.view_assigned`
- `shipment.weigh`
- `shipment.accept_reject`
- `shipment.stage_update`
- `returns.process_assigned`
- `payments.record`

Kurallar:
- `payments.record` diğer izinlerden ayrı verilir.
- İzinler serbest metin olarak istemciden kabul edilmez; sunucuda allowlist ile doğrulanır.
- Aynı üyeye aynı anda aynı iznin birden fazla aktif kaydı engellenir.
- Yönetici AAL2 olmadan izin veremez/geri alamaz.
- Hiçbir izin doğrudan hassas tabloya genel SELECT/UPDATE anlamına gelmez.

### 3.3 `shipment_assignments` — Gönderi atamaları

Amaç: Personelin yalnızca kendisine atanmış gönderide işlem yapmasını sağlamak.

| Alan | Önerilen tür | Açıklama |
|---|---|---|
| `id` | uuid PK | Atama |
| `shipment_id` | uuid FK → shipments | Gönderi |
| `staff_membership_id` | uuid FK | Atanan personel |
| `status` | text/enum | `active`, `completed`, `revoked` |
| `assigned_at` | timestamptz | Atama zamanı |
| `assigned_by` | uuid | Atayan Yönetici |
| `ended_at` | timestamptz nullable | Bitiş zamanı |
| `ended_by` | uuid nullable | Atamayı bitiren |

Kurallar:
- Varsayılan öneri tek gönderi için tek aktif sorumlu personel; çoklu atama ihtiyacı doğrulanırsa genişletilir.
- Yönetici atamayı değiştirebilir.
- İzin kontrolü ve aktif atama her RPC çağrısında yeniden yapılır.
- Atama ID'sini bilmek yetki sağlamaz.
- Personel atama geçmişini değiştiremez veya silemez.

### 3.4 `shipment_weighing_lines` — Kategori bazında tartım ve kabul/red

Amaç: İstenen, ölçülen, kabul edilen ve reddedilen kiloları kategori bazında izlemek.

| Alan | Önerilen tür | Açıklama |
|---|---|---|
| `id` | uuid PK | Tartım satırı |
| `shipment_id` | uuid FK | Gönderi |
| `category_code` | text | Mevcut kategori kodu |
| `requested_kg` | numeric(10,2) | Müşterinin bildirdiği kilo |
| `measured_kg` | numeric(10,2) | Tartılan toplam kilo |
| `accepted_kg` | numeric(10,2) | Kabul edilen kilo |
| `rejected_kg` | numeric(10,2) | Reddedilen kilo |
| `unit_price_snapshot` | numeric(12,2) | İşlem anındaki birim fiyat |
| `accepted_amount` | numeric(12,2) | Sunucu hesaplı kabul tutarı |
| `recorded_by` | uuid | İşlemi yapan personel |
| `recorded_at` | timestamptz | Sunucu zamanı |
| `revision` | integer | Eşzamanlı güncelleme kontrolü |

Doğrulamalar:
- `accepted_kg >= 0`, `rejected_kg >= 0).
- `accepted_kg + rejected_kg = measured_kg).
- `measured_kg` ve parasal değerler sunucuda hesaplanır.
- Satırın kategori kodu gönderide geçerli kategori olmalıdır.
- Ödenmiş gönderide finansal tartım satırı değiştirilemez; düzeltme gerekiyorsa ayrı iade/ters kayıt süreci tasarlanmalıdır.
- Mevcut `shipment_operations.actual_items`, `actual_kg` ve `approved_amount` alanlarıyla geçiş/uyumluluk stratejisi ayrıca yazılmalıdır; iki ayrı doğruluk kaynağı yaratılmamalıdır.

### 3.5 `rejected_goods_decisions` — Müşteri tercih kaydı

Amaç: Müşterinin reddedilen ürünler için iade veya bırakma kararını saklamak.

| Alan | Önerilen tür | Açıklama |
|---|---|---|
| `id` | uuid PK | Karar |
| `shipment_id` | uuid FK | Gönderi |
| `user_id` | uuid FK → auth.users | Kararı veren müşteri |
| `decision` | text/enum | `return`, `forfeit` |
| `decision_status` | text/enum | `submitted`, `locked`, `cancelled` |
| `decided_at` | timestamptz | Sunucu zamanı |
| `updated_at` | timestamptz | Son değişiklik |

Kurallar:
- Müşteri yalnızca kendi gönderisi için karar verebilir.
- Karar, gönderide reddedilen kilo oluşmadan verilemez.
- Karar değişikliğinin hangi aşamaya kadar mümkün olduğu ürün kararıdır; varsayılmamalı.
- Kısmi iade gerekiyorsa karar tablosuna kilo alanı eklemek yerine aşağıdaki iade satırlarıyla açık ilişki kurulmalıdır.

### 3.6 `rejected_goods_returns` — İade süreci

Amaç: İade talebini operasyonel durumlarıyla takip etmek.

| Alan | Önerilen tür | Açıklama |
|---|---|---|
| `id` | uuid PK | İade kaydı |
| `shipment_id` | uuid FK | Kaynak gönderi |
| `status` | text/enum | `requested`, `awaiting_fee`, `ready_to_ship`, `shipped`, `delivered`, `cancelled` |
| `return_kg` | numeric(10,2) | İade edilecek kilo |
| `shipping_fee_amount` | numeric(12,2) nullable | Onaylanmış kargo bedeli |
| `shipping_fee_status` | text/enum | `unknown`, `unpaid`, `paid`, `waived` |
| `tracking_number` | text nullable | Kargo takip |
| `created_at` | timestamptz | Oluşturulma |
| `processed_by` | uuid nullable | İşleyen personel |
| `processed_at` | timestamptz nullable | İşlem zamanı |

Kurallar:
- Kargo bedeli belirlenmeden tahsil edilmiş gibi gösterilemez.
- `return_kg`, reddedilen toplam kiloyu aşamaz.
- Kısmi iade kararı ürün sahibi tarafından netleştirilmeden kısmi kilo seçimi varsayılmaz.
- Her durum geçişi audit edilir.

### 3.7 `shipment_contract_acceptances` — Sözleşme kabulü

Amaç: Gönderi oluşturma anındaki sözleşme kabulünün kanıtını saklamak.

| Alan | Önerilen tür | Açıklama |
|---|---|---|
| `id` | uuid PK | Kabul kaydı |
| `shipment_id` | uuid FK | Gönderi |
| `user_id` | uuid FK → auth.users | Kabul eden müşteri |
| `contract_version` | text | Sözleşme sürümü |
| `contract_hash` | text | Kabul edilen metnin hash'i |
| `accepted_at` | timestamptz | Sunucu zamanı |
| `acceptance_source` | text | Uygulama akışının kaynağı |

Kurallar:
- Sözleşme metni ve sürümü sunucu tarafında belirlenir; istemcinin gönderdiği hash tek başına güvenilir değildir.
- Kabul kaydı gönderi oluşturma transaction'ıyla tutarlı olmalıdır.
- Aynı gönderi için birden fazla aktif kabul kaydı gerekip gerekmediği sürüm yenileme kuralına bağlıdır.
- Metin değişirse yeni sürüm/hash oluşur; eski kabul kayıtları silinmez.
- Gerçek sözleşme metni müşteri tarafından sağlanmadan içerik üretilmez.

### 3.8 `payment_proofs` — Dekont metadata'sı

Amaç: Private Storage dosyası ile gönderi, yükleyen ve ödeme kaydı arasındaki bağı kurmak.

| Alan | Önerilen tür | Açıklama |
|---|---|---|
| `id` | uuid PK | Kanıt kaydı |
| `shipment_id` | uuid FK | Gönderi |
| `bucket_id` | text | Sabit private bucket |
| `object_path` | text unique | Storage object yolu |
| `mime_type` | text | İzinli MIME |
| `file_size_bytes` | bigint | Boyut |
| `uploaded_by_membership_id` | uuid FK | Yükleyen personel |
| `uploaded_at` | timestamptz | Sunucu zamanı |
| `status` | text/enum | `uploaded`, `linked`, `superseded`, `deleted` |

Kurallar:
- Personel yalnızca `payments.record` + aktif atama ile yükleyebilir.
- Storage path'i sunucu tarafından üretilir; kullanıcı başka gönderi path'ine yazamaz.
- Private bucket, kısa ömürlü imzalı erişim ve sahiplik kontrolü kullanılır.
- Personelin dekontu görüntüleme/indirme hakkı varsayılan değildir.
- Storage ve DB transaction atomik olmadığı için geçici yükleme durumu, idempotency ve orphan temizliği tasarlanır.
- Dosyanın kendisi DB'ye byte olarak yazılmaz.

### 3.9 `shipment_payment_events` — Ödeme eylem geçmişi

Amaç: Dekontu yükleyen kişi ile ödeme durumunu işaretleyen kişiyi ayrı izlemek.

| Alan | Önerilen tür | Açıklama |
|---|---|---|
| `id` | uuid PK | Ödeme olayı |
| `shipment_id` | uuid FK | Gönderi |
| `proof_id` | uuid FK → payment_proofs | Kullanılan kanıt |
| `event_type` | text/enum | `proof_linked`, `marked_paid` |
| `actor_membership_id` | uuid FK | İşlemi yapan personel |
| `created_at` | timestamptz | Sunucu zamanı |
| `idempotency_key` | uuid | Tekrarlı çağrı koruması |

Kurallar:
- `marked_paid` olayı yalnızca geçerli proof kaydı varken oluşturulur.
- Ödeme durumu geçişi ile olay kaydı aynı DB transaction'ında olmalıdır.
- `paid_at` mevcut trigger tarafından yönetilmeye devam eder.
- Ödeme tutarı ve referans/not alanları personel DTO'suna dahil edilmez.
- Proof yükleyen kişi ile ödeme işaretleyen kişi aynı veya farklı olabilir; ikisi de kendi olayında kayıtlıdır.

## 4. Mevcut tablolarla entegrasyon

| Mevcut tablo | Kullanım | Dikkat |
|---|---|---|
| `profiles` | Müşteri adı-soyadı kaynağı | Personel için doğrudan SELECT açılmamalı; telefon aynı tabloda |
| `shipments` | Gönderinin ana kaydı, ödeme yöntemi snapshot'ı | Personel DTO'sunda yalnızca gerekli alanlar |
| `shipment_operations` | Mevcut aşama, ödeme ve tartım özeti | Yeni tartım tablosuyla tek doğruluk kaynağı kararı verilmeli |
| `shipment_items` | İstenen kategori ve kilo satırları | Tartım satırlarıyla kategori ilişkisi korunmalı |
| `shipment_photos` | Kıyafet fotoğraf metadata'sı | Mevcut Storage sahiplik kuralları korunmalı |
| `shipment_requests` | Gönderi oluşturma idempotency | Yeni sözleşme kontrolü bu akışa entegre edilmeli |
| `settings_audit` | Yönetim/finansal audit | Personel doğrudan okuyamaz |
| `shipment_bank_recipients` | Banka alıcısı snapshot'ı | Personel DTO'suna dahil edilmez |

## 5. Kritik RPC sözleşmeleri (hedef)

Aşağıdaki isimler örnektir; henüz oluşturulmuş fonksiyonlar değildir.

### Yönetici
- `admin_create_staff(user_id)`
- `admin_set_staff_status(membership_id, status)`
- `admin_grant_staff_permission(membership_id, permission_key)`
- `admin_revoke_staff_permission(membership_id, permission_key)`
- `admin_assign_shipment(shipment_id, membership_id)`
- `admin_revoke_shipment_assignment(assignment_id)`

Her çağrı: Yönetici üyeliği + AAL2 + audit.

### Personel
- `staff_get_assigned_shipments()`
- `staff_get_shipment_detail(shipment_id)`
- `staff_record_weighing(shipment_id, category_lines, expected_revision)`
- `staff_update_shipment_stage(shipment_id, target_stage, expected_revision)`
- `staff_process_return(return_id, target_status, expected_revision)`

Her çağrı: aktif personel üyeliği + ilgili izin + aktif atama + geçerli durum geçişi. Yanıtlar allowlist DTO alanlarıdır.

### Ödeme
- `staff_register_payment_proof(shipment_id, upload_token_or_path, idempotency_key)`
- `staff_mark_shipment_paid(shipment_id, proof_id, idempotency_key)`

Her çağrı: `payments.record` + aktif atama + proof sahipliği/bağı + ödeme durumu doğrulaması. İki adım arasında başarısızlık olursa tutarlı telafi durumu bulunur.

### Müşteri
- `submit_photo_shipment` mevcut fonksiyonunun sözleşme kabulüyle genişletilmiş hedef sürümü.
- `customer_set_rejected_goods_decision(shipment_id, decision)`
- `customer_get_shipment_detail(shipment_id)`

Her çağrı: `auth.uid()` sahiplik doğrulaması. Müşteri DTO'su kendi verisiyle sınırlıdır.

## 6. Veri erişim katmanı

Önerilen sınırlar:
- Personel istemcisi hassas tabloları doğrudan sorgulamaz.
- Personel listesi ve detayları güvenli RPC üzerinden, açıkça tanımlanmış DTO ile döner.
- DTO müşteri `full_name` alanını kontrollü şekilde sunabilir; `phone`, e-posta ve açık adres içermez.
- Ödeme personeli DTO'su da müşteri PII kapsamını genişletmez.
- Dekont dosyası için doğrudan bucket listeleme veya genel okuma verilmez.
- Yönetici arayüzü AAL2 gerektirir; personel için oturum güvence seviyesi ayrıca ürün kararıdır.
- Tüm hassas RPC'lerde `search_path` sabitlenir, nesneler schema-qualified kullanılır, EXECUTE yetkisi daraltılır.
- SECURITY DEFINER yalnızca gerekçeli olarak; fonksiyon sahibi, RLS bypass etkisi ve iç çağrılar ayrıca gözden geçirilir.

## 7. Geçiş ve veri tutarlılığı

1. Mevcut gönderi ve operasyon kayıtları silinmez veya yeniden yazılmaz.
2. Yeni personel/atama tabloları eklendiğinde eski gönderiler otomatik olarak personele açılmaz.
3. Yeni tartım modeli ile eski `actual_items` alanı için tek doğruluk kaynağı ve geri uyumluluk stratejisi seçilmeden çift yazım yapılmaz.
4. Yeni dekont akışı, mevcut Storage policy'nin `payment_status='paid'` şartını kontrollü olarak değiştirmeyi gerektirir; bu belge policy değiştirmez.
5. Müşterinin mevcut dekont okuma koşulu paid sonrası korunur.
6. Her yeni FK, unique constraint, check constraint, index, RLS ve Storage policy ayrıca migration tasarımında ele alınır.
7. Eski gönderiler için sözleşme kabulü geriye dönük uydurulmaz; yalnızca yeni akış için zorunlu tutulur.

## 8. Migration öncesi engeller

- [ ] Personel atama stratejisi kesinleştirildi.
- [ ] İzin anahtarları ve rol kapsamı onaylandı.
- [ ] Tek/çoklu aktif atama kuralı onaylandı.
- [ ] Mevcut `shipment_operations.actual_items` ile yeni tartım satırlarının tek doğruluk kaynağı kararı verildi.
- [ ] Kısmi iade ve iade kargo ücretinin iş kuralı kesinleşti.
- [ ] Dekontu yükleyen personelin dosyayı görüp göremeyeceği kararlaştırıldı.
- [ ] Ödeme kanıtı saklama/silme süresi belirlendi.
- [ ] Sözleşme metni, sürümü ve hash yöntemi sağlandı.
- [ ] İnsan-okur gönderi kodunun formatı belirlendi.
- [ ] İzole test ortamında RLS/Storage/RPC test planı hazırlandı.

## 9. Sonuç

Bu model; personel, izin, atama, tartım, red ürün kararı, iade, sözleşme, dekont ve ödeme eylemlerini birbirinden ayırır. Amaç, mevcut müşteri/gönderi akışını kırmadan yeni yetenekleri dar erişim sınırlarıyla eklemektir.

**Bu belge yalnızca hedef tasarımdır.** SQL migration, tablo, RPC, RLS veya Storage policy oluşturulmamıştır. Tasarımın uygulanması için açık iş kararları ve ayrıca kullanıcı onayı gerekir.
