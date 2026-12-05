# Veritabanı Değişiklik Tasarımı — Taslak

> Durum: Tasarım dokümanı. Bu dosya uygulanabilir/çalıştırılabilir migration değildir. Canlı Supabase şemasında değişiklik yapılmamıştır.

## 1. Güvenlik ve uygulama sınırları

- Çalışma yalnızca `feature/customer-requested-updates` dalında tutulur.
- `main`, canlı Supabase ve Production ortamı değiştirilmez.
- Bu taslakta migration çalıştırılmaz, Storage policy değiştirilmez ve deploy yapılmaz.
- Mevcut müşteri dekont görüntüleme davranışı korunur.
- Yeni yetkiler istemci tarafındaki kontrollerle değil, sunucu tarafında doğrulanır.

## 2. Ödeme dekontu ve ödeme kaydı — kesinleşen akış

Tek kişi, tek işlem akışı:

1. Ödeme yetkisi olan Yönetici veya yetkilendirilmiş personel dekont dosyasını yükler.
2. Dosya başarıyla yüklenmeden ödeme durumu `paid` yapılamaz.
3. Dosya yüklendikten sonra aynı kişi aynı akışta ödemeyi `paid` olarak işaretler.
4. Dekont ve işlem denetim bilgileri kaydedilir.
5. Dekont, mevcut müşteri dekontu deneyimiyle uyumlu biçimde görüntülenebilir; Yönetici de görüntüleyebilir.

İki ayrı kişinin onayı veya ikinci bir doğrulama aşaması yoktur. Dekontu yükleyen kişi ile ödemeyi kaydeden kişi aynı işlemde aynı kullanıcıdır. Yine de iki olayın kimlik ve zaman bilgileri ayrı alanlarda tutulur; bu, denetim izi sağlar ve ileride akışın değişmesi halinde veri kaybını önler.

Önerilen kayıt alanları:

- `shipment_id`: ilgili gönderi.
- `storage_path`: özel Storage bucket içindeki dosya yolu.
- `uploaded_by`: `auth.uid()` üzerinden sunucuda belirlenen kullanıcı.
- `uploaded_at`: sunucu zamanı.
- `content_type`, `byte_size`: dosya doğrulama/metadata.
- `marked_paid_by`: ödemeyi `paid` yapan kullanıcı; aynı akışta `uploaded_by` ile aynı olmalı.
- `marked_paid_at`: sunucu zamanı.
- İsteğe bağlı `file_sha256`: dosya bütünlüğü/tekrar tespiti.

### Ödeme kaydetme için sunucu şartları

- Kullanıcı Yönetici veya özel ödeme yetkisine sahip personel olmalı.
- Gönderi için geçerli dekont nesnesi Storage'da gerçekten bulunmalı.
- Dekont metadata kaydı aynı gönderiye bağlı olmalı.
- Ödeme durumu tek bir güvenli RPC üzerinden `paid` yapılmalı.
- RPC, dekont kaydı ve Storage nesnesini doğrulamadan başarılı olamaz.
- İstemci `uploaded_by`, `uploaded_at`, `marked_paid_by`, `marked_paid_at` değerlerini kendisi belirleyemez.
- Aynı gönderi için yarışan/tekrarlanan istekler idempotent ve transaction-safe olmalı.
- Ödeme `paid` olduktan sonra mevcut `guard_paid_shipment` ve ödeme kilidi davranışları korunmalı.
- Dekont yüklenip ödeme işaretleme başarısız olursa kayıt `pending` kalır; yetkili kişi aynı dekontla işlemi tamamlayabilir veya kontrollü biçimde yeni dosya yükleyebilir. Dosyanın yetim kalmaması için temizlik/yeniden deneme davranışı ayrıca tanımlanmalı.

### Mevcut sistemle uyumluluk

- Şu anki `payment-receipts` özel bucket'ı ve müşterinin yalnızca kendi gönderisi için, ödeme `paid` olduktan sonra dekontu okuyabilmesi korunmalı.
- Yönetici erişimi mevcut AAL2 + `business_admins` korumasını korumalı.
- Ödeme yetkili personelin dekontu görüntülemesi, ödeme kaydetme yetkisinin doğal sonucu olarak varsayılmamalı; mevcut müşteri ve Yönetici görünürlüğü kesin, personel görünürlüğü ayrıca yetki matrisiyle tanımlanmalı.
- Personel, geniş `shipment_operations` finansal alanlarına veya `settings_audit` kayıtlarına erişmemeli.

## 3. Önerilen yeni veri yapıları

### 3.1 `shipment_item_assessments`

Gönderi ve ürün kategorisi bazında tartım/değerlendirme sonucu.

Önerilen alanlar:
- `id`
- `shipment_id`
- `category_code`
- `requested_kg_snapshot`
- `assessed_total_kg`
- `accepted_kg`
- `rejected_kg`
- `decision_note`
- `assessed_by`
- `assessed_at`
- `created_at`, `updated_at`

Kurallar:
- `accepted_kg >= 0`, `rejected_kg >= 0`, `assessed_total_kg >= 0`.
- `accepted_kg + rejected_kg = assessed_total_kg`.
- Gönderi/kategori için tek güncel değerlendirme satırı veya açık bir revizyon geçmişi modeli seçilmeli; sessizce üzerine yazılmamalı.
- Eski gönderilere otomatik kabul/red miktarı türetilmemeli.
- Ödeme hesabının yalnızca kabul edilen kg üzerinden yapılıp yapılmayacağı henüz karara bağlanmadı; mevcut hesaplama değiştirilmemeli.

### 3.2 `shipment_return_decisions`

Müşterinin reddedilen ürünler hakkındaki iade/feragat tercihi.

Önerilen alanlar:
- `id`, `shipment_id`, `customer_id`
- `decision`: `return_requested` veya `forfeited`
- `items` veya ilişkili kalem tablosu: kategori ve kg
- `shipping_fee_payer`: iade halinde müşteri
- `status`
- `created_at`, `updated_at`
- `processed_by`, `processed_at`

İade durumları, kısmi iade, iptal/değişiklik ve feragat karşılığı ödeme/mahsup iş kuralları netleşmeden constraint olarak sabitlenmemeli.

### 3.3 Sözleşme sürümleri ve kabul kayıtları

Önerilen tablolar:
- `contract_versions`: sürüm, başlık, metin, içerik hash'i, yürürlük zamanı, aktiflik.
- `shipment_contract_acceptances`: müşteri, sözleşme sürümü/hash'i, sunucu kabul zamanı, gönderi/başvuru ilişkisi.

Kurallar:
- Aktif sözleşme sürümünü sunucu belirler.
- Gönderi oluşturma RPC'si geçerli kabul kaydı olmadan devam etmez.
- Kabul kaydı kullanıcı, sürüm/hash ve sunucu zamanını içerir.
- Sözleşme metni ve yürürlük tarihi kullanıcı tarafından sağlanacak; bu içerik gelmeden gerçek sözleşme kaydı üretilmez.

### 3.4 Personel ve izinler

Önerilen yapılar:
- `staff_members`: işletmeye bağlı personel üyeliği ve aktiflik.
- `staff_permissions`: personel ve dar kapsamlı izin ilişkisi.
- İhtiyaç doğrulanırsa `staff_shipment_assignments`: personel-gönderi ataması.

Ödeme izni normal operasyon izinlerinden ayrı, sabit ve dar kapsamlı olmalı (ör. `payments.record`). İstemcinin keyfi izin adı/SQL göndermesine izin verilmemeli. Sunucu tarafı RPC her çağrıda üyeliği ve izni doğrulamalı.

## 4. Mevcut şemadan kaynaklanan özel riskler

- `shipment_operations` üzerinde authenticated kullanıcılar için geniş SELECT/INSERT/UPDATE grant'leri mevcut; RLS tek başına personelin finansal kolonları görmesini engellemek için yeterli değil.
- Personel ile müşteri aynı authenticated DB rolünü kullandığı için kolon bazlı grant'ler tek başına rol ayrımı sağlamaz.
- Personel için geniş `shipment_operations(*)` sorgusu kullanılmamalı; dar DTO döndüren RPC'ler kullanılmalı.
- `a_enforce_catalog_weighing` trigger'ı mevcut tartım fonksiyonunu çağırıyor ve bu fonksiyon AAL2 Yönetici doğrulaması yapıyor. Personel operasyon güncellemesi için fonksiyonu gelişigüzel SECURITY DEFINER yapmak veya kontrolü kaldırmak güvenli değil.
- Mevcut `guard_paid_shipment`, `guard_payment_reference`, `audit_shipment_operation` ve ödeme zamanı trigger'ları korunarak yeniden tasarlanmalı.
- Personelin sahip olduğu gönderilerde müşteri sahiplik politikası üzerinden finansal alanların açığa çıkması ayrıca engellenmeli.
- Storage policy'lerinde personelin müşteri dekontu/ödeme dosyası erişimi açıkça ele alınmalı.

## 5. Önerilen migration sırası (uygulanmamış)

1. Mevcut şema, grant, RLS, trigger ve Storage policy envanterini yeniden doğrula.
2. Personel üyeliği ve sabit izin modelini oluştur; varsayılan olarak hiçbir personel ödeme izni almasın.
3. Değerlendirme tablolarını ve güvenli Yönetici RPC'sini oluştur.
4. İade/feragat tablolarını, müşteri karar RPC'sini ve Yönetici işleme RPC'sini oluştur.
5. Sözleşme sürüm/kabul yapısını ve sunucu tarafı gönderi oluşturma kontrolünü oluştur.
6. Dekont metadata ve tek adımlı ödeme kaydetme RPC'sini oluştur; dosya varlığı doğrulamasını ekle.
7. Müşteri, Yönetici ve personel için ayrı DTO/RPC erişimlerini ve Storage policy'lerini tanımla.
8. Mevcut tartım trigger/fonksiyon akışını rol ayrımını bozmadan refactor et.
9. Negatif yetki testleri, yarış koşulu/idempotency testleri, eski gönderi geriye uyumluluk testleri ve uçtan uca testler çalıştır.
10. Ancak açık onaydan sonra staging migration/deploy planı hazırlanır; canlı ortam için ayrıca açık onay gerekir.

## 6. Henüz karara bağlanmamış iş kuralları

- Ödeme yalnızca kabul edilen kg üzerinden mi hesaplanacak?
- Değerlendirilen toplam kg, talep edilen kg'dan farklı olabilir mi? Teknik tasarım buna izin verir.
- Müşteri reddedilen ürünlerin tamamını mı, kategori/miktar seçerek bir kısmını mı iade alabilir?
- İade kargo bedeli nasıl hesaplanıp tahsil edilecek?
- Feragat edilen ürünler için müşteriye ödeme/mahsup yapılacak mı?
- İade talebinin durum adımları ve müşterinin iptal hakkı neler olacak?
- Personel gönderilere tek tek mi atanacak, yoksa operasyon kuyruğundan mı çalışacak?
- Ödeme yetkili personel yalnızca dekont yükleyip ödemeyi kaydedebilecek mi; dekontu görüntüleme kapsamı ayrıca mı tanımlanacak?
- Sözleşmenin nihai metni ve sürüm/yürürlük tarihi kullanıcıdan beklenecek.

## 7. Kabul kriterleri

- Dekont olmadan `payment_status = paid` mümkün değil.
- Dekont yükleyen ve ödemeyi işaretleyen kullanıcı aynı işlemde aynıdır; iki ayrı kişi/ikinci onay gerekmez.
- Kullanıcı ve zaman bilgileri istemciden değil sunucudan alınır.
- Müşteri yalnızca kendi gönderisinin dekontunu mevcut kurallar uyarınca görüntüler.
- Personel izni olmayan personel ödeme kaydedemez.
- Personel ödeme yetkisi, geniş finansal tablo veya audit erişimi vermez.
- Eski gönderilerin mevcut ödeme/dekont davranışı bozulmaz.
- Yönetici AAL2 koruması ve mevcut ödeme kilitleri korunur.
- Bu taslak tek başına canlı veritabanında hiçbir değişiklik yapmaz.
