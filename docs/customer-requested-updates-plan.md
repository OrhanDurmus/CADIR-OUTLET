# ÇADIR OUTLET — Müşteri Talepleri Geliştirme Planı

## Çalışma sınırları
- Çalışma dalı: `feature/customer-requested-updates`
- Taban: `main` başlangıç commit'i `f3e3a09f172ed74464a64c29df158fa8d4640fdc`
- `main` ve müşterinin kullandığı canlı sürüm değiştirilmez.
- Canlı Supabase üzerinde bu plan kapsamında henüz değişiklik yapılmaz.
- Veritabanı değişiklikleri migration dosyası olarak hazırlanır; ayrıca açık onay olmadan uygulanmaz.
- Gerçek müşteri kayıtlarıyla test yapılmaz.

## Talepler
1. Yönetici gönderi tartımında onaylanan ve onaylanmayan ürün kilogramlarını kategori bazında ayırır; müşteri detayında iki ayrı sekme görür.
2. Müşteri onaylanmayan miktar için iade talebi açabilir veya feragat edebilir. İade kargo ücretinin müşteriye ait olduğu talep öncesi açıklanır.
3. Gönderi talebi oluşturmadan önce zorunlu sözleşme sürümünü kabul eder. Sözleşme metni ve sürümü iş sahibi tarafından daha sonra sağlanacak.
4. Ödeme durumu ödendi seçildiğinde dekont/kanıt dosyası yüklenmeden gönderi güncellemesi kaydedilemez. Kanıtı yükleyen kullanıcı ve zaman ayrı kaydedilir; ayrıca kanıt doğrulama/onay aşaması istenmiyor.
5. Manager, personele ayrı bir ödeme işlemleri yetkisi atayıp geri alabilir. Bu yetki tüm finansal tablo erişimi anlamına gelmez.
6. Yönetici gönderi detayında müşterinin seçtiği ödeme yöntemini görür.
7. Müşteri tarafındaki teknik UUID gösterimi anlaşılır gönderi kayıt bilgileriyle değiştirilir.

## Mevcut kaynaklardan doğrulanan durum
- Uygulama vanilla HTML/JavaScript PWA'dır: `index.html`, `admin.html`, `sw.js`.
- Yönetici paneli gönderileri doğrudan `shipments`, `shipment_items`, `shipment_operations` tablolarından okur ve `shipment_operations` tablosuna doğrudan INSERT/UPDATE yapar.
- Yönetici dekont alanı yalnızca `payment_status='paid'` olduğunda gösterilir; `payment-receipts` bucket'ında `shipment_id/receipt` nesnesi listelenir, indirilir veya yüklenir.
- Mevcut dekont yükleme akışında yükleyen kullanıcının kimliğini ve yükleme zamanını uygulama verisinde ayrı bir kayda yazan bir mekanizma görülmedi.
- Müşteri gönderi oluşturma akışında fotoğraflar yüklenir, ardından `submit_photo_shipment` RPC çağrılır. Sözleşme kabul bilgisi bu çağrının mevcut istemci payload'ında bulunmuyor.
- Müşteri sipariş detayları `shipments`, `shipment_items`, `shipment_operations` doğrudan sorgusuyla yükleniyor.
- Mevcut `shipment_items` kategori ve başlangıç ağırlığı/fiyat bilgisi tutuyor. `shipment_operations.actual_items` ise tartım kategorisi miktarlarını JSON olarak tutuyor; onaylanan/onaylanmayan ayrımı için mevcut modelde doğrulanmış ayrı alan bulunmuyor.
- Mevcut `shipment_operations` ödeme ve operasyon alanları aynı tabloda. Staff için genel tablo erişimi açılmamalı; ödeme yetkisi ayrı ve dar kapsamlı sunucu işlemleriyle sınırlandırılmalı.
- Public şemada mevcut iade talebi, personel, personel yetkisi veya personel-sevkiyat atama tablosu bulunmuyor.

## Uygulama tasarım ilkeleri
- Kategori bazında her gönderi için toplam değerlendirilen kg = onaylanan kg + onaylanmayan kg olmalı; aşım, negatif ve eksik değerler DB tarafında engellenmeli.
- Mevcut tartım/bonus/ödeme hesaplaması korunmalı; yalnızca onaylanan miktarın ödemeye esas olması iş kuralı olarak doğrulanmalı. Bu kural müşteri/işletme tarafından teyit edilmeden varsayım olarak kodlanmamalı.
- İade talebi ve feragat kararı sevkiyat/kategori/miktar bazında izlenebilir ve tekrar gönderime karşı idempotent olmalı. İade gönderim/teslimat durumları ayrı yaşam döngüsüne sahip olmalı.
- Sözleşme onayı kullanıcı, sözleşme sürümü/hash'i ve zaman damgasıyla sunucu tarafında kaydedilmeli; gönderi oluşturma RPC'si kabul yoksa talebi reddetmeli.
- Ödeme kanıtı dosya kaydı gönderi, storage path, yükleyen auth kullanıcısı ve zaman damgasına bağlı olmalı. Dosya yükleme + ödeme kaydı tek güvenli işlem akışıyla tutarlı olmalı. Yetkisiz personel ödeme kanıtı veya makbuzlara erişememeli.
- Ödeme yetkisi yalnızca ödeme durumunu ve kanıt yükleme işlemini sağlayan özel RPC'leri açmalı; müşteri PII, banka alıcı bilgisi, makbuz okuma veya tüm shipment_operations erişimini açmamalı.
- Müşterinin mevcut sipariş ve ödeme görünümü korunmalı; Staff için ayrı, finansal alanları dışarıda bırakan DTO/RPC kullanılmalı.
- UUID'ler müşteri arayüzünde gösterilmemeli; insan tarafından okunabilir gönderi kodu gösterilmeli.

## Açık kararlar — kodlamadan önce netleştirilecek
- Onaylanmayan ürünler için feragat edilirse ödeme/mahsuplaşma yapılacak mı?
- İade kargo ücretinin tutarı sabit mi, taşıyıcıya göre değişken mi, yoksa müşteri gönderirken mi ödeyecek?
- İade talebi yalnızca onaylanmayan miktarın tamamı için mi, yoksa kısmi kg/kategori seçimiyle mi açılabilecek?
- İade talebini kim paketleyip kargoya verecek; panelde hangi iade aşamaları izlenecek?
- Personelin ödeme yetkisi hangi kesin işlemleri kapsayacak: yalnızca ödendi işaretleme + kanıt yükleme mi?
- Sözleşmenin nihai metni, sürüm adı ve yürürlük tarihi iş sahibi tarafından sağlanacak.

## Sıralama
1. DB/RLS ve veri modeli tasarımı; eski kayıtlarla uyumluluk ve geri alma planı.
2. Sözleşme kabulü ve gönderi oluşturma RPC'si.
3. Kategori bazında onay/red tartım modeli ve Manager ekranı.
4. Müşteri gönderi detayında onaylanan/onaylanmayan sekmeleri.
5. İade/feragat yaşam döngüsü ve müşteri/Manager ekranları.
6. Ödeme kanıtı metadata'sı, dar kapsamlı personel ödeme yetkisi ve Manager paneli.
7. Ödeme yöntemi ve müşteri dostu kayıt bilgisi gösterimi.
8. Negatif/pozitif testler, RLS/Storage kontrolleri, regresyon ve yayın öncesi kontrol listesi.

## Test ilkeleri
- Gerçek müşteri kaydı veya ödeme kanıtı kullanılmaz.
- Yetkisiz Staff'ın ödeme alanlarını okuyamadığı/yazamadığı; ödeme makbuzlarına erişemediği doğrulanır.
- Yetkisiz personelin ödeme yetkisi olmadığı durumda ödeme RPC'lerinin reddedildiği doğrulanır.
- Sözleşme kabulü yokken gönderi oluşturma RPC'sinin reddedildiği doğrulanır.
- Onaylanan + onaylanmayan kg toplamı ve kategori bazlı sınırlar DB seviyesinde doğrulanır.
- İade/feragat tekrar çağrılarında çift kayıt oluşmadığı doğrulanır.
- Müşteri sipariş geçmişi, ödeme görünümü, fotoğraf yükleme ve mevcut gönderi oluşturma akışı regresyon testinden geçer.
