# ÇADIR OUTLET — Tartım Alanlarının Uygulama Bağımlılık Haritası

Tarih: 5 Aralık 2026  
Dal: `feature/customer-requested-updates`  
Durum: GitHub kaynak kodu incelemesi; uygulama ve veritabanı değişikliği değildir.

## 1. İncelenen dosyalar

- `index.html` — müşteri uygulaması; kaynak SHA `3807825f9293c2f89f600d8df89684907429b2c4`
- `admin.html` — Yönetici uygulaması; inceleme sırasında dosya SHA'sı GitHub'dan alındı.

## 2. Mevcut alanların uygulama içindeki rolleri

| Alan | Yönetici ekranı | Müşteri ekranı | Rapor/istatistik |
|---|---|---|---|
| `actual_items` | Kategori bazlı tartım girdisi; mevcut JSONB ana doğrulama girdisi | Doğrudan okunmuyor | Doğrudan kullanılmıyor |
| `actual_kg` | Tartım özeti olarak gösterilip kaydediliyor | Gerçek ağırlık olarak gösteriliyor | Genel toplam ve müşteri tartım özeti |
| `approved_amount` | Kesin ödeme tutarı olarak gösteriliyor/kaydediliyor | Kesin ödeme olarak gösteriliyor | Finans, ödeme listesi, bekleyen ödemeler, CSV, müşteri özeti |
| `payment_status` | Yönetici formundan güncelleniyor | Ödeme bekliyor/ödendi ve dekont görünürlüğünü belirliyor | Ödenen/bekleyen kayıt filtreleri |

## 3. Yönetici tartım giriş akışı

Mevcut `admin.html`:
1. Her `shipment_items` kategorisi için bir “Tartılan gerçek ağırlık” alanı üretir.
2. Başlangıç değerini `shipment_operations.actual_items[category_code]` içinden alır.
3. Tüm kategori girdileri doluysa önizleme olarak kilo toplamını ve tutarı hesaplar.
4. Kaydetme sırasında kategori → kilo JSON nesnesini `actual_items` olarak hazırlar.
5. `calculate_shipment_weighing` RPC'sini çağırır.
6. RPC sonucundaki `actual_kg` ve `approved_amount` alanlarını kaydeder.
7. Ödeme `paid` yapılacaksa gerçek kilo ve kesin tutarın boş olmamasını ister.

Bu, mevcut tartım yolunun yalnızca görsel bir alan olmadığını; RPC, trigger ve operasyon kaydıyla bağlı olduğunu gösterir.

## 4. Müşteri ekranı bağımlılığı

Mevcut `index.html`:
- `actual_items` alanını okumaz.
- `actual_kg) varsa “Gerçek ağırlık” olarak gösterir.
- `approved_amount) varsa “Kesin ödeme” olarak gösterir.
- Ödeme durumunu `payment_status) ile gösterir.
- Ödeme `paid) olduğunda ödeme belgesi bölümünü açar.

Dolayısıyla kabul/red sekmeleri yalnızca `actual_items) JSON'unu müşteri ekranına taşımakla tamamlanamaz. Müşteriye gösterilecek kategori bazlı kabul/red verisinin güvenilir bir sunucu DTO'su veya yeni ilişkisel kaydı gerekir.

## 5. Raporlama ve müşteri geçmişi bağımlılıkları

Mevcut `admin.html` içinde:
- Genel istatistikler `actual_kg) toplamını “Gerçek tartım toplamı” olarak kullanır.
- Finans raporları `approved_amount) ve `payment_status) üzerinden hesaplanır.
- Günlük/aylık ödeme raporu `paid_at) ile filtrelenir.
- CSV çıktısı `approved_amount) tutarını dışa aktarır.
- Müşteri detayında tartılan toplam kilo, yapılan ödemeler ve bekleyen ödenecek tutarlar bu alanlardan hesaplanır.

Bu nedenle yeni model devreye girerken:
- `actual_kg) ölçülen toplam mı, kabul edilen toplam mı olacak açıkça kararlaştırılmalıdır.
- Finansal `approved_amount) yalnızca kabul edilen ürünlerden hesaplanacaksa tüm mevcut raporların bu semantiğe uygunluğu kontrol edilmelidir.
- Eski kayıtların anlamı değiştirilemez; eski kayıtlar için uyumluluk/projeksiyon kuralı tanımlanmalıdır.

## 6. Kaynak kodun desteklemediği noktalar

İncelenen iki HTML dosyası tek başına şunları kanıtlamaz:
- Mevcut canlı `actual_items) JSONB kayıtlarının tüm tarihsel semantiğini.
- Eski gönderilerde girilen kilonun her durumda kabul edilen kilo mu yoksa ölçülen toplam mı olduğunu.
- Reddedilen ürünlerin mevcut süreçte başka bir yerde saklanıp saklanmadığını.
- İşletmenin bonus eşiğini kabul edilen kilo üzerinden mi ölçülen toplam üzerinden mi uygulamak istediğini.

Bu konular veri örneklemesi ve işletme kararı olmadan varsayılmamalıdır.

## 7. Güvenli geçiş sırası önerisi

1. `actual_items) için eski kayıtların anonimleştirilmiş/şematik örnek yapısını ve kategori eşleşmesini doğrula.
2. Tartımın tek doğruluk kaynağını seç.
3. Yeni kabul/red verisinin müşteri DTO'su, Yönetici ekranı ve raporlamaya etkisini birlikte tasarla.
4. Yeni sunucu hesaplamasını izole test ortamında mevcut trigger ve paid korumalarıyla test et.
5. Eski kayıtlar için geriye dönük veri uydurmadan uyumluluk davranışını tanımla.
6. Ancak bunlardan sonra müşteri sekmeleri ve personel tartım ekranı ekle.

## 8. Güvenlik sınırı

Bu çalışma yalnızca GitHub kaynak dosyalarını okudu. Supabase'e veri sorgusu yapılmadı; müşteri kayıtlarına bakılmadı. Kod, şema, migration, RLS, Storage policy veya canlı veri değiştirilmedi.
