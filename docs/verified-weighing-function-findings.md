# ÇADIR OUTLET — Tartım Fonksiyonları Kaynak Doğrulaması

Tarih: 5 Aralık 2026  
Dal: `feature/customer-requested-updates`  
Durum: Salt okunur canlı kaynak incelemesi; hiçbir veritabanı değişikliği yapılmadı.

## 1. İncelenen fonksiyonların canlı tanımları

Aşağıdaki tanımlar CADIR-OUTLET Supabase projesinden `pg_get_functiondef` ile okundu:

- `public.calculate_shipment_weighing(uuid, jsonb)`
- `public.enforce_catalog_weighing()`
- `public.submit_catalog_shipment(uuid, text, jsonb)`
- `public.submit_catalog_shipment_once(uuid, uuid, text, jsonb)`
- `public.submit_photo_shipment(uuid, uuid, text, jsonb, jsonb, jsonb)`
- `private.guard_payment_reference()`

Bu inceleme yalnızca fonksiyon tanımlarını okur; müşteri kayıtlarını değiştirmez.

## 2. Doğrulanan tartım hesaplaması

### `calculate_shipment_weighing`

- Yalnızca oturum kullanıcısı mevcutsa, JWT AAL seviyesi `aal2` ise ve `business_admins` üyeliği varsa çalışır.
- İptal edilmemiş gönderiyi bulur.
- `bonus_min_kg_snapshot` NULL ise eski gönderi gerekçesiyle işlemi reddeder.
- Girdi olarak kategori kodu → sayısal kilo JSON nesnesi bekler.
- Her `shipment_items` kategorisi için kilo ister.
- Negatif, 999999 üstü veya iki ondalıktan hassas değerleri reddeder.
- JSON kategori sayısının gönderideki kategori sayısıyla eşleşmesini denetler.
- `actual_kg` değerini tüm kategori kilolarının toplamı olarak hesaplar.
- `approved_amount` değerini kategori kilosu × mevcut `shipment_items.unit_price` toplamı ve bonus üzerinden hesaplar.
- Bonus eşiğini toplam girilen kilo ile karşılaştırır.

### `enforce_catalog_weighing` trigger fonksiyonu

- Gönderinin bonus snapshot'ı NULL ise yeni hesaplama yolunu atlar.
- `actual_items` doluysa `calculate_shipment_weighing` çağırır ve `actual_kg` ile `approved_amount` alanlarını sonuçtan yazar.
- `actual_items` yokken aşama `weighed` / `completed`, ödeme `paid` veya kilo/tutar alanları doluysa işlemi reddeder.
- Ödenmiş kayıtta `actual_items` değişikliğini reddeder; ödenmiş kaydın diğer güncellemelerinde tartım hesaplamasını atlar.

## 3. Uygulama açısından kesin sonuçlar

1. Mevcut hesaplama fonksiyonu personel tartımı için kullanılamaz: AAL2 + `business_admins` kontrolü personeli dışarıda bırakır.
2. Sadece personel için `shipment_operations` UPDATE izni açmak yeterli değildir; trigger aynı admin-only fonksiyonu çağırabilir.
3. Yeni kabul/red alanlarını istemci tarafında hesaplamak güvenli değildir. Sunucuda ayrı yetkilendirilmiş bir işlem sözleşmesi gerekir.
4. Mevcut hesaplama fonksiyonu tüm girilen kategori kilolarını ücretlendirir ve bonusu bu toplam üzerinden değerlendirir. Bu davranışın kabul edilen kilo esaslı yeni ticari kuralla aynı olduğu varsayılamaz.
5. `actual_items` mevcut kodda kategori bazlı gerçekleşen kilo olarak kullanılıyor; bu alanın tarihsel iş anlamının “ölçülen toplam” mı yoksa “kabul edilen kilo” mu olduğu fonksiyon tanımından tek başına kanıtlanamaz.
6. `bonus_min_kg_snapshot` NULL olan eski gönderiler mevcut fonksiyonla yeniden tartılamaz; eski kayıtlar için ayrı geçiş/uyumluluk kuralı gerekir.

## 4. Gönderi oluşturma akışıyla ilişki

- `submit_photo_shipment`, kullanıcı kimliğini `auth.uid()` üzerinden alır.
- İstek anahtarı, adres, ödeme yöntemi, kategori kalemleri, fotoğraf adetleri ve fotoğraf yollarını idempotency payload'ına bağlar.
- Kategori anahtarlarının ürün, adet ve fotoğraf JSON nesnelerinde eşleşmesini denetler.
- Fotoğrafların kullanıcı/istek/kategori prefix'i altında ve `garment-photos` bucket'ında var olduğunu doğrular.
- Sonra `submit_catalog_shipment` çağırır, fotoğraf metadata satırlarını yazar ve request kaydına gönderi ID'sini bağlar.
- Mevcut imzada sözleşme sürümü/hash'i veya kabul kanıtı parametresi yoktur. Sözleşme zorunluluğu yalnızca arayüz checkbox'ı eklenerek güvenli hale gelmez; sunucu tarafındaki oluşturma transaction'ına bağlanmalıdır.

## 5. Uygulama öncesi blokajlar

- [ ] `actual_items` için geçmiş kayıtların anlamı ve eski kayıt uyumluluğu doğrulanmalı.
- [ ] Tek doğruluk kaynağı kararı verilmeli: yeni tartım satırları mı, mevcut JSONB mi?
- [ ] Kabul edilen kilo üzerinden fiyatlama ve bonus eşiği ticari olarak onaylanmalı.
- [ ] Personel tartımı için admin-only fonksiyonu tetikleyen mevcut yol ayrıştırılmalı; doğrudan tablo yazma açılmamalı.
- [ ] İzole test ortamında RLS, trigger, yetki ve idempotency testleri hazırlanmalı.

## 6. Güvenlik sınırı

Bu doğrulama sırasında:
- SQL yalnızca SELECT/metadata okuması yaptı.
- Hiçbir tablo, fonksiyon, trigger, RLS veya Storage policy değiştirilmedi.
- Migration uygulanmadı.
- GitHub'da yalnızca bu inceleme belgesi feature branch'e eklenebilir; canlı veritabanı ve `main` dalı kapsam dışıdır.
