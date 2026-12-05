# Kaynak Kod Akış İncelemesi — Müşteri ve Yönetici

Branch: `feature/customer-requested-updates`
İnceleme türü: yalnızca GitHub kaynak dosyalarını okuma; kod değişikliği yok.

## Müşteri tarafı (`index.html`)
1. Gönderi oluşturma sırası: kategori/kilo seçimi → fotoğraf ekleme → ödeme yöntemi seçimi → gönderim.
2. Fotoğraflar `garment-photos` bucket'ına `user_id/request_id/category/photo_id.jpg` yolu ile yükleniyor.
3. Sonra `submit_photo_shipment` RPC'si `p_request,p_address,p_payment,p_items,p_counts,p_photos` argümanlarıyla çağrılıyor.
4. Request idempotency imzası istemcide localStorage'da tutuluyor; imza adres, ödeme yöntemi, kategori miktarları, fotoğraf adetleri ve fotoğraf kimliklerinden oluşuyor.
5. Sözleşme onayı henüz bu imzanın veya RPC parametrelerinin parçası değil. Güvenli değişiklik yalnızca butonu disable etmek değil; RPC tarafında aktif sözleşme sürümünü ve kabulü doğrulamak olmalı.
6. Sipariş listesi `shipments.select('*,shipment_items(*),shipment_operations(*)')` ile çekiliyor; mevcut ödeme alanları ve tüm shipment_operations satırı müşteri istemcisine geliyor.
7. Gönderi detayında durum zaman çizelgesi, ödeme referansı/notu ve müşteri dekont indirme işlevi bulunuyor.
8. Yeni onay/red sekmeleri için müşteri DTO'su veya yeni ilişkili tablo sorgusu eklenmeli; ödeme alanları bozulmadan kalmalı.
9. Müşteri teknik UUID gösterimi için ilgili detay görünümünün render bölümü ayrıca incelenmeli; bu turda yalnızca order data mapper ve detail route akışı doğrulandı.

## Yönetici tarafı (`admin.html`)
1. Gönderiler `shipments` ile nested `shipment_items(*)` ve `shipment_operations(*)` sorgusuyla toplu yükleniyor.
2. Gönderi formu stage, tracking_number, actual_kg, approved_amount, payment_status, payment_reference, payment_note ve photo_retention_hold alanlarını yönetiyor.
3. Bonus snapshot bulunan kayıtlarda kategori bazlı actual_items giriliyor ve `calculate_shipment_weighing` RPC'si çağrılarak actual_kg/approved_amount hesaplanıyor.
4. Ödeme paid yapılırken actual_kg ve approved_amount zorunlu tutuluyor.
5. Dekont alanı ödeme durumu paid olduğunda gösteriliyor. `payment-receipts` içinde gönderi klasörü listeleniyor; `receipt` dosyası indirilip yoksa yükleniyor.
6. İstemci kodunda yükleyen kullanıcıyı ve yükleme zamanını ayrı bir metadata kaydına yazan bir işlem görünmüyor. Bunu yalnızca dosya yolundan çıkarmak güvenilir değil.
7. Yönetici ekranı şu anda doğrudan `shipment_operations` INSERT/UPDATE yapıyor; yeni kanıt şartı ve ödeme yetkili Staff için güvenli sunucu RPC katmanı gerekiyor.

## Uygulama sırası ve kritik teknik bağımlılıklar
1. Sözleşme: contract version/acceptance kaydı + submit RPC doğrulaması + idempotency payload uyumu.
2. Tartım: assessment satırları, kategori bazlı accepted/rejected kg, mevcut weighing calculator ve bonus kurallarıyla tek kaynakta uzlaşma.
3. Ödeme kanıtı: upload metadata + authenticated uploader + server timestamp + Storage policy; payment status update tek güvenli işlem.
4. Personel: özel payment permission + RPC allowlist; doğrudan shipment_operations finansal tablo erişimi verilmez.
5. İade: müşteri karar kaydı, durum geçmişi, kargo ücreti bilgilendirmesi.
6. Müşteri detay UI ve yönetici UI.

## Bu aşamada yapılmayanlar
- Uygulama dosyaları değiştirilmedi.
- Migration oluşturulmadı veya çalıştırılmadı.
- Supabase canlı şeması/politikaları değiştirilmedi.
- Yayın/deploy yapılmadı.
- Açık iş kuralları varsayımla kapatılmadı.
