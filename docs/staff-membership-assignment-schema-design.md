# ÇADIR OUTLET — Personel Üyelik, İzin ve Atama Şeması Tasarımı

> Tarih: 6 Aralık 2026  
> Dal: `feature/customer-requested-updates`  
> Durum: Hedef şema tasarımı; çalıştırılabilir migration değildir ve Supabase'e uygulanmamıştır.

## 1. Kapsam

Bu tasarım yalnızca ilk personel altyapısını kapsar:
1. Personelin işletmeye üyeliği ve aktif/pasif durumu.
2. Dar işlem izinlerinin ayrı ayrı verilmesi ve geri alınması.
3. Yönetici tarafından gönderi ataması ve atama geçmişi.
4. Yönetici işlemlerinin audit izi.
5. Personel için doğrudan tablo erişimi yerine RPC/DTO sınırı.

Tartım/kabul-red, iade, sözleşme, dekont ve ödeme olay tabloları bu paketin parçası değildir. Bunların iş kuralları ve bağımlılıkları ayrı paketlerdir.

Kullanıcı tarafından onaylanan iş kuralı: Yönetici gönderiyi personele atar; personel yalnızca kendisine aktif atanmış gönderileri görür ve işler. Atama değiştirilebilir/iptal edilebilir; geçmiş silinmez.

## 2. Kanonik izin sözlüğü

Önceki tasarım belgelerinde aynı yetki için farklı isimler ve kapsamlar bulunuyordu. İlk şema paketi için aşağıdaki sözlük önerilir:

| Anahtar | Anlam | İlk pakette |
|---|---|---|
| `shipment.view_assigned` | Kendi aktif atamalarını listeleme/detay görme | Gerekli temel izin |
| `shipment.weigh` | Atanmış gönderide tartım kaydı | Kayıt altyapısı; tartım iş kuralı ayrıca |
| `shipment.accept_reject` | Kabul/red kararını kaydetme | Kayıt altyapısı; iş kuralı ayrıca |
| `shipment.stage_update` | İzinli operasyon aşaması geçişi | Kayıt altyapısı; state machine ayrıca |
| `returns.process` | Atanmış gönderinin iade operasyonunu işleme | Kayıt altyapısı; iade kuralları ayrıca |
| `payments.record` | Dekont yükleme ve proof doğrulamalı paid akışı | Daima açıkça ve ayrı verilir |

Bu sözlük `staff-assignment-and-permission-contract.md` ve `staff-rpc-contracts-and-dto.md` içindeki eski adları birleştirmek için önerilmiştir. Şema oluşturulmadan önce tüm dokümanlar aynı sözlüğe güncellenmelidir. İzin anahtarları veritabanında CHECK/allowlist ile sınırlanır; istemcinin gönderdiği serbest metin kabul edilmez.

`shipment.view_assigned` yoksa diğer görev izinleri etkili olmaz. `payments.record` hiçbir zaman varsayılan verilmez ve diğer izinleri içermez.

## 3. Hedef tablolar

### 3.1 `staff_memberships`

Bir Auth kullanıcısının işletme personeli olarak üyeliğini temsil eder.

| Alan | Önerilen tip | Kural |
|---|---|---|
| `id` | uuid PK | Sunucu üretir |
| `user_id` | uuid FK → auth.users | Personel Auth hesabı |
| `status` | text | `active`, `suspended`, `revoked` |
| `created_at` | timestamptz | DB zamanı |
| `created_by` | uuid FK → auth.users | Yönetici actor |
| `updated_at` | timestamptz | DB zamanı |
| `updated_by` | uuid FK → auth.users | Son Yönetici actor |
| `revoked_at` | timestamptz nullable | Kalıcı iptal zamanı |
| `revoked_by` | uuid nullable | İptal eden |

Kısıt/index önerileri:
- `user_id` için en fazla bir aktif üyelik (partial unique index); tekrar aktifleştirme yeni üyelik mi aynı satır mı olacağı uygulama kararıdır.
- `status` CHECK allowlist.
- `revoked` durumunda `revoked_at` ve `revoked_by` zorunlu; `active/suspended` durumunda revoked alanları null.
- Kullanıcıya telefon/e-posta kopyalanmaz.
- `created_by/updated_by/revoked_by` actor'ları gerçek Yönetici olarak RPC içinde doğrulanır; FK tek başına yetki sağlamaz.

Önemli ayrım:
- `suspended`: geçici durdurma; üyelik kaydı ve atama geçmişi korunur. Yeniden açılabilir.
- `revoked`: üyeliğin sonlandırılması; eski üyelik tekrar açılmaz. Yeni çalışma ilişkisi gerekiyorsa yeni üyelik kaydı oluşturulur.
- Her iki durumda da personelin sonraki RPC çağrısı reddedilir.

### 3.2 `staff_permission_grants`

İzinlerin grant/revoke geçmişini tutar. Tek satırda `enabled` bayrağı çevirmek yerine geçmiş satırları korunur.

| Alan | Önerilen tip | Kural |
|---|---|---|
| `id` | uuid PK | Sunucu üretir |
| `membership_id` | uuid FK → staff_memberships | İzin sahibi |
| `permission_key` | text | Sabit allowlist |
| `granted_at` | timestamptz | DB zamanı |
| `granted_by` | uuid FK → auth.users | Yönetici |
| `revoked_at` | timestamptz nullable | Geri alma zamanı |
| `revoked_by` | uuid nullable | Geri alan Yönetici |
| `reason` | text nullable | Yönetici notu; PII içermemeli |

Kısıt/index önerileri:
- Aynı `membership_id + permission_key` için aynı anda en fazla bir aktif grant (partial unique index).
- Aktif grant: `revoked_at IS NULL`.
- Grant ve revoke RPC'leri idempotent; mevcut aktif grant tekrar eklenmez, zaten kapalı izin tekrar kapatılmaz.
- Grant kaydı fiziksel olarak silinmez.
- `payments.record` yalnızca açık Yönetici işlemiyle verilir; personel kendine izin veremez.

### 3.3 `shipment_assignments`

Gönderi-personel ilişkisinin tarihçesini tutar.

| Alan | Önerilen tip | Kural |
|---|---|---|
| `id` | uuid PK | Atama kimliği |
| `shipment_id` | uuid FK → shipments | Gönderi |
| `staff_membership_id` | uuid FK → staff_memberships | Atanan personel |
| `status` | text | `active`, `completed`, `revoked` |
| `assigned_at` | timestamptz | DB zamanı |
| `assigned_by` | uuid FK → auth.users | Yönetici |
| `ended_at` | timestamptz nullable | Kapanış zamanı |
| `ended_by` | uuid nullable | Kapatma actor |
| `end_reason` | text nullable | İptal/devir açıklaması |
| `revision` | bigint | Eşzamanlı değişiklik kontrolü |

Kısıt/index önerileri:
- `status` CHECK allowlist.
- `active` durumunda `ended_at/ended_by` null; `completed/revoked` durumunda kapanış zamanı zorunlu.
- Listeleme için `(staff_membership_id, status, assigned_at DESC)` index.
- Yönetici atanmamış gönderi kuyruğu için shipment üzerinden aktif atama araması indexlenir.
- Atama geçmişi UPDATE/DELETE ile silinemez; yalnızca kontrollü RPC durum kapatabilir.
- Atama değişimi tek DB transaction'ında eski atamayı kapatır, yenisini açar ve audit üretir.

**Tek aktif sorumlu kararı:** Kullanıcı yalnızca Yönetici ataması modelini onayladı. Aynı gönderide tek aktif personel zorunluluğu henüz ayrıca onaylanmadı. Bu nedenle tasarım bunu varsayılan davranış önerisi olarak tutar; partial unique constraint eklemeden önce açık iş kararı gerekir. Eşzamanlı atama yarışı transaction/row lock ve revision kontrolüyle yönetilmelidir.

## 4. İlişkiler ve silme davranışı

- `staff_memberships.user_id` → `auth.users.id`: kullanıcı silme işlemi cascade ile geçmişi silmemeli; gerçek silme/anonimleştirme politikası ayrıca belirlenmelidir. Tercih: FK `RESTRICT` veya kontrollü soft revoke.
- `staff_permission_grants.membership_id` → `staff_memberships.id`: `RESTRICT`; üyelik geçmişi izin geçmişini korur.
- `shipment_assignments.staff_membership_id` → `staff_memberships.id`: `RESTRICT`; üyelik iptalinde atamalar silinmez, erişim kontrolü üyelik aktifliği nedeniyle reddedilir.
- `shipment_assignments.shipment_id` → `shipments.id`: `RESTRICT`; gönderi arşivleme/silme akışıyla uyum migration öncesi doğrulanır.
- Audit actor alanları Auth user FK olabilir; actor'un Yönetici yetkisi her RPC'de kontrol edilir.

## 5. RLS, GRANT ve RPC güvenlik tasarımı

Hedef:
- Yeni tablolar RLS etkin oluşturulur.
- `anon` için tablo erişimi yok.
- `authenticated` rolüne yeni tablolar için doğrudan SELECT/INSERT/UPDATE/DELETE verilmez.
- Yönetici ve personel tüm erişimi kontrollü RPC üzerinden yapar.
- RPC EXECUTE başlangıçta PUBLIC/anon/authenticated için açık bırakılmaz; yalnızca gerekli API wrapper'ına ve role verilir.
- SECURITY DEFINER fonksiyonları gerekçeli, `search_path = ''`, şema nitelemeli ve dar EXECUTE ACL ile tasarlanır.
- SECURITY INVOKER kullanılabiliyorsa tercih edilir; ancak hassas tablolarda doğrudan tablo grant'i açmamak için kontrollü wrapper/RPC tasarımı gerekir.
- RLS, doğrudan tablo erişimi açıldığı anlamına gelmez; GRANT ve RLS birlikte değerlendirilir.
- Her personel RPC çağrısı `auth.uid()`, aktif üyelik, ilgili izin ve aktif atamayı yeniden doğrular.

**Dikkat:** Supabase'in yeni tablo Data API davranışı nedeniyle yeni tabloyu oluşturmak tek başına API'den erişilebilir kılmaz. Gerekli GRANT/şema exposure ayarları bilinçli yapılmalıdır; bu tasarım hiçbirini uygulamaz.

## 6. Audit

En az şu olaylar değiştirilemez geçmiş olarak tutulmalıdır:
- Personel üyeliği oluşturuldu, askıya alındı, yeniden aktifleştirildi, iptal edildi.
- İzin verildi/geri alındı.
- Gönderi atandı, atama değiştirildi, iptal edildi, tamamlandı.

Audit kaydı:
- actor `auth.uid()`;
- server timestamp;
- entity ID;
- action;
- önceki/yeni durumun PII içermeyen özeti;
- correlation/idempotency key (gerektiğinde).

Personel kendi üyeliğini, izinlerini, atamalarını veya audit geçmişini yazamaz/silemez. Audit JSON içine müşteri telefonu, e-postası, açık adresi, dekont path'i veya gereksiz payload kopyalanmaz.

## 7. Yaşam döngüsü

### Personel üyeliği
- Oluştur: Yönetici AAL2, mevcut Auth hesabına üyelik bağlar.
- Askıya al: yeni RPC erişimi derhal durur; kayıt ve atama geçmişi korunur.
- Yeniden aktifleştir: yalnızca askıdaki üyelik için; önceki grant/atamaların otomatik açılıp açılmayacağı ayrı güvenlik kararıdır. Güvenli varsayılan: izinler ve atamalar yeniden gözden geçirilmeden işlem yetkisi verilmez.
- İptal: kalıcı; geçmiş saklanır.

### İzin
- Grant: Yönetici AAL2, sabit allowlist.
- Revoke: sonraki çağrıdan itibaren etkili.
- Üyelik pasif/iptal ise aktif grant olsa bile yetki etkisiz.

### Atama
- Assign: Yönetici AAL2 + aktif personel üyeliği + mevcut gönderi doğrulaması.
- Reassign: eski aktif atama aynı transaction'da kapanır; yeni atama açılır.
- Revoke: atama kapanır; eski personelin sonraki RPC çağrısı reddedilir.
- Complete: yalnızca tanımlı operasyon tamamlanma koşulları oluşunca; bu koşullar henüz iş kararıdır.

## 8. Açık kararlar

| Karar | Durum |
|---|---|
| Yönetici ataması, personel yalnızca kendi aktif atamalarını görür | Kullanıcı onayladı |
| Tek aktif personel/çoklu görevli | Açık; unique constraint yok |
| Personel AAL2 zorunluluğu | Açık |
| Askıdan dönüşte izin ve atamaların otomatik yeniden etkinleşmesi | Güvenli varsayılan: otomatik açma yok; onay gerekli |
| Personel daveti / Auth hesabı oluşturma akışı | Açık; mevcut Auth davet yöntemi doğrulanmalı |
| Audit saklama süresi | Açık; mevzuat/işletme politikası gerekli |
| Gönderi silme/arşiv FK davranışı | Migration öncesi doğrulanmalı |

## 9. Migration öncesi doğrulama kapıları

- Güncel Supabase şemasında tablo/kolon/FK isimleri yeniden doğrulanır.
- Mevcut Auth davet ve hesap bağlama yöntemi doğrulanır.
- Yeni tablo RLS ve GRANT davranışı izole ortamda test edilir.
- SECURITY DEFINER/INVOKER ve EXECUTE ACL testi yapılır.
- Atama eşzamanlılığı ve revision çakışması test edilir.
- Üyelik askıya alma/iptal sonrası eski oturumla erişim reddedilir.
- Personel A/B izolasyonu ve PII negatif testleri geçer.
- Atama geçmişi ve audit satırlarının silinemediği doğrulanır.

## 10. Bu tasarımda yapılmayanlar

- SQL migration veya çalıştırılabilir SQL üretilmedi.
- Supabase'e bağlanılmadı ve canlı şema/veri/izin değiştirilmedi.
- RLS, GRANT, RPC, trigger veya Storage policy uygulanmadı.
- Uygulama kodu ve `staff.html` oluşturulmadı.
- PR, merge veya deploy yapılmadı.

**Sonuç:** İlk personel paketi üç tabloyla sınırlıdır: `staff_memberships`, `staff_permission_grants`, `shipment_assignments`. Tartım, iade, sözleşme ve ödeme tabloları bu temelin üzerine ayrı ve bağımsız güvenlik paketleri olarak eklenir.