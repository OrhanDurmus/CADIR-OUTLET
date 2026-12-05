# Dosya Bazında Uygulama Planı ve Test Eşleştirmesi

> Durum: Uygulama planı. Henüz uygulama kodu değiştirilmedi. Bu belge, kaynak dosyaların mevcut akışına göre hazırlanmıştır. SQL migration, canlı Supabase değişikliği ve deploy değildir.

## 1. Kesinleşen müşteri kişisel verisi erişim kuralı

- Normal personel, müşteriyle ilgili yalnızca **ad ve soyad** bilgilerini görebilir.
- Telefon numarası, e-posta, açık adres, kimlik bilgisi ve diğer kişisel/iletişim bilgileri yalnızca Yönetici tarafından görüntülenebilir.
- Bu kural sadece ekrandaki alanları gizlemekle sağlanamaz. Personel için kullanılan sorgu/RPC yanıtı bu alanları hiç döndürmemelidir.
- Personel export, arama sonuçları, detay penceresi, bildirim payload'ı veya tarayıcı ağ yanıtından bu kişisel bilgileri çıkaramamalıdır.
- Ödeme yetkisi olan personel de bu kişisel veri kuralının dışına çıkmaz; ödeme izni müşteri iletişim bilgilerine erişim sağlamaz.
- Müşteri kendi hesap ve gönderi akışında kendi iletişim/adres bilgilerini mevcut işlevler için kullanmaya devam eder.
- Yönetici müşteri iletişim bilgilerini mevcut Yönetici + AAL2 kontrolüyle görüntüleyebilir.

## 2. Kaynak dosyaları ve değişiklik alanları

### index.html — müşteri uygulaması

Mevcut kaynak incelemesinde müşteri akışı fotoğraf yükleme sonrasında submit_photo_shipment RPC'sini çağırıyor; sözleşme kabulü henüz RPC parametrelerinde bulunmuyor. Sipariş listesi nested shipment_items(*) ve shipment_operations(*) verisi yüklüyor. Müşteri dekont görüntüleme davranışı mevcut.

Planlanan işler:
1. Gönderi oluşturma aşamasına zorunlu sözleşme onayı ekle.
2. Aktif sözleşme sürüm/hash kabulini sunucu RPC'sine bağla; istemci checkbox'ına tek başına güvenme.
3. Gönderi detayına kabul edilen/onaylanmayan ürün sekmelerini ekle.
4. Müşterinin reddedilen ürünler için iade/feragat karar akışını ekle.
5. UUID yerine insan tarafından okunabilir gönderi kodu ve anlaşılır geçmiş göster.
6. Mevcut müşteri dekont görüntüleme ve kendi iletişim bilgilerini kullanma akışını regresyon testleriyle koru.

Güvenlik:
- Müşteri yalnızca kendi gönderi, değerlendirme, sözleşme kabulü, iade kararı ve dekont verisini okuyabilir.
- Her RPC'de auth.uid() üzerinden sahiplik kontrol edilir; gönderi ID'si istemciden gelse de tek başına yetki sayılmaz.

### admin.html — Yönetici ve personel arayüzü

Mevcut Yönetici sayfası nested shipment verisi yüklüyor; tartım ve ödeme alanlarını düzenliyor; shipment_operations üzerinde doğrudan INSERT/UPDATE yapıyor. Dekont şu anda ödeme paid olduktan sonra görünen alandan yükleniyor.

Planlanan işler:
1. Kategori bazında beyan edilen kg, değerlendirilen toplam kg, kabul kg ve ret kg alanlarını göster.
2. Müşteri detayında ödeme yöntemi etiketini göster.
3. Dekont yükleme adımını ödeme kaydetme öncesine taşı; dosya yüklenmeden paid kaydı mümkün olmasın.
4. Dekont yükleme ve paid işaretleme aynı yetkili kişinin tek akışında olsun; ikinci kullanıcı/ikinci onay gerektirme.
5. Personel arayüzünü Yönetici arayüzünden ayrı yetki ve veri kapsamıyla sun. İstemci tarafı rol kontrolü tek güvenlik katmanı olamaz.
6. Normal personel müşteri ad/soyadını görebilir; telefon/e-posta/adres ve diğer kişisel veriler hiçbir personel DTO'sunda bulunmaz.
7. Ödeme yetkili personel yalnızca payments.record izniyle dekont yükleyip ödeme kaydedebilir; bu izin müşteri kişisel verilerini veya genel finansal tabloları açmaz.
8. “Gönderiyi Güncelle” ve benzeri işlem düğmeleri sunucu koşullarını yansıtır; asıl engel yine RPC/DB tarafında uygulanır.

### Supabase SQL / RPC / RLS / Storage

Bu değişiklikler HTML dosyalarına yalnızca UI ekleyerek güvenli hale getirilemez.

Planlanan backend bileşenleri:
- Personel üyeliği, atama ve izin kayıtları.
- Müşteri değerlendirme, iade/feragat ve sözleşme kabul tabloları.
- Dekont metadata kaydı ve dosya varlığı doğrulayan ödeme kaydetme RPC'si.
- Müşteri, Yönetici ve personel için farklı dar DTO/RPC yüzeyleri.
- Personel müşteri verisi DTO'sunda yalnızca ad ve soyad alanları (mevcut gerçek kolon adları doğrulanarak).
- Yönetici iletişim verisi erişimi için mevcut AAL2 + yönetici doğrulaması.
- Storage policy'lerinde müşteri sahipliği, Yönetici erişimi ve personel dekont önizleme sınırları.
- Mevcut tartım hesaplama ve trigger korumalarının güvenli refactor'u.

Önemli: Gerçek kolon adları ve mevcut RPC imzaları migration yazılmadan önce canlı olmayan doğrulama ortamında tekrar introspection ile teyit edilmeli. Bu belgede örneklenen alan adları şema doğrulanmadan migration'a kopyalanmamalı.

## 3. Uygulama sırası ve bağımlılıklar

1. **Şema ve yetki envanteri:** customer/profile/address kolonları, tüm GRANT'ler, RLS, RPC imzaları, Storage policy'leri yeniden doğrula.
2. **Rol ve personel veri modeli:** staff üyeliği, atama, sabit izinler. Varsayılan izinler en az ayrıcalık ilkesine göre kapalı.
3. **Personel DTO izolasyonu:** personel endpoint'lerinde ad/soyad dışındaki müşteri kişisel verilerini döndürmeyen veri katmanı; negatif testler.
4. **Tartım/değerlendirme:** değerlendirme tabloları ve Yönetici RPC'si; kabul/ret eşitlik kontrolleri.
5. **İade/feragat:** müşteri karar RPC'si, Yönetici işleme RPC'si ve durum geçmişi.
6. **Sözleşme:** sürüm ve kabul kaydı, gönderi oluşturma RPC'sinde zorunlu kontrol.
7. **Dekont/ödeme:** Storage upload, metadata ve tek akışta paid kaydeden güvenli RPC.
8. **UI:** önce Yönetici/personel arayüzü, sonra müşteri görünümü; tümü yeni RPC DTO'larına bağlanır.
9. **Eski kayıt ve regresyon:** mevcut dekontlar, eski gönderiler, mevcut müşteri akışları.
10. **Staging doğrulama:** negatif güvenlik testleri, eşzamanlılık, idempotency, mobil ekran ve uçtan uca testler.
11. **Ayrı açık onay:** staging migration/deploy ve daha sonra Production geçişi ayrı kararlar olarak alınır.

## 4. Dosya ve katman bazlı test eşleştirmesi

| Alan | Test | Başarı koşulu |
|---|---|---|
| Personel DTO/RPC | Personel gönderi listesini açar | Müşteri adı ve soyadı görünür; telefon/e-posta/adres yanıt içinde yok |
| Personel arama/export | Listeyi arar ve dışa aktarır | Kişisel iletişim bilgileri hiçbir payload/export içinde yok |
| Ödeme personeli | Ödeme yetkili personel dekont yükler | Yalnızca izinli gönderi için yükleme yapılır |
| Ödeme personeli | Dekont olmadan paid denemesi | Sunucu reddeder |
| Ödeme personeli | Dekont yükleyip aynı akışta paid işaretler | Tek kullanıcı, tek akış başarılı; uploader ve paid actor/timestamp kaydı oluşur |
| Müşteri | Başka gönderi ID'si ile veri çağırır | Sahiplik kontrolü reddeder |
| Müşteri | Sözleşmeyi kabul etmeden gönderir | RPC reddeder |
| Müşteri | Kabul/red sekmesini açar | Yalnızca kendi gönderisinin kg değerleri görünür |
| Yönetici | Müşteri detayını açar | Yetkili Yönetici telefon/e-posta/adres gibi gerekli kişisel bilgileri görebilir |
| Yönetici | AAL1 oturumla korumalı veriyi ister | Reddedilir; AAL2 zorunlu |
| Eski müşteri dekontu | Önceden ödenmiş gönderiyi açar | Mevcut dekont görünürlüğü bozulmaz |
| Tartım | Kabul + ret kg tutarsız gönderilir | DB/RPC reddeder |
| Ödeme | Eşzamanlı iki paid çağrısı | Çift kayıt/çift audit oluşmaz |

## 5. Açık kararlar

- Personel hangi operasyon görevlerine sahip olacak ve gönderi ataması nasıl yapılacak?
- Ödeme yetkili personel yalnızca yüklediği dekontu önizleyebilir; başka personelin dekontunu görme yetkisi varsayılan kapalı. Bu varsayılanı değiştirmek için ayrıca karar gerekir.
- Kabul edilen kg'nin ödeme tutarına etkisi.
- Kısmi iade, iade iptali ve feragat karşılığı ödeme/mahsup.
- Sözleşme nihai metni ve sürüm/yürürlük tarihi.

## 6. Değişiklik yapılmayan alanlar

- main dalı.
- Production ve canlı Supabase verisi/şeması.
- Canlı Storage policy'leri.
- Yayındaki uygulama.
- Gerçek müşteri kayıtlarıyla test.

Bu planın commit edilmesi yalnızca dokümantasyon değişikliğidir.
