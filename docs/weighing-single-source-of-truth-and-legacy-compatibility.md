# ÇADIR OUTLET — Tartım Tek Doğruluk Kaynağı ve Eski Kayıtlarla Uyumluluk

> Tarih: 6 Aralık 2026  
> Dal: `feature/customer-requested-updates`  
> Durum: Mimari karar önerisi; migration, SQL veya uygulama değişikliği değildir.

## 1. Amaç ve kapsam

Bu belge, mevcut tartım alanlarının kullanımını koruyarak yeni kabul/red tartımını tek bir doğruluk kaynağına taşımak için geçiş modelini tanımlar.

Kapsam:
- Müşterinin beyan ettiği kilo, işletmede ölçülen kilo, kabul edilen kilo ve reddedilen kilonun ayrılması.
- Kategori bazında tartım satırlarının tek otoritatif kayıt olması.
- Eski gönderilerin geriye dönük yanlış yorumlanmaması.
- Müşteri ekranı, Yönetici ekranı, istatistik ve finans raporlarının kontrollü uyumluluğu.
- Sunucu hesaplaması, yetki, revizyon ve audit sınırları.

Bu belge ticari kararları tek taraflı kesinleştirmez. Özellikle reddedilen ürünlerin bedeli ve bonus eşiği için iş sahibi kararı gereklidir.

## 2. Kaynakta doğrulanan mevcut alanların anlamı ve bağımlılıkları

Mevcut uygulama ve Supabase fonksiyon incelemesinde şu kullanım doğrulanmıştır:

| Mevcut alan | Bugünkü kullanım |
|---|---|
| `shipment_operations.actual_items` | Yönetici ekranında kategori bazlı gerçekleşen kilo girdileri |
| `shipment_operations.actual_kg` | Tartım toplamı; müşteri detayında, geçmiş/özetlerde ve Yönetici istatistiklerinde kullanılır |
| `shipment_operations.approved_amount` | Müşteriye gösterilen tutar ve finans/CSV raporlarında kullanılır |
| `shipment_operations.payment_status` | Ödeme durumu; müşteri dekont alanının görünürlüğünü de etkiler |

Mevcut `calculate_shipment_weighing` fonksiyonu `actual_items` kategori değerlerinden toplam kilo ve tutar hesaplar. Bonus eşiği mevcut fonksiyonda girilen toplam kilo üzerinden değerlendirilir. Fonksiyon AAL2 ve `business_admins` kontrolü içerir.

Mevcut `enforce_catalog_weighing` trigger'ı `actual_items` üzerinden hesaplama fonksiyonunu çağırır ve `actual_kg` ile `approved_amount` alanlarını doldurur. Dolayısıyla yeni personel tartım RPC'si bu mevcut trigger ve Yöneticiye özel fonksiyonla çakışmayacak şekilde tasarlanmalıdır.

## 3. Önerilen yeni kayıt modeli

### 3.1 Tek otoritatif kaynak

Yeni değerlendirme akışında kategori bazlı `shipment_weighing_lines` satırları otoritatif tartım kaydı olur.

Her gönderi ve değerlendirme revizyonu için kategori başına tek satır bulunur. Önerilen alanlar:

| Alan | Anlam |
|---|---|
| `shipment_id` | İlgili gönderi |
| `category_code` | Gönderideki kategori |
| `requested_kg` | Müşterinin beyan ettiği kilo; salt okunur kaynak değer |
| `measured_kg` | İşletmede ölçülen toplam kilo |
| `accepted_kg` | Kabul edilen kilo |
| `rejected_kg` | Reddedilen kilo |
| `unit_price_snapshot` | Değerlendirme anındaki sunucu kaynaklı birim fiyat |
| `accepted_amount` | İş kuralı onaylandıktan sonra sunucunun hesapladığı kabul tutarı |
| `recorded_by`, `recorded_at` | İşlemi yapan üyelik ve sunucu zamanı |
| `revision` | Eşzamanlı güncelleme kontrolü |

Zorunlu matematiksel kural kategori başına:

`measured_kg = accepted_kg + rejected_kg`

Gönderi toplamları kategori satırlarından hesaplanır. İstemci toplamları veya parasal tutarları otoritatif değer olarak gönderemez.

### 3.2 Değerlendirme sürümü

Yeni ve eski kayıtların farklı anlamlarının karışmaması için gönderi değerlendirmesinde bir sürüm/şema göstergesi gerekir. Önerilen yaklaşım:
- Eski gönderiler: `legacy` veya eşdeğer açık bir kaynak türü.
- Yeni kabul/red tartımı: `split_weighing_v1` veya eşdeğer sürüm.
- Sürüm, hangi alanların hangi anlamda okunacağını belirler.
- Sürüm bilgisi yoksa eski kayıt otomatik olarak yeni modele dönüştürülmüş sayılmaz.

Bu gösterge için kesin tablo/kolon adı migration tasarımında belirlenmelidir.

## 4. Eski kayıtlar için geriye uyumluluk

1. Mevcut gönderilerin `actual_items`, `actual_kg` ve `approved_amount` değerleri korunur.
2. Eski kayıtlar için kabul ve red kiloları tahmin edilerek doldurulmaz.
3. Eski `actual_kg` değeri yeni modelde otomatik olarak `accepted_kg` veya `measured_kg` diye yeniden etiketlenmez; anlamı mevcut tarihsel akıştaki gibi kalır.
4. Yeni akış için rapor/DTO katmanı sürüm göstergesine bakar:
   - Eski kayıt: mevcut alanları eski anlamlarıyla okur.
   - Yeni kayıt: kategori satırlarından ölçülen, kabul edilen ve reddedilen toplamları okur.
5. Eski rapor alanları gerekiyorsa geriye uyumluluk projeksiyonu sunar; bu projeksiyon ikinci bir yazılabilir doğruluk kaynağı olmaz.
6. Geri doldurma veya veri taşıma ancak gerçek kayıtların anonimleştirilmiş örnekleri ve eşleme kuralları doğrulandıktan sonra ayrı bir planla değerlendirilir.

## 5. Mevcut alanlarla uyumluluk projeksiyonu

Yeni akış devreye alınırken mevcut ekran ve raporların bir anda kırılmaması gerekir. Bunun için öneri:

- `shipment_weighing_lines` yeni tartımın tek yazılabilir kaynağıdır.
- `actual_items` yeni akışta bağımsız kullanıcı girdisi olarak kullanılmaz.
- `actual_kg` ve `approved_amount` alanlarının yeni kayıtlarda nasıl projekte edileceği, rapor ve müşteri ekranlarının açıkça yeni DTO'ya geçirilmesiyle birlikte belirlenir.
- Aynı değerin hem yeni tabloda hem operasyon tablosunda bağımsız olarak düzenlenmesine izin verilmez.
- Geçiş süresince özet alanlar tutulacaksa yalnızca aynı transaction içinde sunucu tarafından üretilir; istemci yazımı reddedilir.
- Yeni modelin otoritatif olduğu bir gönderide eski Yönetici formunun `actual_items` üzerinden yazma yapması engellenir.

**Önemli:** `actual_kg` alanını doğrudan kabul edilen kilo olarak yeniden tanımlamak önerilmez. Mevcut tüketiciler bu alanı ölçülen/gerçek tartım toplamı olarak kullanıyor. Yeni UI ve raporlar açıkça `measured_kg`, `accepted_kg`, `rejected_kg` ayrımını göstermelidir.

## 6. Fiyat ve bonus hesaplama sınırı

Teknik olarak güvenli varsayılan öneri, ürün bedelini kabul edilen kilo üzerinden hesaplamaktır. Ancak bu henüz onaylanmış ticari kural değildir.

Uygulama öncesi netleştirilecekler:
- Kabul edilen kilo üzerinden mi ödeme yapılır?
- Bonus eşiği ölçülen toplam kilo üzerinden mi, kabul edilen kilo üzerinden mi hesaplanır?
- Kısmi kabulde birim fiyat ve yuvarlama kuralı nedir?
- Reddedilen ürünlerin bırakılması için müşteriye herhangi bir bedel/mahsup uygulanır mı?
- İade kargo bedeli ürün bedelinden bağımsız mı tahsil edilir?

Bu kararlar verilmeden yeni `accepted_amount` formülü canlıya alınmamalıdır. Mevcut bonus davranışı yeni modele otomatik taşınmış kabul edilmemelidir.

## 7. Sunucu tarafı işlem ve trigger geçişi

Yeni tartım RPC'si tek transaction içinde:
1. Oturumu ve aktif personel üyeliğini doğrular.
2. Gerekli tartım iznini ve gönderi atamasını doğrular.
3. Gönderi aşamasını, iptal/paid/tamamlanmış kilitlerini kontrol eder.
4. Kategori satırlarının gönderide gerçekten bulunduğunu doğrular.
5. Negatif değer, hassasiyet, limit ve `measured = accepted + rejected` kurallarını uygular.
6. Fiyat/bonus kararları kesinleşmişse tutarları sunucuda hesaplar.
7. Satırları, değerlendirme revizyonunu, uyumluluk özetini ve audit olayını atomik olarak yazar.
8. Idempotency anahtarı ve beklenen revision ile yinelenen veya eski güncellemenin veri kaybı üretmesini önler.

Trigger geçişi ayrı tasarlanmalıdır:
- Eski kayıtlar mevcut doğrulama yolunu kullanmaya devam eder.
- Yeni sürümlü kayıtlar eski `actual_items` tabanlı hesaplama fonksiyonuna tekrar sokulmaz.
- Mevcut `calculate_shipment_weighing` Yönetici AAL2 sınırı korunur; personel erişimi açmak için bu fonksiyonun kontrolünü gevşetmek yerine yeni, dar RPC tasarlanır.
- Paid kayıtların finansal alan korumaları devam eder.
- Yeni tartım satırları için doğrudan tablo yazımı verilmez; RPC dışından INSERT/UPDATE reddedilir.

## 8. Raporlama ve ekran geçiş sırası

Önerilen sıralama:
1. Yeni veri sözleşmesi ve sürüm alanı.
2. Sunucu RPC, trigger ayrımı ve yetki testleri.
3. Yönetici tartım ekranının yeni satır modelini okuyup yazması.
4. Müşteri detayında ayrı “Onaylanan Ürünler” ve “Onaylanmayan Ürünler” görünümü.
5. Müşteri geçmişi ve Yönetici istatistiklerinde ölçülen/kabul/red toplamlarının açık ayrımı.
6. Finans ve CSV raporlarının yeni kayıt sürümüne göre tutar/kilo okuması.
7. Eski kayıt regresyon testleri ve kontrollü geçiş.

Bu sıralama, arayüzün henüz desteklenmeyen bir sunucu sözleşmesine bağlanmasını önler.

## 9. Zorunlu testler

- Eski gönderi açıldığında mevcut kilo ve tutarı değişmeden görünür.
- Eski gönderide kabul/red satırı varmış gibi veri üretilmez.
- Yeni gönderide her kategori için ölçülen = kabul + red.
- Kategori toplamları gönderi toplamlarıyla eşleşir.
- Kategori veya gönderi dışı satır eklenemez.
- Yetkisiz veya atamasız personel tartım yapamaz.
- Personel doğrudan eski operasyon alanlarına yazıp yeni RPC'yi atlayamaz.
- Yeni sürümlü kayıt eski trigger hesaplamasına tekrar girmez.
- Eski sürümlü kayıt eski hesaplama/okuma davranışını korur.
- Aynı idempotency anahtarı çift tartım üretmez.
- Stale revision güncellemesi reddedilir.
- Paid gönderide tartım/tutar değiştirilemez.
- Müşteri ekranı ölçülen, kabul ve red kilolarını karıştırmaz.
- İstatistik, finans ve CSV raporları eski/yeni kayıtları doğru projekte eder.

## 10. Açık iş kararları ve uygulama blokajları

| Konu | Durum |
|---|---|
| Kabul edilen kiloya göre ödeme | İş sahibi onayı gerekli |
| Bonus eşiği | Ölçülen/kabul edilen kilo kararı gerekli |
| Reddedilen ürünlerin bırakılma karşılığı | Belirsiz |
| Kısmi iade | İş kararı gerekli |
| Yeni tartımın uyumluluk alanlarına yansıması | DTO/rapor sözleşmesiyle birlikte kesinleştirilmeli |
| Değerlendirme sürümünün fiziksel yeri | Migration tasarımında belirlenmeli |
| Eski kayıtların gerçek `actual_items` semantiği | Gerekirse anonimleştirilmiş örneklerle doğrulanmalı |

## 11. Güvenlik sınırları ve yapılmayan işlemler

Bu çalışma:
- Canlı Supabase tablosu, fonksiyonu, trigger'ı veya policy'sini değiştirmez.
- Migration oluşturmaz veya çalıştırmaz.
- Canlı müşteri kayıtlarını okumaz/değiştirmez.
- Deploy, PR veya merge yapmaz.
- Kabul/red fiyatlandırma kararını kullanıcı adına kesinleştirmez.

**Sonuç:** Yeni kabul/red tartımında kategori satırları tek doğruluk kaynağı olmalı; eski alanlar tarihsel kayıtlar için korunmalı ve yeni akışta yalnızca sunucu tarafından üretilen uyumluluk özeti olarak kullanılmalıdır. Eski ve yeni kayıtlar açık sürüm ayrımı olmadan aynı hesaplama yoluna sokulmamalıdır.
