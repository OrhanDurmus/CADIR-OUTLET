# ÇADIR OUTLET — Gönderi Durumları ve Tartım Geçiş Tasarımı

Tarih: 5 Aralık 2026  
Dal: `feature/customer-requested-updates`  
Durum: Kaynak incelemesi + önerilen tasarım; kod veya veritabanı değişikliği değildir.

## 1. Kaynakta doğrulanan mevcut durumlar

`admin.html` içinde gönderi aşamaları şu kodlarla tanımlı:

| Kod | Yönetici arayüzü etiketi |
|---|---|
| `pending` | Talep alındı |
| `in_transit` | Kargoda |
| `received` | Teslim alındı |
| `weighed` | Tartıldı |
| `completed` | Tamamlandı |
| `rejected` | Reddedildi |

Ayrıca `shipments.cancelled` ayrı bir iptal bayrağı olarak kullanılıyor. Arşiv de `shipment_archive` üzerinden ayrı tutuluyor. Bu nedenle iptal ve arşiv, aşama kodlarıyla karıştırılmamalıdır.

## 2. Kritik anlam ayrımı: gönderi reddi ve ürün reddi

Yeni iş talebi, müşterinin gönderdiği ürünlerin bir kısmının kabul edilip bir kısmının reddedilebilmesini istiyor. Mevcut `stage='rejected'` ise gönderi düzeyinde tek bir aşama.

Bunlar aynı kavram değildir:
- Gönderi düzeyinde `rejected`: gönderinin tamamına ilişkin mevcut durum kodu.
- Tartım satırındaki `rejected_kg`: bir kategori içindeki ürünün reddedilen miktarı.
- Müşterinin iade/terk tercihi: reddedilen ürünlerin akıbeti için ayrı karar.

Bir gönderide 4 kg kabul + 2 kg red varsa gönderiyi otomatik olarak `rejected` yapmak hatalı olur. Kısmi red, gönderinin ana aşamasını tek başına belirlememelidir. UI'da kabul/red kilo bilgisi ayrı gösterilmelidir.

## 3. Mevcut kayıt akışında doğrulanan kısıtlar

İncelenen `admin.html` kaynak kodunda:
- Yönetici formu `stage`, `tracking_number`, `actual_kg`, `approved_amount`, `payment_status`, `payment_reference`, `payment_note` ve `photo_retention_hold` alanlarını aynı gönderi operasyon kaydında yönetiyor.
- Bonus snapshot bulunan gönderilerde kategori bazlı `actual_items` değerleri giriliyor.
- İstemci `calculate_shipment_weighing` RPC'sini çağırıp `actual_kg` ve `approved_amount` değerlerini dolduruyor.
- `payment_status='paid'` için gerçek kilo ve kesin tutar zorunlu tutuluyor.
- `stage='completed'` için ödeme durumunun `paid` olması istemci tarafında kontrol ediliyor.
- Yönetici formu `shipment_operations` üzerinde doğrudan INSERT/UPDATE yapıyor.

Önceki Supabase kaynak incelemesinde `enforce_catalog_weighing` trigger'ının tartım verisi mevcutken `calculate_shipment_weighing` çağırdığı; mevcut hesaplama fonksiyonunun AAL2 + `business_admins` kontrolü yaptığı tespit edilmişti. Dolayısıyla yalnızca personele tablo UPDATE izni eklemek personel tartımını çalıştırmaz.

İstemci tarafındaki `completed`/ödeme kontrolleri güvenlik sınırı değildir. Yeni personel RPC'si aynı kuralları sunucuda doğrulamalıdır.

## 4. Önerilen hedef akış — kesinleşmemiş

Aşağıdaki sıra bir tasarım önerisidir; mevcut canlı iş kuralı olarak kabul edilmemelidir:

1. `pending`: müşteri gönderi talebi oluşturdu.
2. `in_transit`: gönderi kargoya verildi / yola çıktı.
3. `received`: işletme gönderiyi teslim aldı.
4. `weighed`: kategori bazında tartım ve kabul/red ayrımı tamamlandı; müşteri kararına bağlı reddedilen ürün süreci başlatılabilir.
5. `completed`: operasyonun tamamlanma koşulları sağlandı; ödeme, iade ve müşteriye teslim/terk kuralları tamamlandı.

`rejected` kodunun gelecekte hangi durumlarda kullanılacağı iş kararıdır. Öneri: tüm gönderi reddi veya operasyonun bütünüyle durdurulması için kullanılsın; kısmi ürün reddi için kullanılmasın.

### Geçiş ilkeleri

- Her aşama değişimi izin allowlist'ine göre sunucuda doğrulanır.
- İleri/geri geçişler açıkça tanımlanır; serbest metin veya rastgele stage yazımı kabul edilmez.
- İptal edilmiş gönderi üzerinde normal personel işlem yapamaz.
- Tamamlanmış gönderi salt okunur olur; yeniden açma yalnızca ayrı Yönetici AAL2 işlemiyle ve audit kaydıyla değerlendirilir.
- Ödeme `paid` olduktan sonra finansal alanlar mevcut trigger korumalarını atlayacak biçimde değiştirilemez.
- Her değişiklik `expected_revision` veya eşdeğer optimistic concurrency kontrolü kullanır.
- Idempotency anahtarı tekrar gönderilen aynı talebin çift işlem üretmesini engeller.

## 5. Tartım için tek doğruluk kaynağı kararı

Mevcut veri:
- `shipment_operations.actual_items`
- `shipment_operations.actual_kg`
- `shipment_operations.approved_amount`

Önerilen yeni veri modeli:
- `shipment_weighing_lines.measured_kg`
- `shipment_weighing_lines.accepted_kg`
- `shipment_weighing_lines.rejected_kg`

Yeni tabloda kategori bazında kabul/red miktarı tutulması iş ihtiyacına daha doğrudan karşılık verir; ancak mevcut alanlarla çift doğruluk kaynağı oluşturulmamalıdır.

### Önerilen geçiş yaklaşımı

1. Önce mevcut kayıtların `actual_items` yapısı ve kategori kodları örneklenerek doğrulanır (yalnızca anonimleştirilmiş/şematik test verisiyle).
2. Eski kayıtlar için mevcut `actual_items` değerinin neyi temsil ettiği kesinleştirilir: ölçülen toplam mı, kabul edilen kilo mu?
3. Yeni tabloda `measured_kg = accepted_kg + rejected_kg` kuralı sunucuda zorunlu tutulur.
4. `actual_kg` ve `approved_amount` mevcut müşteri, rapor ve finans ekranları tarafından kullanıldığı sürece uyumluluk projeksiyonu/özet alanı olarak korunabilir; yeni kayıtların asıl doğruluk kaynağı tek yerde olmalıdır.
5. Geçiş ve geri dönüş planı, mevcut satırlar için veri eşlemesi doğrulanmadan yazılmaz.

## 6. Finansal hesaplama kuralları — iş kararı gerekiyor

Kabul edilen kilo ve reddedilen kilo ayrıldığında:
- Ödeme tutarı kabul edilen kilo üzerinden mi hesaplanacak?
- Bonus eşiği ölçülen toplam kilo üzerinden mi, kabul edilen kilo üzerinden mi?
- Her kategoride kısmi kabul varsa fiyatlama ve yuvarlama nasıl yapılacak?
- Reddedilen ürünlerin iadesi/terki, ödeme ve varsa kargo bedeliyle nasıl ilişkilendirilecek?

Teknik varsayılan öneri: müşteri ödemesi/ürün bedeli, açıkça kabul edilen kilo üzerinden hesaplanmalı; bonus uygunluğu ayrıca tanımlanmalı. Ancak mevcut bonus sözleşmesi ve ticari kural doğrulanmadan bu davranış uygulanmamalıdır.

## 7. Sunucu tarafı işlem sözleşmesi

Tartım RPC'si aşağıdakileri tek transaction sınırında doğrulamalıdır:
- Aktif personel üyeliği
- `shipment.weigh` izni
- Gönderiye aktif atama
- Gönderinin `received` veya iş sahibi tarafından onaylanan uygun aşamada olması
- Her kategori için geçerli ölçüm, kabul ve red değerleri
- `measured = accepted + rejected`
- Kategori ve gönderi toplamlarının tutarlılığı
- Sunucu fiyat/bonus hesaplaması
- Revizyon ve idempotency
- Audit kaydı

Aşama güncelleme RPC'si yalnızca tanımlı geçişleri kabul etmeli; istemciden `payment_status`, `paid_at`, `approved_amount` veya ödeme referansı almamalıdır.

## 8. Açık kararlar ve blokajlar

| Konu | Durum |
|---|---|
| Mevcut altı aşama kodunun iş anlamı | Kaynakta etiketleri doğrulandı; geçiş kuralları doğrulanmadı |
| `rejected` gönderi düzeyi anlamı | Kısmi ürün reddinden ayrı tutulmalı |
| Kabul/red kilo hesaplama kuralı | Ticari karar gerekli |
| Bonus eşiği | Ölçülen mi kabul edilen mi olacağı açık |
| `actual_items` eski alanının anlamı | Geçiş öncesi doğrulanmalı |
| Yeni tartım tablosu mu, mevcut JSONB mi | Tek doğruluk kaynağı seçilmeli |
| Personelin izin verilen aşama geçişleri | Yetki/operasyon kararı gerekli |
| Tamamlanan gönderiyi yeniden açma | Yönetici istisnası kararı gerekli |

## 9. Güvenlik ve regresyon testleri

- Kısmi red içeren gönderi `stage='rejected'` yapılmadan doğru gösterilir.
- Kabul + red kilo toplamı ölçülen kiloya eşit değilse tartım reddedilir.
- Negatif, aşırı hassasiyetli veya kategori sınırını aşan değer reddedilir.
- Personel atamasız veya `shipment.weigh` izni olmadan tartım yapamaz.
- Personel doğrudan `shipment_operations` UPDATE ile aşama/ödeme değiştiremez.
- `completed` aşaması ödeme koşulu ve diğer açık iş koşulları sağlanmadan verilemez.
- Paid kaydın finansal alanları değiştirilemez.
- Aynı idempotency anahtarı yinelenince çift tartım/ödeme olayı oluşmaz.
- Müşteri geçmişi ve mevcut raporlar yeni tartım modeline geçişte tutarlı kalır.
- Eski `actual_items` kayıtları kaybolmadan veya farklı yorumlanmadan okunabilir.

## 10. Sonuç

Şu anki en önemli teknik blokaj, kabul/red kilo ayrımının mevcut `actual_items` ve finans hesaplamasıyla nasıl birleşeceğinin henüz belirlenmemiş olmasıdır. İkinci blokaj, stage kodlarının listesi bilinse de izin verilen geçişlerin kaynakta sunucu tarafında tanımlı bir state machine olarak doğrulanmamış olmasıdır. Bu iki konu çözülmeden personel ekranına serbest aşama/tartım yazma yetkisi eklenmemelidir.
