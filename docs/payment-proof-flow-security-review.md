# ÇADIR OUTLET — Dekont Öncelikli Ödeme Akışı Güvenlik İncelemesi

Tarih: 5 Aralık 2026  
Dal: `feature/customer-requested-updates`  
Kaynak: `admin.html` ödeme/tartım formu ve önceki salt okunur Supabase Storage/RPC denetimi.

> Bu belge statik kod incelemesidir. Canlı veritabanında, Storage'da veya uygulama kodunda değişiklik yapılmamıştır.

## 1. Mevcut yönetici formunun doğrulanan davranışı

`admin.html` içinde gönderi formu şu alanları aynı form üzerinden düzenliyor:

- `stage`
- `tracking_number`
- `actual_kg`
- `approved_amount`
- `payment_status`
- `payment_reference`
- `payment_note`
- `photo_retention_hold)

Kategori bazlı tartım mevcutsa istemci `actual_items` oluşturuyor ve `calculate_shipment_weighing` RPC'sini çağırarak `actual_kg` ve `approved_amount` değerlerini yeniden alıyor. İstemci ayrıca şu kontrolleri yapıyor:

- Tüm kategori tartımları girilmiş olmalı.
- `payment_status='paid'` ise gerçek ağırlık ve kesin tutar boş olmamalı.
- `stage='completed'` ise ödeme durumu `paid` olmalı.
- İlk kez `paid` işaretlemesinde kullanıcıdan onay alınıyor.

Ardından `shipment_operations` satırı doğrudan istemci üzerinden INSERT veya UPDATE ediliyor.

Bu akışta dekont nesnesinin varlığına yönelik zorunlu bir kontrol bulunmuyor. Dekont yükleme arayüzü ayrı bir bölümde ve yalnızca mevcut kayıt `paid` olduğunda gösteriliyor.

## 2. Mevcut Storage politikasıyla çelişki

Önceki canlı Supabase katalog/politika incelemesinde `receipt_admin_upload` politikasının şu koşulları taşıdığı kaydedilmişti:

- Yönetici AAL2 ve `business_admins` üyeliği.
- `payment-receipts` bucket'ı.
- Nesne yolu `<shipment_id>/receipt`.
- İlgili gönderinin `payment_status='paid'` olması.

Bu koşul, istenen dekont-önce akışını engelliyor. Yönetici ödeme durumunu paid yapmadan dosyayı yükleyemiyor; ancak talep edilen iş kuralında dosya yüklenmeden ödeme paid yapılmamalı.

Dolayısıyla mevcut UI ve Storage kuralı aynı yönde ters sıralama dayatıyor.

## 3. Hedef akış — önerilen durum makinesi

### A. Dekont bekleniyor

- Gönderinin tartımı ve kesin ödeme tutarı hazır olabilir.
- Ödeme durumu henüz `paid` değildir.
- Yetkili kullanıcı dekontu yükleyebilir.
- Dekont yokken ödeme paid yapılamaz ve ödeme tamamlanmasına bağlı aşama geçişi yapılamaz.

### B. Dekont yüklendi

- Dosya private bucket'a yüklenir.
- Sunucu dosyanın gönderiyle ilişkisini doğrular.
- Metadata kaydında en azından gönderi, Storage object path, yükleyen kullanıcı, yükleme zamanı, dosya türü/boyutu ve durum tutulur.
- Bu aşamada ödeme henüz paid olmayabilir.
- Yükleyen kullanıcı ile ödeme durumunu işaretleyen kullanıcı farklı olabilir; her iki aktör ayrı kaydedilir.

### C. Ödeme tamamlandı

- Sunucu, gönderi için geçerli ve tamamlanmış dekont kaydını doğrular.
- Yetkili aktörün ödeme işaretleme izni kontrol edilir.
- Ödeme durumu ve `paid_at` sunucu tarafında güncellenir.
- Ödeme olayı audit kaydına yazılır.
- Dekont kaydı silinemez/değiştirilemez hale gelir veya yeni sürüm gerekiyorsa denetimli ek kayıt olarak saklanır.

### D. Hata ve telafi durumları

Storage yüklemesi ile PostgreSQL işlemi tek atomik işlem değildir. Bu nedenle:
- Dosya yüklenip metadata yazılamazsa yetim nesne temizliği gerekir.
- Metadata kaydı olmadan ödeme paid olamaz.
- Tekrar denemeler idempotent olmalı.
- Aynı gönderiye eşzamanlı iki dekont yüklemesi çakışma kontrolüyle ele alınmalı.
- Ödeme paid olduktan sonra dosya değiştirme/silme yalnızca özel, audit edilen yönetici düzeltme akışıyla mümkün olmalı.

## 4. Önerilen güvenlik sınırı

İstemci yalnızca dosya seçimi ve yükleme talebini başlatmalı. Yetki ve iş kuralı kontrolleri istemci JavaScript'ine bırakılmamalı.

Önerilen sunucu işlemleri:

1. `staff_upload_payment_proof` veya yönetici eşdeğeri:
   - Aktif kullanıcıyı doğrular.
   - Yönetici AAL2 veya personel için özel `payments.record` iznini doğrular.
   - Gönderi atamasını (personel için) doğrular.
   - Dosya türü, boyutu, hedef gönderi ve Storage nesnesini doğrular.
   - Metadata ve yükleyen aktör kaydını oluşturur.

2. `staff_mark_shipment_paid` veya yönetici eşdeğeri:
   - Aynı yetki ve atama kontrollerini yeniden yapar.
   - Geçerli dekont metadata kaydı bulunduğunu doğrular.
   - Tartım ve kesin tutar şartlarını doğrular.
   - Ödeme durumunu ve `paid_at` değerini tek veritabanı işlemi içinde kaydeder.
   - Ödeme olayını audit eder.

3. Storage INSERT politikası:
   - Ödeme henüz paid değilken yetkili yüklemeye izin verecek şekilde yeniden tasarlanmalı.
   - Nesne yolu, gönderi ve aktif yetki ilişkisi doğrulanmalı.
   - Personel için geniş bucket okuma izni verilmemeli.
   - Müşterinin kendi dekontunu görebilme koşulu mevcut iş kuralıyla tutarlı korunmalı.

## 5. Yetki ayrımı

- Yönetici: mevcut yönetici AAL2 sınırı korunur.
- Normal personel: ödeme durumunu değiştiremez ve dekont yükleyemez.
- Ödeme izni verilmiş personel: yalnızca özel ödeme işlemlerini yapabilir; bu izin müşteri telefonunu, e-postasını, adresini, IBAN'ını veya genel ödeme kayıtlarını açmaz.
- Dekontu yükleyen kişi ile ödemeyi paid işaretleyen kişi ayrı ayrı kaydedilir.
- Personelin dekontu görüntüleme/indirme hakkı varsayılan olarak verilmez; bu ayrı iş kararıdır.

## 6. Uygulama öncesi test zorunlulukları

- Dekont yokken paid işaretleme reddedilmeli.
- Normal personel dekont yükleyememeli veya paid işaretleyememeli.
- Ödeme izni olan ama gönderiye atanmamış personel işlem yapamamalı.
- Atanmış ve ödeme izni olan personel dekont yükleyebilmeli.
- Dosya yüklemesi başarılı, metadata yazımı başarısız senaryosu temizlenebilmeli.
- Aynı idempotency anahtarıyla tekrar çağrı çift kayıt üretmemeli.
- Aynı gönderiye eşzamanlı yükleme yarışı güvenli sonuçlanmalı.
- Ödeme paid olduktan sonra dekont değişikliği normal akıştan reddedilmeli.
- Uploader ve payer kimlikleri doğru ve farklı olabildiği durumda kaydedilmeli.
- Müşteri yalnızca kendi gönderisinin dekontunu, tanımlı ödeme koşulu sağlandığında okuyabilmeli.

## 7. Kapsam dışı bırakılanlar

Bu incelemede:
- `admin.html` veya başka uygulama dosyası değiştirilmedi.
- Storage politikası veya tablo değiştirilmedi.
- RPC/trigger oluşturulmadı.
- Migration uygulanmadı.
- Canlı veri üzerinde yazma işlemi yapılmadı.
- Deploy veya PR yapılmadı.
