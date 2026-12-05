# ÇADIR OUTLET — Kritik Fonksiyon ve Trigger Kaynak İncelemesi

> İnceleme tarihi: 5 Aralık 2026  
> Kaynak: CADIR-OUTLET Supabase projesinden salt okunur `pg_get_functiondef` ve trigger katalog sorguları.  
> **Canlı değişiklik yok:** Fonksiyon, trigger, tablo, grant, RLS veya Storage politikası değiştirilmedi.

## 1. En kritik bulgu: Tartım fonksiyonu Yönetici'ye kilitli

### `public.calculate_shipment_weighing(p_shipment, p_items)`
Kaynak gövdesinde şu kontroller var:
- `auth.uid()` null olmamalı.
- JWT `aal` değeri `aal2` olmalı.
- Çağıran kullanıcı `business_admins` içinde bulunmalı.
- Gönderi iptal edilmemiş olmalı.
- Her ürün kategorisi için geçerli ve iki ondalık hassasiyette kilo gelmeli.
- Toplam kilo ve kategori sayısı doğrulanmalı.
- Tutar ve bonus sunucu tarafında hesaplanmalı.

**Sonuç:** Personel için yalnızca `shipment_operations` UPDATE izni eklemek tartım işlemini çalıştırmaz. `enforce_catalog_weighing()` trigger'ı bu fonksiyonu çağırır ve personeli Yönetici olmadığı için reddeder.

**Önerilen çözüm yönü (henüz uygulanmadı):**
- Kilo/tutar hesaplama mantığını salt hesaplama yapan, yetki kararı vermeyen saf bir yardımcı fonksiyona ayır.
- Yönetici ve personel giriş noktaları kendi rol/izin/atama kontrollerini yapsın.
- Personel RPC'si tek transaction içinde üyelik, `weighing.record` izni, aktif atama, gönderi aşaması ve ödeme kilitlerini doğrulasın.
- Trigger bütün yazma yollarında hesaplama ve tutarlılık kontrollerini korusun; istemci doğrudan finansal alan yazamasın.
- SECURITY DEFINER yalnızca gerçekten gerekiyorsa, private yardımcı + sabit search_path + dar EXECUTE ile değerlendirilsin.

## 2. Ödeme ve dekont akışındaki kesin çakışma

### Mevcut ödeme trigger'ları
`shipment_operations` üzerinde:
- `a_enforce_catalog_weighing`: INSERT/UPDATE öncesi tartım ve finansal tutarlılık.
- `a_set_shipment_paid_at`: INSERT/UPDATE öncesi `paid_at` değerini yönetir.
- `audit_shipment_operation`: INSERT/UPDATE öncesi audit üretir.
- `guard_operation_cancelled`: INSERT/UPDATE öncesi iptal edilmiş gönderi koruması.
- `guard_paid_shipment`: UPDATE öncesi ödenmiş kaydın finansal alanlarını ve tamamlanmış aşamayı kilitler.
- `guard_payment_reference`: UPDATE öncesi ödeme referansı/notunun paid sonrası değiştirilmesini engeller.

### Mevcut `payment-receipts` Storage
- Bucket private; 2 MiB sınırı; PDF/JPEG/PNG.
- Yönetici okuma AAL2 + `business_admins`.
- Yönetici upload path'i `<shipment_id>/receipt` ve mevcut ödeme durumu `paid` olmalı.
- Müşteri kendi gönderisinin dekontunu ancak ödeme `paid` olduktan sonra okuyabilir.
- Personel için Storage politikası yok.

**Sonuç:** Yeni gereksinimde dekont önce yüklenip sonra ödeme `paid` yapılmalı. Mevcut Yönetici upload politikası bu sırayı desteklemiyor. Yeni upload akışı ve eski müşteri read kuralı ayrı tasarlanmalı.

**Uygulama öncesi zorunlu akış tasarımı:**
1. Aktif personel + `payments.record` + aktif gönderi ataması doğrulanır.
2. Dosya Storage API ile yüklenir; sabit path, MIME ve boyut kontrol edilir.
3. Proof metadata kaydı sunucu zamanı ve `uploaded_by` ile yazılır.
4. Ayrı kontrollü ödeme RPC'si proof kaydını doğrular ve `paid` geçişini yapar.
5. `marked_paid_by` ve `marked_paid_at` kaydedilir; yükleyen ve ödemeyi işaretleyen farklı olabilir.
6. Dosya yüklenip DB metadata/ödeme adımı başarısız olursa sahipsiz dosya için telafi/temizlik süreci çalışır.
7. Mevcut müşteri dekont okuma davranışı korunur; personel dosya okuması ayrıca onaylanmadıkça kapalı kalır.

Storage upload ve PostgreSQL transaction tek atomik transaction değildir. Bu yüzden idempotency, tekrar deneme ve temizlik tasarımı şarttır.

## 3. Gönderi oluşturma zinciri

### `submit_photo_shipment`
- SECURITY DEFINER; `search_path` boş sabitlenmiş.
- `auth.uid()` ve request ID doğrular.
- `p_items`, `p_counts`, `p_photos` JSON tiplerini ve kategori anahtarlarının eşleşmesini doğrular.
- Fotoğraf adetlerini ve farklı path'leri kontrol eder.
- Dosyanın `garment-photos` bucket'ında ve kullanıcı/request/kategori path prefix'inde bulunduğunu doğrular.
- `shipment_requests` ile idempotency sağlar.
- `submit_catalog_shipment` çağırır, sonra `shipment_photos` kayıtlarını yazar.

### `submit_catalog_shipment`
- SECURITY DEFINER; `search_path` boş sabitlenmiş.
- Oturum kullanıcısını `auth.uid()` ile alır.
- Adresin aynı kullanıcıya ait olduğunu doğrular.
- Kategori, aktiflik, pozitif kilo ve hassasiyet kontrolleri yapar.
- Gönderi ve ek ürün satırlarını transaction içinde oluşturur.
- `shipments` trigger zinciri fiyat, bakım, kategori, ödeme yöntemi ve banka alıcısı snapshot işlemlerini yürütür.

### Korunması gereken noktalar
- `shipment_requests` idempotency davranışı.
- Kullanıcıya ait adres doğrulaması.
- Fotoğraf path sahipliği ve bucket kontrolü.
- Kategori/ödeme yöntemi sunucu doğrulaması.
- `apply_shipment_settings` ile sunucu fiyat snapshot'ı.
- `capture_bank_recipient` ile banka alıcısı snapshot'ı.

Sözleşme kabulü eklenecekse bu doğrulamalar kaldırılmamalı; kabul sürümü/hash'i gönderi oluşturma işleminin aynı güvenilir sunucu sınırında doğrulanmalı.

## 4. Mevcut fonksiyonlarda dikkat edilmesi gerekenler

| Fonksiyon | Kaynakta görülen davranış | Yeni tasarım etkisi |
|---|---|---|
| `admin_photo_storage_usage` | SECURITY DEFINER; AAL2 + business_admins kontrolü | Yöneticiye özel kalmalı |
| `calculate_shipment_weighing` | Invoker; AAL2 + business_admins kontrolü | Personel tartımı için ayrıştırılmalı |
| `enforce_catalog_weighing` | actual_items üzerinden hesaplama fonksiyonunu çağırır | Bütün yazma yollarında koruma sürmeli |
| `guard_paid_shipment` | Paid sonrası finansal alanları kilitler | Korunmalı |
| `set_shipment_paid_at` | paid_at sunucu tarafında atanır | Korunmalı; payer metadata ayrıca tutulmalı |
| `private.guard_payment_reference` | Paid sonrası referans/not değişimini engeller | Personel erişimine açılmamalı |
| `submit_photo_shipment` | Fotoğraflı gönderi + idempotency | Sözleşme kontrolü eklenirken korunmalı |
| `submit_catalog_shipment` | Sahiplik, kategori, kilo ve gönderi oluşturma | Sözleşme kabulü entegre edilmeli |
| `validate_payment_method` | Etkin ödeme yöntemini sunucu tarafında kontrol eder | Müşteri oluşturma zincirinde korunmalı |
| `apply_shipment_settings` | Fiyat/bonus snapshot'ı ve gönderim limitleri | Müşteri oluşturma zincirinde korunmalı |

## 5. Trigger sırası hakkında not

Katalog sorgusunda `shipment_operations` için BEFORE trigger isimleri şu şekilde bulundu:
- `a_enforce_catalog_weighing`
- `a_set_shipment_paid_at`
- `audit_shipment_operation`
- `guard_operation_cancelled`
- `guard_paid_shipment` (UPDATE)
- `guard_payment_reference` (UPDATE)

PostgreSQL aynı olay/zaman seviyesinde trigger'ları ada göre sıralar. Bu nedenle `a_` önekli iki trigger, alfabetik olarak diğerlerinden önce çalışır. Her trigger'ın birlikte etkisi test edilmeli; yalnızca tek tek fonksiyonları okuyarak iş akışı garantisi varsayılmamalı.

## 6. RPC güvenlik sınıflandırması

### Yönetici AAL2 RPC
- Yönetici ayar, personel üyelik/izin, atama ve yönetim fonksiyonları.
- `business_admins` + AAL2 doğrulaması her hassas işlemde sunucuda yapılmalı.

### Personel RPC
- Dar görev DTO'su ve ayrı operasyon RPC'leri.
- Aktif personel üyeliği + sabit izin + aktif gönderi ataması + geçerli durum geçişi her çağrıda doğrulanmalı.
- Personel doğrudan hassas tabloya SELECT/UPDATE almamalı.

### Ödeme RPC
- `payments.record` özel izni + aktif atama + dekont kanıtı.
- Proof kaydı olmadan `paid` geçişi reddedilmeli.
- Dekont yükleme ile paid işaretleme ayrı teknik adımlar olabilir; kullanıcı arayüzünde tek kontrollü akış olmalı.

### Müşteri RPC
- `auth.uid()` sahiplik kontrolü, sözleşme kabulü, idempotency ve mevcut sunucu validasyonları.
- Müşteri yalnızca kendi gönderi ve dekont akışını görmeli.

## 7. Teste dönüşecek kritik senaryolar

1. Normal personel tartım RPC'si, Yönetici AAL2 olmadan yalnızca `weighing.record` izniyle çalışır; diğer personel işlemleri reddedilir.
2. Personel doğrudan `calculate_shipment_weighing` çağrısıyla Yönetici kontrolünü aşamaz.
3. Ataması olmayan veya ataması iptal edilmiş personel tartım yapamaz.
4. Ödenmiş gönderide kilo/tutar değiştirilemez.
5. Dekont olmadan `paid` yapılamaz.
6. Dekontu yükleyen ve paid yapan kullanıcılar ayrı ayrı kaydedilir.
7. Dosya upload sonrası DB kaydı başarısız olursa sahipsiz dosya tespit/temizliği yapılabilir.
8. Müşteri kendi dekontunu paid sonrası görmeye devam eder.
9. Normal personel ve ödeme personeli telefon, adres, IBAN, ödeme referansı/notu ve audit JSON alamaz.
10. Gönderi oluşturma idempotency anahtarı aynı payload için aynı gönderiyi döndürür; farklı payload ile tekrar kullanımı reddedilir.
11. Fotoğraf path'i başka kullanıcıya/request'e aitse gönderi oluşturma reddedilir.
12. Sözleşme kabulü yoksa yeni gönderi oluşturma akışı reddedilir.
13. Yönetici AAL1 ile yönetim işlemleri reddedilir.

## 8. Karar

Bu kaynak incelemesi, personel sisteminin doğrudan tablo grant'leriyle eklenmemesi gerektiğini doğruluyor. En güvenli yol; ayrı personel RPC'leri, mevcut trigger korumalarını muhafaza eden sunucu tarafı hesaplama ve dekont upload sırasını yeniden tasarlayan kanıt/ödeme akışıdır.

**Henüz kod veya migration üretim aşamasına geçilmedi.** Önce açık iş kuralları ve RPC tasarımı kesinleştirilmeli; canlı değişiklik için ayrıca açık onay alınmalıdır.
