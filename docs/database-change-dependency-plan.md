# ÇADIR OUTLET — Veritabanı Değişiklikleri Bağımlılık ve Uygulama Sırası

> Durum: Planlama belgesi. Bu belge migration değildir. Canlı Supabase üzerinde hiçbir şema, veri, RLS, grant, trigger veya Storage değişikliği yapılmamıştır.

## 1. Uygulama ilkeleri

1. Değişiklikler yalnızca `feature/customer-requested-updates` dalında hazırlanır.
2. Önce hedef şema ve RPC tasarımı gözden geçirilir; sonra migration dosyaları hazırlanır.
3. Her migration küçük, geri alınabilir/ileri düzeltilebilir ve bağımsız doğrulanabilir olmalıdır.
4. Mevcut müşteri ve Yönetici akışları korunmadan personel erişimi açılmaz.
5. Yeni personel erişimi doğrudan hassas tablolara SELECT/UPDATE grant verilerek kurulmaz.
6. RLS, grant, RPC yetkisi ve Storage erişimi birlikte tasarlanır.
7. Her aşama için pozitif ve negatif testler yapılır. Canlı veride test yapılmaz.
8. Uygulama, migration ve deployment ayrı onay kapılarıdır.

## 2. Önerilen bağımlılık sırası

### Aşama 0 — Başlangıç envanteri ve değişmezler

**Ön koşul:** Mevcut şema, RLS, grant, fonksiyon, trigger ve Storage politikalarının güncel snapshot'ı alınır.

**Kontrol edilecekler**
- Mevcut tablo/kolon ve constraint listesi.
- RLS politikaları ve tablo/kolon grant'leri.
- SECURITY DEFINER/INVOKER fonksiyonları ve EXECUTE grant'leri.
- Trigger sırası ve trigger fonksiyonlarının yetki varsayımları.
- `payment-receipts` bucket erişimi.
- Müşteri gönderi oluşturma, dekont görme ve Yönetici AAL2 akışlarının regresyon testleri.

**Çıkış koşulu:** Mevcut davranışlar testlerle kayda alınmış olmalı. Snapshot değiştiyse sonraki tasarım güncellenmeli.

### Aşama 1 — Personel kimliği ve izin temeli

**Şema tasarım öğeleri**
- `staff_members`: Auth kullanıcısına bağlı aktif/pasif personel üyeliği.
- `staff_permissions`: sabit izin kodları, veren yönetici, veriliş ve geri alma zamanları.
- Gerekirse personel adı için profil bağlantısı; müşteri profil tablosuna personel erişimi açmadan.

**Bağımlılıklar**
- Personel üyeliği, atama ve görev RPC'lerinden önce gelir.
- İzin kayıtları, personel işlem RPC'lerinden önce gelir.
- İzin kodları istemciden serbest metin olarak kabul edilmez; izin verilen kod kümesi sunucuda sabitlenir.

**Güvenlik**
- `business_admins` tablosuna personel eklenmez.
- JWT `user_metadata` rol/izin kaynağı yapılmaz.
- Varsayılan izin kapalıdır.
- Yönetici personel ekleme/izin verme işlemleri AAL2 ile korunur.

### Aşama 2 — Gönderi atama ve görev okuma

**Şema tasarım öğeleri**
- `shipment_staff_assignments`: gönderi, personel, atayan yönetici, atanma ve geri alma bilgileri.
- Atama geçmişi silinmez; eski atamalar pasifleştirilir.
- İlk sürümde tek aktif ana sorumlu kuralı seçilirse transaction ve uygun unique kısıtla garanti edilir.

**Bağımlılıklar**
- Aşama 1'de aktif personel üyeliği bulunmalı.
- Görev okuma RPC'si hem aktif üyeliği hem aktif atamayı doğrulamalı.
- Yönetici atama/değiştirme RPC'si AAL2 doğrulamalı.

**Güvenlik**
- Personel için `profiles`, `addresses`, `shipments` veya `shipment_operations` üzerinde geniş doğrudan okuma açılmaz.
- Personel ekranı yalnızca dar görev DTO'su alır.
- DTO müşteri için yalnızca `full_name` içerir; telefon, e-posta, açık adres ve banka bilgisi içermez.
- Atama geri alındığında yeni görev RPC çağrısı erişimi reddeder.

### Aşama 3 — Operasyon RPC'leri ve durum geçişleri

**İşlevler**
- Operasyon aşaması güncelleme.
- Tartım kaydı.
- Ürün kabul/red değerlendirmesi.
- İade/elden çıkarma talebi işleme.

**Bağımlılıklar**
- Aktif personel, izin ve gönderi ataması doğrulaması tamamlanmış olmalı.
- Her işlem için izin kodu ve izin verilen durum geçişleri tanımlanmalı.
- İşlem ve audit kaydı aynı transaction içinde yazılmalı.

**Önemli trigger riski**
- Mevcut `enforce_catalog_weighing()` / `calculate_shipment_weighing()` akışı Yönetici/AAL2 kontrolüyle bağlantılıdır.
- Personel tartım güncellemesini doğrudan mevcut tabloya açmak, trigger içinde beklenmedik reddedilme veya yetki yükseltme riski doğurabilir.
- Hesaplama mantığı ile rol/yetki kontrolü ayrıştırılmalı; SECURITY DEFINER yalnızca gerekli dar işlem için, sabit search_path ve açık EXECUTE grant'leriyle değerlendirilmelidir.
- Mevcut ödeme sonrası kilitleme ve tamamlanma kuralları korunmalıdır.

### Aşama 4 — Kabul edilen/reddedilen kilo ve müşteri kararı

**İşlevler**
- Talep edilen, kabul edilen ve reddedilen miktarların tutarlı kaydı.
- Müşteriye “Onaylanan Ürünler” ve “Onaylanmayan Ürünler” görünümü.
- Reddedilen ürünler için iade veya vazgeçme tercihi.

**Bağımlılıklar**
- Ürün değerlendirme veri modeli ve operasyon RPC'leri hazır olmalı.
- Toplam miktar kontrolleri ve mevcut `shipment_items` constraint'leriyle uyum sağlanmalı.
- İade kargo bedeli ve vazgeçme/mahsuplaşma iş kuralı müşteri tarafından kesinleştirilmeli.

**Açık iş kuralı**
- Kısmi iade mi, tüm reddedilen ürünlerin iadesi mi?
- Kargo ücreti nasıl hesaplanıp tahsil edilecek?
- Vazgeçilen ürünlerin bedeli/mahsuplaşması nasıl gösterilecek?
Bu kararlar olmadan tutar veya iade hesaplama kuralı kodlanmamalı.

### Aşama 5 — Sözleşme kabul kaydı

**Şema tasarım öğeleri**
- Sözleşme sürümü veya değişmez içerik hash'i.
- Kabul eden kullanıcı.
- Sunucu zamanı.
- İlgili gönderi/başvuru ile ilişki.
- Gerekirse kabul edilen metnin değişmez sürüm referansı.

**Bağımlılıklar**
- Sözleşme metni müşteri tarafından sağlanmalı ve sürümlenmelidir.
- Gönderi oluşturma RPC'si kabul kaydı olmadan ödeme adımına geçişe izin vermemeli.
- Yalnızca istemci checkbox'ına güvenilmemeli; doğrulama sunucu tarafında olmalı.

### Aşama 6 — Dekont kanıtı ve ödeme RPC'si

**Şema tasarım öğeleri**
- Dekont metadata kaydı: gönderi, storage path, yükleyen kullanıcı, sunucu `uploaded_at`; isteğe bağlı MIME, boyut ve hash.
- Ödeme yetkisi `payments.record` olarak diğer personel izinlerinden ayrı tutulur.
- Ödeme kanıtı yükleme ve `paid` işaretleme tek kontrollü sunucu akışında yürütülür.

**Bağımlılıklar**
- Personel kimliği/izin/atama sistemi tamamlanmalı.
- Storage path ve bucket politikaları yalnızca yetkili kullanıcı ve ilgili gönderi için erişim sağlamalı.
- Dekont yoksa ödeme RPC'si başarısız olmalı.
- Dekont yükleyen kişi ve ödemeyi işaretleyen kişi farklı olabilir; iki kimlik ayrı kaydedilmelidir.

**Korunacak davranış**
- Mevcut müşteri dekont görüntüleme kuralı korunur.
- Yönetici AAL2 dekont erişimi korunur.
- Personel ve ödeme yetkili personel için geniş bucket okuma izni verilmez.
- Ödeme yetkili personelin kendi yüklediği dekontu sonradan görüp göremeyeceği ayrıca kararlaştırılır.

### Aşama 7 — Yönetici ve personel arayüzleri

**Yönetici arayüzü**
- Personel ekleme/pasifleştirme.
- İzin verme/geri alma.
- Gönderi atama/değiştirme.
- Atama ve işlem geçmişi.
- Ödeme yöntemi ve dekont metadata görünümü.

**Personel arayüzü**
- Ayrı `staff.html`.
- “Görevlerim” listesi ve dar DTO.
- İzin yoksa ilgili kontrolü hiç göstermeme; ancak asıl güvenlik sunucu RPC'sinde kalır.
- Müşteri adı dışında kişisel veri göstermeme.

**Bağımlılıklar**
- RPC sözleşmeleri ve testleri tamamlanmadan arayüz entegrasyonu yapılmamalı.
- Mevcut `admin.html` Yönetici arayüzü olarak kalmalı; personel için kopyalanıp yalnızca buton saklanmamalı.

### Aşama 8 — İnsan tarafından onaylı test ve yayın kapısı

1. Yerel/test ortamında migration'lar sırayla uygulanır.
2. Her aşamanın pozitif/negatif güvenlik testleri çalıştırılır.
3. Müşteri, normal personel, ödeme personeli ve Yönetici senaryoları doğrulanır.
4. Mevcut müşteri ve Yönetici akışları regresyon testinden geçer.
5. Kod incelemesi ve müşteri kabulü alınır.
6. Ayrı ve açık kullanıcı onayı olmadan canlı migration veya deployment yapılmaz.

## 3. Bağımlılık özeti

```text
Envanter ve regresyon tabanı
        |
Personel üyeliği + sabit izinler
        |
Gönderi atama + dar görev DTO'su
        |
Operasyon RPC'leri + durum geçişleri
        |
Ürün değerlendirme / kabul-red
        |
Müşteri iade-vazgeçme kararı
        |
Sözleşme kabul kaydı ----> Gönderi oluşturma akışı
        |
Dekont metadata + ödeme RPC'si
        |
Yönetici/personel arayüzleri
        |
Test / kabul / ayrı canlı yayın onayı
```

Not: Sözleşme kabulü ve dekont akışı bazı uygulama parçalarında bağımsız geliştirilebilir; burada sıralama, mevcut gönderi oluşturma ve ödeme akışına entegrasyon riskini azaltmak için verilmiştir.

## 4. Henüz migration'a dönüştürülmemesi gereken kararlar

- Atama modelinin kullanıcı tarafından onayı.
- Personelin hangi operasyon izinlerine sahip olacağı.
- Tartım ve ürün kabul/red görevlerinin aynı kişide birleşip birleşmeyeceği.
- İade kapsamı, kargo bedeli ve vazgeçme mahsuplaşması.
- Sözleşme metni ve sürümleme yöntemi.
- Ödeme personelinin kendi yüklediği dekontu görüntüleyip görüntüleyemeyeceği.
- Personel oturumlarında AAL2 gerekip gerekmediği.

## 5. Güvenli ilerleme planı

Bir sonraki teknik çıktı, bu plana bağlı **hedef tablo/RPC sözleşmesi taslağı** olmalıdır. Bu taslakta her fonksiyonun girdisi, çıktısı, rol kontrolü, izin kodu, atama kontrolü, yazdığı tablolar ve hata koşulları gösterilir. Kullanıcı onayı olmadan SQL migration veya canlı değişiklik üretilip uygulanmaz.
