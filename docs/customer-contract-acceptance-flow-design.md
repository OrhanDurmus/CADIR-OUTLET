# ÇADIR OUTLET — Müşteri Sözleşme Kabulü ve Gönderi Oluşturma Akışı

Tarih: 5 Aralık 2026  
Dal: `feature/customer-requested-updates`  
Durum: Kaynak incelemesi ve hedef tasarım; uygulama kodu/migration değildir.

## 1. Mevcut müşteri akışında doğrulanan sıra

İncelenen `index.html` kaynak kodunda müşteri akışı şu şekilde:

1. Müşteri kategori ve tahmini kg girer.
2. Kıyafet başına fotoğraf sayısını belirler ve fotoğrafları seçer/çeker.
3. Ödeme yöntemini seçer; gerekiyorsa banka hesabı kontrol edilir.
4. `submitOrder()` içinde müşteri oturumu, ödeme yöntemi, gönderim ayarları ve fotoğraf sayıları kontrol edilir.
5. Fotoğraflar `garment-photos` private bucket'ına `user_id/request_id/category/photo_id.jpg` yolu ile yüklenir.
6. Ardından `submit_photo_shipment` RPC'si şu parametrelerle çağrılır: `p_request`, `p_address`, `p_payment`, `p_items`, `p_counts`, `p_photos`.
7. Başarılı çağrıdan sonra yerel idempotency anahtarı temizlenir, taslak fotoğraflar silinir ve gönderi listesi açılır.

Mevcut istemci payload'ında sözleşme sürümü veya kabul kaydı yoktur. Müşterinin profilindeki KVKK, gizlilik ve kullanım koşulları metinleri ayrı içerik alanlarıdır; bunlar gönderi oluşturma anında alınan özel sözleşme kabulünün yerine geçmiş kabul edilmemelidir.

## 2. Hedef: iki katmanlı kabul

Sözleşme kabulü hem arayüzde görünür hem de sunucuda zorunlu olmalıdır.

### Arayüz katmanı

- Güncel sözleşme metni müşteriye tam olarak gösterilir.
- Sözleşme sürümü ve yürürlük bilgisi metinle birlikte görünür.
- Ayrı, başlangıçta işaretli olmayan onay kutusu bulunur.
- Müşteri onaylamadan gönderi oluşturma düğmesi etkinleştirilmez.
- Onay kutusu, sözleşmenin kendisinin yerine geçen genel bir “devam ediyorum” ifadesi olmamalıdır.
- Müşteri sözleşmeyi açıp okuyabilmeli; mobil ekranda metin kesilmemelidir.

Arayüz kontrolü kullanıcı deneyimi içindir; güvenlik kontrolü değildir.

### Sunucu katmanı

- Sunucu etkin sözleşme kaydını kendisi bulur.
- Gönderi oluşturma transaction'ında kabul kaydı zorunlu tutulur.
- İstemcinin gönderdiği sözleşme metni, sürümü veya hash'i doğru kabul edilmez.
- Sunucu, kabul edilen etkin sözleşmenin sürüm/hash değerini kendi kaynağından belirler.
- Kabul kaydı ile gönderi kaydı aynı DB transaction sınırında oluşturulur.
- Kabul bulunmuyorsa veya sözleşme artık etkin değilse gönderi oluşturulmaz.

## 3. Önerilen kullanıcı deneyimi ve işlem sırası

Önerilen yeni sıra:

1. Kategori/kg ve fotoğraf hazırlığı mevcut biçimde tamamlanır.
2. Ödeme yöntemi ve adres seçimi yapılır.
3. Sunucu etkin sözleşme özetini ve metnini döndüren salt-okunur bir endpoint/RPC sağlar.
4. Müşteri sözleşmenin tamamını görüntüler ve açık onay verir.
5. Onay, gönderi taslağı/idempotency anahtarıyla ilişkilendirilir.
6. Fotoğraflar yüklenir.
7. `submit_photo_shipment` genişletilmiş sözleşmesi çağrılır; sunucu sözleşmenin hâlâ etkin olduğunu ve kabulün geçerli olduğunu yeniden doğrular.
8. Gönderi, fotoğraf metadata kayıtları ve sözleşme kabul kanıtı transaction içinde kaydedilir.
9. Başarı yanıtından sonra istemci idempotency taslağını ve geçici kabul state'ini temizler.

**Önemli:** Fotoğraf yüklemesinden önce sözleşme gösterilmesi, kabul edilmeyen kullanıcıda gereksiz Storage yüklemesini azaltır. Ancak arayüzde kabul edilmiş olması tek başına yeterli değildir; RPC çağrısı sırasında sunucu son kontrolü yapar.

## 4. RPC sözleşmesi için hedef parametreler

Mevcut fonksiyonun adı korunarak geriye dönük kontrollü genişletme değerlendirilebilir:

`submit_photo_shipment(`
- `p_request uuid`
- `p_address uuid`
- `p_payment text`
- `p_items jsonb`
- `p_counts jsonb`
- `p_photos jsonb`
- `p_contract_acceptance_id uuid` veya sunucu tarafından doğrulanabilen eşdeğer kabul token'ı
`)`

Parametre şekli nihai migration öncesinde Supabase fonksiyon gövdesi, mevcut çağıranlar ve Postgres fonksiyon overload davranışıyla doğrulanmalıdır. Sadece yeni parametre ekleyip eski imzayı açık bırakmak, sözleşmesiz eski çağrı yolunu istemeden kullanılabilir bırakabilir.

### Sunucu doğrulama sırası

1. `auth.uid()` var mı?
2. Request idempotency kaydı daha önce tamamlandı mı?
3. Etkin sözleşme var mı?
4. Kabul kanıtı mevcut kullanıcıya ve aynı request'e mi ait?
5. Kabul edilen sürüm/hash, o request için sunucunun sunduğu sürüm/hash ile eşleşiyor mu?
6. Sözleşme, gönderi oluşturma anında hâlâ yürürlükte mi?
7. Adres sahipliği, ödeme yöntemi, kategori/limit, fotoğraf sayısı ve Storage object kontrolleri geçerli mi?
8. Gönderi, fotoğraf metadata kayıtları, request sonucu ve sözleşme kabulü tek DB transaction'ında oluşturulur.

Herhangi bir kontrol başarısız olursa DB tarafında kısmi gönderi veya kabul kaydı kalmamalıdır.

## 5. Sözleşme kabul kaydında saklanacak kanıt

Önerilen `shipment_contract_acceptances` alanları:

| Alan | Amaç |
|---|---|
| `id` | Kabul kaydı kimliği |
| `shipment_id` | Oluşan gönderi |
| `user_id` | Kabul eden müşteri |
| `contract_version` | Sunucudaki sürüm etiketi |
| `contract_hash` | Kabul edilen metnin kriptografik özeti |
| `accepted_at` | DB sunucu zamanı |
| `request_id` | İdempotency/request ilişkisi |

Kabul anındaki metin sonradan düzenlenebilir tek bir alandan okunmamalıdır. Sürümlü, değiştirilemez sözleşme kayıtları tutulmalı; hash, sunucuda sabit kodlanmış veya güvenilir sürüm kaynağındaki tam metin üzerinden hesaplanmalıdır. Hash algoritması ve metin normalizasyonu uygulama öncesi belgelenmelidir.

IP adresi, cihaz parmak izi veya gereksiz kişisel veri eklenmesi varsayılan değildir; böyle bir ihtiyaç ayrıca hukuki ve güvenlik değerlendirmesi gerektirir.

## 6. İdempotency ve başarısız yüklemeler

Mevcut istemci `cadir-pending-request:<user_id>` anahtarı altında request UUID ve payload signature saklıyor; Storage path'leri bu request UUID ile ilişkilendiriliyor.

Yeni sözleşme kabulü:
- Aynı request için aynı sözleşme kabulü tekrar kullanıldığında çift kayıt oluşturmamalı.
- Aynı request farklı sözleşme sürümü veya farklı payload ile gönderilirse güvenli şekilde reddedilmeli ya da yeni request gerektirmeli.
- RPC başarıyla tamamlanıp istemci yanıtı alamazsa tekrar çağrı aynı gönderiyi döndürmeli.
- Sözleşme doğrulaması başarısız olduğunda önceden yüklenmiş fotoğraflar orphan kalabilir. Bu nedenle yükleme öncesi sözleşme kontrolü ve request prefix'i bazında temizleme/yeniden deneme tasarlanmalı.
- Storage ve DB transaction atomik değildir; yükleme başarılı, RPC başarısız senaryosu ayrı temizleme iş akışı gerektirir.

## 7. Mevcut akışta korunması gerekenler

- `submit_photo_shipment` içindeki kullanıcı kimliği ve adres sahipliği kontrolleri.
- Request idempotency ve farklı payload çakışma kontrolü.
- Kategori, minimum/maksimum kg ve ödeme yöntemi doğrulamaları.
- Her kategori için fotoğraf sayısı ve object path doğrulaması.
- `garment-photos` private bucket ve kullanıcı/request prefix kuralı.
- Müşteri sipariş listesi, detay, iptal (yalnızca mevcut izin verilen aşamada) ve fotoğraf geçmişi.
- Eski gönderiler için geriye dönük sözleşme kabul kaydı uydurulmaması.

## 8. Sözleşme metni gelmeden kapatılamayacak noktalar

İş sahibi tarafından hâlâ sağlanması gerekenler:
- Nihai sözleşme metni
- Sözleşme sürüm adı/numarası
- Yürürlük tarihi
- Eski sözleşme kabul eden müşterinin yeni gönderide yeniden onay verip vermeyeceği
- Metin değiştiğinde eski taslakların nasıl ele alınacağı

Bu içerik olmadan uygulama içinde örnek/uydurma hukuki metin oluşturulmamalı. Mevcut KVKK, gizlilik ve kullanım koşulları alanlarının sözleşme metni olduğu varsayılmamalıdır.

## 9. Kabul testleri

| Test | Beklenen sonuç |
|---|---|
| Müşteri sözleşmeyi kabul etmeden gönderi oluşturur | UI engeller; doğrudan RPC çağrısı da sunucuda reddedilir |
| Müşteri eski sürümü kabul etmiş, yeni sürüm etkin | Yeni gönderi için etkin sürüm kabulü istenir |
| Kabul token'ı başka kullanıcıya ait | Reddedilir |
| Kabul token'ı başka request'e ait | Reddedilir |
| İstemci sahte sürüm/hash gönderir | Sunucu istemci değerini esas almaz; reddeder |
| Aynı request ve aynı payload tekrar gönderilir | Aynı gönderi ID'si döner; çift kayıt oluşmaz |
| Aynı request farklı sözleşme/payload ile gönderilir | Idempotency conflict |
| Fotoğraf yüklemesi tamamlanır, RPC başarısız olur | Kısmi DB kaydı yok; orphan Storage temizliği/yeniden deneme güvenli |
| Sözleşme metni sürümlenir | Eski kabul kanıtı eski hash ile okunabilir kalır |
| Eski gönderi açılır | Geriye dönük kabul kaydı uydurulmaz |

## 10. Sonuç

Mevcut müşteri akışı sözleşme kabulü olmadan fotoğrafları Storage'a yükleyip ardından `submit_photo_shipment` çağırıyor. En güvenli entegrasyon, müşteriye etkin sözleşmeyi fotoğraf yüklemesinden önce göstermek; kabulü request'e bağlamak; gönderi oluşturma RPC'sinde sunucu tarafında tekrar doğrulamak ve kabul kanıtını gönderiyle aynı DB transaction'ında kaydetmektir.

Bu belge tasarımdır. `index.html`, Supabase fonksiyonları, tablolar, Storage policy'leri veya canlı müşteri verileri değiştirilmemiştir.
