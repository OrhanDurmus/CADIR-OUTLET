# ÇADIR OUTLET — Veri Modeli ve Güvenli İşlem Tasarımı

Bu belge yalnızca tasarım önerisidir. Canlı veritabanına uygulanmış SQL değildir.

## 1. Mevcut veri modelinin korunması

Doğrulanmış mevcut alanlar:
- `shipment_items`: `shipment_id`, `category_code`, `category_label`, `weight_kg`, `unit_price`, `line_total`.
- `shipment_operations`: `stage`, `tracking_number`, `actual_kg`, `approved_amount`, `payment_status`, `actual_items`, `paid_at`, `payment_reference`, `payment_note`.
- `shipments`: müşteri, oluşturma zamanı, kategori beyan kilogramları, ödeme yöntemi ve fiyat/bonus snapshot alanları.
- Mevcut check constraint: tamamlanan gönderi ödenmiş olmalı; paid durumunda stage weighed/completed olmalı ve actual_kg + approved_amount dolu olmalı.

Kritik anlam ayrımı:
- `shipment_items.weight_kg` müşterinin beyanıdır.
- `shipment_operations.actual_items` mevcut tartım motorunun kategori bazlı fiili kilogram girdisidir.
- Yeni onay/red ayrımı bu iki alanı ezmemeli veya tarihsel anlamlarını değiştirmemelidir.

## 2. Önerilen yeni tablolar

### 2.1 `shipment_item_assessments` — kategori bazlı kabul/red kararı
Bir gönderi + kategori başına tek satır:
- `shipment_id` UUID FK
- `category_code` text FK veya kategori snapshot stratejisine uygun text
- `requested_kg` numeric(10,2) — ilk müşteri beyanından snapshot
- `accepted_kg` numeric(10,2)
- `rejected_kg` numeric(10,2)
- `decision_note` text nullable
- `assessed_by` UUID — auth.uid() ile sunucuda belirlenir
- `assessed_at` timestamptz
- UNIQUE(shipment_id, category_code)
- CHECK: tüm kg değerleri >= 0; accepted_kg + rejected_kg = requested_kg (işletme fiili tartımın talep beyanından farklı olmasına izin veriyorsa bu eşitlik yerine accepted + rejected = assessed_total_kg modeli kullanılmalı).

ÖNEMLİ İŞ KURALI AÇIK NOKTASI:
Kullanıcının örneğinde 6 kg talebin 4 kg'ı kabul, 2 kg'ı red. Ancak fiili tartım toplamı müşteri beyanından farklı çıkabilir. Bu nedenle tasarımda ayrıca `assessed_total_kg` tutmak ve accepted + rejected = assessed_total_kg kuralını uygulamak daha güvenlidir. `requested_kg` yalnızca bilgilendirme/snapshot alanı olur. Yönetici arayüzü fiili tartım toplamını iki sınıfa eksiksiz dağıtmadan kaydedemez.

Ödeme hesabı için kabul edilen kilogramın esas alınması beklenebilir; fakat bunu müşteri/işletme açıkça teyit etmeden uygulamayacağız. Mevcut `calculate_shipment_weighing` ve bonus davranışı ayrıca revize edilip test edilmelidir.

### 2.2 `shipment_return_decisions` — iade/feragat
- `id` UUID PK
- `shipment_id` UUID
- `customer_id` UUID
- `decision` enum/check: `return_requested` veya `forfeited`
- `requested_items` JSONB veya normalize child rows; kategori ve kg açıkça saklanmalı
- `shipping_fee_payer` sabit `customer` (iade talebi için)
- `status`: `requested`, `accepted_for_return`, `prepared`, `shipped`, `received_by_customer`, `closed`, `cancelled` (nihai durum isimleri süreç sahibiyle doğrulanmalı)
- `created_at`, `updated_at`
- karar ve durum değişikliği aktörü/zamanı için ayrı append-only history/audit tablosu.

Kurallar:
- Müşteri yalnızca kendi gönderisinin henüz karara bağlanmamış reddedilen miktarı için karar verebilir.
- Aynı reddedilen miktar için ikinci aktif iade/feragat kaydı açılamaz.
- Kısmi iade seçeneği istenip istenmediği henüz net değil.
- Feragat geri alınabilir mi, iade kargoya verildikten sonra iptal mümkün mü; süreç sahibi kararı gerekir.
- Feragat edilen ürün için ödeme/mahsuplaşma yapılacağı varsayılmayacak.

### 2.3 `contract_versions` ve `shipment_contract_acceptances`
Sözleşme metni sonradan verileceği için versiyonlu kayıt:
- `contract_versions`: id, version, title, body, content_hash, effective_at, active.
- `shipment_contract_acceptances`: id, user_id, contract_version_id, content_hash, accepted_at, shipment_id (gönderi oluşumundan sonra bağlanır), request_id/idempotency key.
- Kullanıcı, aktif sözleşme sürümünü kabul etmeden talep RPC'si başarılı olamaz.
- Kabul zamanı ve kullanıcı kimliği sunucuda belirlenir.
- İstemci yalnızca kabul ettiğini beyan eder; sunucu aktif sürümü ve hash'i kendisi seçer.
- Aynı idempotent talep tekrar çağrıldığında aynı kabul ve gönderi kaydı döndürülür; mükerrer kayıt oluşmaz.
- Sözleşme metni/sürümü verilmeden gerçek içerik veya hukuki uygunluk iddiası oluşturulmaz.

### 2.4 `shipment_payment_proofs` — dekont yükleme meta verisi
- `id` UUID PK
- `shipment_id` UUID FK
- `storage_path` unique
- `uploaded_by` UUID — auth.uid() üzerinden
- `uploaded_at` timestamptz — server now()
- `content_type`, `byte_size`, `sha256` (hash güvenilir biçimde sunucu/Edge Function tarafında hesaplanabilirse)
- `active` / replacement history; dosya değiştirme/silme yerine yeni sürüm kaydı tercih edilir.

Kurallar:
- Kullanıcı tarafından bildirilen uploader ID kabul edilmez.
- Kanıt yüklenmesi, ödeme kanıtının gerçekliğinin doğrulanması anlamına gelmez; kullanıcı açıkça doğrulama aşaması istemedi.
- `payment_status='paid'` yapılması ve operasyonun güncellenmesi için geçerli kanıt metadata'sı + Storage nesnesi bulunmalı.
- Dosya yükleme başarısızsa ödeme/operasyon güncellemesi de başarısız kalmalı; yetim dosyalar için temizleme/uzlaştırma planı olmalı.
- Manager kanıtı görüntüleyebilir. Ödeme yetkili personelin görüntüleme/indirme yetkisi otomatik olarak açılmaz; ilk kapsam yalnızca ödeme durumunu işaretleme ve kanıt yükleme.
- Mevcut `payment-receipts` müşteri makbuz görüntüleme akışı korunmalı; yeni iç kanıtın müşteriye görünmesi istenip istenmediği ayrıca kararlaştırılmalı.

## 3. Personel ve özel ödeme yetkisi

Mevcut public şemada personel tablosu yok. Önerilen yapı:
- `staff_members`: user_id FK auth.users, status, created_by, created_at, suspended_at.
- `staff_permissions`: staff_user_id, permission_code, granted_by, granted_at, expires_at, revoked_at.
- Ödeme izni dinamik operasyon kataloğunda sıradan bir izin olmayacak; ayrı sabit yetki kodu `payments.record` veya ayrı özel atama kaydı olacak.
- Yetki yalnızca özel RPC'lerde kontrol edilir. UI gizleme güvenlik sınırı sayılmaz.
- Ödeme personeli shipment_operations tablosuna doğrudan erişemez; payment proof dosyalarını okuyamaz; banka alıcı bilgisi, payment_reference/payment_note ve tüm finansal raporlara erişemez.
- Her RPC auth.uid(), aktif personel, güncel yetki, shipment kapsamı ve gerekiyorsa aktif session kontrolü yapar.
- Manager AAL2 ile personel oluşturur/askıya alır/izin verir. Staff business_admins tablosuna eklenmez.
- Manager dışındaki mevcut müşteri kullanıcıları staff varsayılmaz; Staff ve Customer ayrımı DB tarafında güvenilir kayıtla yapılır.

## 4. İşlem arayüzleri ve güvenli RPC sınırları

Önerilen RPC grupları:
- Müşteri: `submit_photo_shipment` genişletilmiş sözleşme kabulüyle; kendi sipariş detay DTO'su; iade/feragat kararı gönderme.
- Manager: kategori bazlı tartım/karar kaydı; iade yaşam döngüsü yönetimi; personel ve yetki yönetimi; ödeme kanıtı görüntüleme.
- Ödeme yetkili Staff: yalnızca ödeme durumunu kaydetme + kanıt yükleme için dar RPC/Edge Function.
- Operasyon Staff: atanmış sevkiyatlar için finansal olmayan DTO ve izin verilen operasyon aşamalarını değiştiren RPC.
- Müşteri/Staff/Manager için tek bir geniş `shipment_operations(*)` sorgusu kullanılmamalı.

Önemli mevcut engel:
`shipment_operations` üzerindeki `a_enforce_catalog_weighing` trigger'ı her UPDATE'te mevcut `actual_items` doluysa Manager-only `calculate_shipment_weighing` fonksiyonunu yeniden çağırıyor. Staff için stage/tracking update tasarlanmadan önce tartım hesaplama mantığı yetkilendirmeden ayrıştırılmalı; trigger güvenliği korunmalı.

## 5. Storage yaklaşımı
- Mevcut private `payment-receipts` bucket'ı ve müşteri makbuz erişimi korunmalı.
- Staff'ın müşteri sahibi olduğu bir shipment olsa bile receipt erişimi olmamalı.
- Upload için dosya yolu gönderi ID'sine bağlanmalı; uploader kimliği Storage path'e güvenilerek değil, doğrulanmış oturumdan metadata tablosuna yazılmalı.
- Kanıtın kim tarafından yüklendiği ve ne zaman yüklendiği DB metadata kaydından gösterilmeli.
- Storage policy ve metadata RPC birlikte tasarlanmalı; yalnızca UI buton disable güvenlik değildir.

## 6. Geçiş ve eski kayıtlar
- Eski gönderiler için otomatik olarak kabul/red dağılımı uydurulmayacak.
- Yeni assessment kaydı olmayan eski gönderilerde müşteri mevcut tartım/ödeme detayını görmeye devam edecek; yeni iki sekme için “bu gönderi için ürün ayrımı kaydı yok” durumu gösterilecek.
- Migration geriye dönük değer üretmeyecek; mevcut actual_items'i accepted varsaymayacak.
- Geri alma planı yeni tabloları drop ederek veri kaybetmek yerine feature flag/erişim kapatma ve ileri düzeltme migration'ı tercih etmeli.

## 7. Tasarım tamamlanmadan cevaplanması gereken sorular
1. Onaylanan kg üzerinden mi ödeme hesaplanacak? Onaylanmayan kg kesinlikle ödemeye dahil olmayacak mı?
2. Fiili tartım toplamı müşteri beyanından farklı çıkarsa kabul/red toplamı fiili tartıma mı eşitlenir?
3. Müşteri reddedilen ürünlerin tamamını mı iade/feragat eder, kategori veya kg bazında kısmi seçim yapabilir mi?
4. Feragat edilen ürünler için ödeme yapılmaz mı; ayrıca herhangi bir bedel/mahsuplaşma var mı?
5. İade kargo ücreti tutarı nereden gösterilecek ve tahsil/ödeme yöntemi ne olacak?
6. Personelin ödeme izni kanıtı yalnızca yükleme + paid işaretleme mi; kanıtı görüntüleme de dahil mi?
7. Yüklenen kanıt müşteriye gösterilecek mi, yoksa yalnızca işletme içi kayıt mı olacak?
8. Sözleşme metni, sürüm etiketi ve yürürlük tarihi ne olacak?

Bu sorular cevaplanmadan migration veya uygulama kodu kesinleştirilmemelidir.
