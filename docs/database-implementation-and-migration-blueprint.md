# ÇADIR OUTLET — Veritabanı Uygulama ve Migration Blueprint'i

> Tarih: 6 Aralık 2026  
> Dal: `feature/customer-requested-updates`  
> Durum: Migration hazırlık planı; çalıştırılabilir SQL değildir.  
> Kapsam: Mevcut Supabase şemasına göre bağımlılık sırası, güvenli genişletme, veri uyumluluğu, trigger geçişi ve geri dönüş yaklaşımı.

## 1. Amaç ve değişmezler

Bu belge, daha önce hazırlanan hedef veri modeli, tartım tek doğruluk kaynağı, RPC/Storage güvenlik sözleşmesi ve migration bağımlılık planını tek uygulama blueprint'inde birleştirir.

Değişmezler:
- `main`, Production ve canlı Supabase bu çalışma kapsamında değiştirilmez.
- Migration dosyaları henüz oluşturulmaz veya çalıştırılmaz.
- Mevcut gönderi, müşteri, fotoğraf, ödeme ve Yönetici AAL2 akışları korunur.
- Eski tartım kayıtlarının anlamı değiştirilmez; kabul/red kiloları geçmişe dönük tahmin edilmez.
- Personel hassas tablolara doğrudan geniş SELECT/UPDATE almaz.
- Müşteri ad-soyadını görebilir; telefon, e-posta ve açık adresi göremez. Ödeme izni bu sınırı genişletmez.
- Dekont yüklenmeden `paid` yapılamaz. Dekontu yükleyen ve ödemeyi işaretleyen kişiler farklı olabilir; iki aktör ayrı kaydedilir.
- İş kararları kesinleşmeden fiyat, bonus, iade ve sözleşme kuralları varsayımla kodlanmaz.

## 2. Kaynakta doğrulanmış başlangıç durumu

### 2.1 Mevcut tartım ve ödeme yolu

- `shipment_operations.actual_items` Yönetici ekranında kategori bazlı tartım girdisidir.
- `actual_kg` müşteri detayında, Yönetici istatistiklerinde ve geçmiş özetlerinde gerçek tartım toplamı olarak kullanılır.
- `approved_amount` müşteri kesin ödeme görünümünde, finans raporlarında, ödemeler listesinde ve CSV'de kullanılır.
- `payment_status` müşteri ödeme durumunu ve paid sonrası dekont görünürlüğünü etkiler.
- `calculate_shipment_weighing` AAL2 + `business_admins` kontrolü yapar; kategori kilolarını ücretlendirir ve bonus eşiğini girilen toplam kilo üzerinden değerlendirir.
- `enforce_catalog_weighing` trigger'ı `actual_items` doluysa mevcut hesaplama fonksiyonunu çağırır.
- Paid kilidi, ödeme referansı koruması ve `paid_at` zaman trigger'ı mevcut davranışın parçasıdır.
- Eski gönderilerde `bonus_min_kg_snapshot` NULL olabilir; mevcut hesaplama fonksiyonu bu eski kayıtları yeniden tartamaz.

### 2.2 Kritik mevcut Storage çelişkisi

Mevcut `receipt_admin_upload` policy'si ödeme `paid` olduktan sonra yüklemeye izin verir. Yeni gereksinim proof-first olduğundan hedef politikada bu koşul değişmelidir. Ancak yeni upload intent, metadata ve paid RPC'si birlikte hazır olmadan mevcut policy değiştirilmemelidir.

## 3. Önerilen migration paketleri

Migration'lar bağımsız, küçük ve bir öncekinin doğrulama kapısı geçmeden ilerlemeyecek şekilde ayrılmalıdır. Aşağıdaki sıra bir blueprint'tir; dosya isimleri/timestamp'leri veya SQL içeriği üretmez.

### Paket 0 — Başlangıç snapshot'ı ve regresyon tabanı

**Amaç:** Tasarımın dayandığı canlı metadata'nın migration öncesinde hâlâ doğru olduğunu doğrulamak.

Kapsam:
- Tablo/kolon/constraint/index envanteri.
- RLS etkinliği, policy tanımları, tablo/kolon grant'leri.
- Fonksiyon tanımları, SECURITY INVOKER/DEFINER, owner, search_path ve EXECUTE ACL.
- Trigger sırası ve fonksiyon bağımlılıkları.
- Storage bucket limitleri, MIME allowlist ve policy'ler.
- Müşteri gönderi oluşturma, Yönetici AAL2, mevcut tartım, paid kilidi ve müşteri dekont okuma regresyon tabanı.

**Çıkış kapısı:** Snapshot ile önceki denetim arasında fark varsa hedef tasarım güncellenir; eski snapshot'a dayanarak migration yazılmaz.

### Paket 1 — Personel üyeliği ve izin altyapısı

**Hedef yapılar:** personel üyeliği ve izin grant geçmişi.

Kapsam:
- Auth kullanıcısına bağlı üyelik.
- Aktif/pasif/iptal durumları.
- Sabit izin anahtarı allowlist'i.
- İzin veren/geri alan Yönetici ve sunucu zamanları.
- Aynı kullanıcı/izin için eşzamanlı mükerrer aktif kayıtları engelleyen kısıtlar.
- RLS ve grant: personel kendi hassas izin tablolarını doğrudan yönetemez; Yönetici işlemleri AAL2 RPC üzerinden yürür.

**Güvenlik kapısı:** Varsayılan olarak hiçbir yeni personelde `payments.record` izni bulunmaz. Personel `business_admins` tablosuna eklenmez. Yetki her RPC'de DB'den tekrar kontrol edilir.

### Paket 2 — Gönderi atama ve dar görev DTO'su

**Hedef yapılar:** gönderi-personel atama geçmişi ve görev okuma RPC'leri.

Kapsam:
- Atayan Yönetici, atanan üyelik, atanma/bitiş zamanı ve durum geçmişi.
- Tek aktif sorumlu atama önerisi ancak iş sahibi onayından sonra constraint'e dönüştürülür.
- Yönetici atama/iptal RPC'leri.
- Personel görev listesi ve detay RPC'leri; yalnızca atanmış gönderi.
- DTO'da müşteri `full_name`, insan-okur gönderi kodu, gerekli ürün/kategori ve operasyon alanları.

**Güvenlik kapısı:** Personel için `profiles`, `addresses`, `shipments`, `shipment_operations` doğrudan SELECT/UPDATE açılmaz. Telefon/e-posta/açık adres/IBAN/ödeme notu/dekont URL'si DTO'da bulunmaz. Atama iptalinden sonraki ilk RPC çağrısı reddedilir.

### Paket 3 — Tartım modeli ve sürümlü uyumluluk

**Hedef yapılar:** kategori bazlı tartım satırları, değerlendirme sürümü/revision ve idempotency/audit desteği.

Önerilen yeni tartım satırı:
- Gönderi ve kategori referansı.
- Müşterinin beyan ettiği kilo snapshot'ı.
- Ölçülen, kabul edilen ve reddedilen kilo.
- Sunucu kaynaklı birim fiyat snapshot'ı.
- İş kuralı onaylandıktan sonra sunucunun hesapladığı kabul tutarı.
- Kaydeden personel, sunucu zamanı ve revision.

Zorunlu kural:
`measured_kg = accepted_kg + rejected_kg`

Geçiş yaklaşımı:
1. Eski kayıtlar `legacy` semantiğinde kalır.
2. Yeni kayıtlar ayrı bir `split_weighing_v1` benzeri sürüm işaretiyle tanımlanır.
3. Eski `actual_items`, `actual_kg` ve `approved_amount` değerleri geçmiş için korunur.
4. Eski satırlara accepted/rejected değerleri tahmin edilerek doldurulmaz.
5. Yeni sürümlü gönderilerde yeni tartım satırları tek yazılabilir doğruluk kaynağıdır.
6. Gerekli uyumluluk özetleri aynı transaction içinde sunucu tarafından üretilir; eski Yönetici formu yeni sürümlü gönderide `actual_items` yazamaz.
7. Rapor/DTO yeni sürümde ölçülen/kabul/red alanlarını açıkça kullanır; eski kayıtta mevcut alanları eski anlamlarıyla okur.

**Trigger geçişi zorunluluğu:** Yeni sürümlü kayıt eski `enforce_catalog_weighing` → `calculate_shipment_weighing` admin-only yoluna tekrar sokulmamalıdır. Eski sürümlü kayıtların mevcut yolu korunmalıdır. Trigger ayrımı ve fonksiyon çağrı zinciri staging'de test edilmeden personel tartım yazma RPC'si açılmaz.

**Blokaj:** Kabul edilen kilo üzerinden ödeme ve bonus eşiği kuralı onaylanmadan yeni finansal hesaplama kesinleştirilmez.

### Paket 4 — İade / reddedilen ürün kararı

**Hedef yapılar:** müşteri return/forfeit kararı ve iade operasyon kayıtları.

Kapsam:
- Müşteri yalnızca kendi gönderisindeki reddedilen ürünler için karar verebilir.
- Karar ve iade işlem geçmişi sunucu zamanı/actor ile tutulur.
- Kısmi/tam iade seçimi, kargo bedeli, tahsilat ve vazgeçme karşılığı netleşmeden bu alanlar için kesin check constraint/state machine oluşturulmaz.
- Personel iade işlemi yalnızca ilgili izin + aktif atama ile yapılır.

**Çıkış kapısı:** İade kapsamı ve ücret kuralı yazılı olarak onaylanır; ücret bilinmeden iade gönderildi veya tahsil edildi durumuna geçilemez.

### Paket 5 — Sözleşme sürümü ve gönderi oluşturma entegrasyonu

**Hedef yapılar:** değişmez sözleşme sürümü ve gönderi kabul kanıtı.

Kapsam:
- Sözleşme metni, sürümü, içerik hash'i ve yürürlük zamanı.
- Kabul eden müşteri ve sunucu zamanı.
- Kabul kaydı ile gönderi oluşturma aynı DB transaction'ında.
- Mevcut `submit_photo_shipment` fotoğraf/adres/kategori/idempotency kontrolleri korunarak sunucu tarafı kabul parametresi/aktif sürüm doğrulamasıyla genişletilir.
- İstemcinin gönderdiği hash tek başına güvenilir değildir; etkin sürüm sunucu tarafından seçilir.

**Çıkış kapısı:** Gerçek sözleşme metni ve sürümleme/yürürlük kuralı müşteri tarafından sağlanmadan aktif sözleşme uydurulmaz ve yeni zorunlu akış devreye alınmaz.

### Paket 6 — Dekont metadata, Storage intent ve paid RPC

**Hedef yapılar:** dekont metadata, upload intent/token ve ödeme olay geçmişi.

Akış:
1. Yönetici AAL2 veya ödeme yetkili ve atanmış personel upload intent alır.
2. Storage nesnesi private `payment-receipts` bucket'ına yüklenir.
3. Metadata RPC'si path, bucket, nesne varlığı, gönderi, token, MIME ve boyutu doğrular.
4. Uploader üyeliği/actor ve sunucu zamanı kaydedilir.
5. Paid RPC'si proof'u ve ödeme koşullarını yeniden doğrular; paid durumu, paid_at, payer actor/time ve audit tek DB transaction'ında kaydedilir.
6. Uploader ile payer farklı olabilir; her ikisi ayrı tutulur.
7. Müşteri kendi gönderisinin dekontunu mevcut paid sonrası kuralıyla görür; Yönetici AAL2 erişimi korunur.
8. Personel dekont okuma/indirme hakkı varsayılan kapalıdır.

Storage ve DB atomik değildir. Metadata yazımı başarısız olan yüklemeler için idempotency, pending durum ve orphan temizliği gerekir. Paid olmadan proof metadata yoksa paid işlemi reddedilir.

**Policy geçiş kapısı:** Yeni intent, metadata doğrulaması, paid RPC ve rollback planı hazır olmadan mevcut `receipt_admin_upload` policy'si değiştirilmez. Yeni policy sadece belirli yetkili kullanıcı + gönderi + path + MIME/boyut kapsamına izin verir; bucket genel okuması açılmaz.

### Paket 7 — Yönetici/personel arayüzü ve rapor projeksiyonları

Bağımlı arayüz sırası:
1. Yönetici personel/izin/atama yönetimi.
2. Ayrı `staff.html` görev ve operasyon ekranı.
3. Yönetici tartım ekranının yeni sürümlü kayıtları okuyup yazması.
4. Müşteri detayında Onaylanan/Onaylanmayan ürün görünümleri.
5. Müşteri geçmişi ve Yönetici istatistiklerinde ölçülen/kabul/red ayrımı.
6. Finans ve CSV raporlarının sürümlü veri projeksiyonu.
7. Dekont upload/paid UI akışı.

Arayüz, ilgili RPC ve negatif testler tamamlanmadan yeni alanlara bağlanmaz. Mevcut Yönetici ekranı müşteri/finans alanlarının tek geniş yazma formu olarak bırakılmamalı; tartım, aşama ve ödeme eylemleri ayrı sunucu işlemlerine bölünmelidir.

### Paket 8 — İzole test, kabul ve yayın kapısı

- Migration'lar yalnızca izole geliştirme/test ortamında, sentetik kullanıcı ve gönderilerle uygulanır.
- Her paket kendi RLS, EXECUTE, DTO, Storage, idempotency ve regresyon testini geçer.
- Müşteri A/B sahiplik izolasyonu; normal/ödeme personeli ayrımı; Yönetici AAL1/AAL2 sınırı test edilir.
- Eski gönderi ve yeni sürümlü gönderi ayrı test edilir.
- Müşteri gönderi oluşturma, fotoğraf, adres, ödeme yöntemi, paid sonrası dekont ve Yönetici AAL2 mevcut davranışı korunur.
- Staging kabulü tamamlanmadan canlı migration/deploy yapılmaz.
- Canlı migration, deploy, PR ve merge ayrı açık onay gerektirir.

## 4. Trigger ve veri uyumluluğu özel tasarımı

### 4.1 Trigger'ın korunması

Mevcut trigger zincirini tek seferde değiştirmek yerine önce mevcut ve yeni kayıt sürümlerinin davranışı ayrıştırılır:
- Legacy gönderiler mevcut trigger doğrulama yolunu sürdürür.
- Yeni split tartım gönderileri yeni tartım RPC'sinin transaction'ı ve yeni doğrulama yolu ile işlenir.
- Personel için mevcut Yönetici-only `calculate_shipment_weighing` fonksiyonunun AAL2 kontrolü gevşetilmez.
- Trigger'da rol kontrolünü atlamak için geniş SECURITY DEFINER dönüşümü yapılmaz.
- Paid kilidi, ödeme referansı koruması, `paid_at` trigger'ı ve audit tetikleyicileri korunur.
- Yeni tartım satırlarına doğrudan istemci INSERT/UPDATE verilmez.

### 4.2 Eski ve yeni alan projeksiyonu

- `actual_kg` yeni kayıtlarda sessizce accepted kg olarak yeniden tanımlanmaz.
- `approved_amount` eski kayıtlarda mevcut tarihsel anlamını korur.
- Yeni finansal anlam, iş kuralı onayı ve rapor DTO geçişiyle birlikte devreye girer.
- Bir alan hem istemci hem yeni tartım tablosu tarafından bağımsız yazılabilir hale getirilmez.
- Eski kayıtlar için backfill yapılacaksa önce anonimleştirilmiş örneklerle mapping doğrulanır; varsayımla backfill yoktur.

## 5. İş kararları — migration öncesi blokajlar

Aşağıdaki maddeler kod veya constraint ile varsayıma dönüştürülmemelidir:

1. Personel atama modeli: tek aktif sorumlu mu, birden fazla atama mı?
2. Personel AAL2/MFA şartı.
3. Normal personelin operasyon izinlerinin kesin kapsamı.
4. Ödeme personelinin dekontu önizleme/indirme hakkı.
5. Personelin ödeme yöntemini görüp görmeyeceği.
6. Kabul edilen kg üzerinden ödeme yapılıp yapılmayacağı.
7. Bonus eşiğinin ölçülen veya kabul edilen kg üzerinden hesaplanması.
8. İade tam mı/kısmi mi; kargo ücretinin kaynağı ve tahsilatı.
9. Forfeit kararının bedel/mahsup sonucu.
10. Sözleşme metni, sürümü ve yürürlük kuralı.
11. İzin verilen stage geçişleri ve tamamlanma koşulları.
12. Yeni değerlendirme sürüm alanının fiziksel yeri ve rapor DTO geçişi.
13. Eski `actual_items` kayıtlarının tarihsel anlamı; gerekirse anonimleştirilmiş örnekle doğrulama.

## 6. Paket başına geri dönüş ve güvenli durdurma

Bu blueprint için geri dönüş ilkesi **expand → verify → switch → contract** şeklindedir:

- **Expand:** Yeni tablolar/RPC'ler/policy'ler mevcut yolu bozmadan eklenir; yeni özellik henüz kullanıcı trafiğine açılmaz.
- **Verify:** İzole testte yetki, veri tutarlılığı, trigger ve regresyon testleri geçer.
- **Switch:** Uygulama sürümü kontrollü biçimde yeni RPC/DTO yolunu kullanmaya başlar.
- **Contract:** Eski yolun kaldırılması ancak yeni sürüm kararlı, eski kayıtlar uyumlu ve ayrı onay varsa değerlendirilir.

Durdurma/geri dönüş kuralları:
- Yeni tartım verisi yazılmaya başladıktan sonra eski `actual_items` yazımını körlemesine tekrar açmak çift doğruluk kaynağı oluşturabilir; önce hangi kayıt sürümünün hangi yolu kullandığı belirlenir.
- Yeni Storage policy geri alınırken yüklenmiş ama paid olmamış proof nesneleri kaybolmamalı; pending proof kayıtları uzlaştırılmalıdır.
- Sözleşme zorunluluğu açıldıktan sonra eski istemci sürümünün sözleşmesiz çağrıları reddedilebilir; uygulama ve RPC dağıtım sırası birlikte planlanmalıdır.
- Migration geri dönüşü veri silme varsayımıyla yapılmaz. Gerekirse ileri düzeltme migration'ı tercih edilir.
- Her paketin önceki sürüm uyumluluğu ve durdurma koşulu release notunda açıkça yazılır.

## 7. Uygulama öncesi kabul kontrol listesi

- [ ] Başlangıç schema/grant/RLS/function/trigger/Storage snapshot'ı yenilendi.
- [ ] Personel üyelik ve izin modeli onaylandı.
- [ ] Atama modeli ve aktif atama kısıtı onaylandı.
- [ ] Tartım tek doğruluk kaynağı ve legacy sürüm ayrımı onaylandı.
- [ ] Kabul/red ödeme ve bonus kuralı yazılı onaylandı.
- [ ] İade ve kargo ücreti iş kuralları onaylandı.
- [ ] Sözleşme metni/sürümü/yürürlük bilgisi sağlandı.
- [ ] Proof-first Storage/metadata/paid akışı ve personel görünürlük sınırı onaylandı.
- [ ] RPC EXECUTE, RLS, Storage ve negatif test matrisi test ortamında geçildi.
- [ ] Müşteri ve Yönetici regresyonları geçti.
- [ ] Her migration için ayrı uygulama ve geri dönüş notu hazırlandı.
- [ ] Canlı migration ve deploy için ayrı açık onay alındı.

## 8. Bu çalışmada yapılmayanlar

- SQL migration dosyası oluşturulmadı.
- Supabase CLI çalıştırılmadı.
- Canlı veya staging Supabase şemasına bağlanılıp yazma yapılmadı.
- Tablo, veri, grant, RLS, function, trigger veya Storage policy değiştirilmedi.
- Uygulama kodu değiştirilmedi.
- Deploy, PR veya merge yapılmadı.
- Gerçek müşteri verisi test edilmedi.

**Sonuç:** Güvenli uygulama yolu, personel/izin/atama temeliyle başlayıp sürümlü tartım ve legacy ayrımını koruyarak iade, sözleşme, proof-first ödeme ve arayüz entegrasyonuna ilerlemektir. Kritik ticari kararlar kapanmadan finansal hesaplama veya iade constraint'leri kesinleştirilmemelidir.
