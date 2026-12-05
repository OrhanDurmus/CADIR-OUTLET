# Erişim Matrisi ve Güvenlik Test Planı

> Durum: Tasarım/test planı. Bu belge uygulama kodu, SQL migration veya canlı yetki değişikliği değildir. `main`, Production ve canlı Supabase üzerinde işlem yapılmamıştır.

## 1. Roller

- **Müşteri:** Yalnızca kendi gönderileri ve kendisine ait müşteri görünümündeki bilgiler.
- **Yönetici:** Mevcut `business_admins` + AAL2 korumasıyla yönetim işlemleri.
- **Personel:** Yönetici tarafından tanımlanan sınırlı operasyon izinleri ve gerekiyorsa gönderi ataması.
- **Ödeme yetkili personel:** Personel rolüne ek olarak özel `payments.record` izni bulunan kullanıcı. Bu izin tek başına Yönetici rolü veya genel finansal veri erişimi sağlamaz.
- **Ödeme yetkisi olmayan personel:** Ödeme kaydı ve ödeme dekontu işlemi yapamaz.

## 2. Erişim matrisi

| İşlem / veri | Müşteri | Yönetici | Personel | Ödeme yetkili personel |
|---|---|---|---|---|
| Kendi gönderisini görüntüleme | Evet | Evet | Yalnızca izinli/atanmış operasyon görünümü | Yalnızca izinli/atanmış operasyon görünümü |
| Başka müşterinin gönderisini görüntüleme | Hayır | Evet | Hayır; açık atama ve dar DTO dışında | Hayır; açık atama ve dar DTO dışında |
| Talep edilen / kabul / ret kg bilgisi | Kendi gönderisi | Evet | Operasyon için gerekli kadar | Operasyon için gerekli kadar |
| İade / feragat talebi oluşturma | Kendi gönderisi | Yönetebilir | Varsayılan hayır | Varsayılan hayır |
| İade sürecini işleme | Hayır | Evet | Yalnızca ayrıca tanımlanmış operasyon izniyle | Yalnızca ayrıca tanımlanmış operasyon izniyle |
| Sözleşme metni ve kendi kabul kaydı | Kendi kabulü | Yönetim | Varsayılan hayır | Varsayılan hayır |
| Sözleşme sürümü yayımlama | Hayır | Evet | Hayır | Hayır |
| Gönderi operasyon durumunu güncelleme | Hayır | Evet | Yalnızca atanmış gönderi + izin | Yalnızca atanmış gönderi + izin |
| Ödeme yöntemini görme | Kendi gönderisi | Evet | İş için gerekiyorsa sınırlı gösterim; karar bekliyor | İş için gerekiyorsa sınırlı gösterim; karar bekliyor |
| Ödemeyi `paid` işaretleme | Hayır | Evet | Hayır | Evet, dekont yükleme şartıyla |
| Dekont yükleme | Hayır | Evet | Hayır | Evet |
| Dekont önizleme/görüntüleme | Kendi gönderisi, mevcut kural | Evet | Kapsamı netleştirilecek | Kapsamı netleştirilecek; yükleyen kişinin aynı akışta önizlemesi desteklenmeli |
| Müşteri adı ve soyadı | Kendi bilgisi | Evet | Evet; yalnızca ad + soyad | Evet; yalnızca ad + soyad |
| Müşteri telefon numarası, e-posta, adres ve diğer kişisel bilgiler | Kendi bilgisi / kendi adresi | Evet | Hayır | Hayır |
| Banka alıcı bilgisi / finansal referans ve not | Kendi gönderisine ait mevcut müşteri görünümü | Evet | Hayır | Hayır; açıkça ihtiyaç ve onay olmadan |
| `settings_audit` ve genel finansal audit | Hayır | Mevcut yönetici koruması | Hayır | Hayır |
| Personel/izin yönetimi | Hayır | Evet | Hayır | Hayır |

### Matristeki önemli sınırlar

- Personel, müşteri kaydında yalnızca ad ve soyad alanlarını görebilir. Telefon numarası, e-posta, adres, kimlik veya diğer iletişim/kişisel bilgiler personel DTO'suna hiç eklenmemeli.
- Yönetici müşteri kişisel bilgilerini mevcut yönetici yetkisi ve AAL2 korumasıyla görüntüleyebilir.
- Personel, gönderinin sahibi olsa bile müşteri sahipliği RLS kolu üzerinden yönetim/ödeme alanlarına veya kişisel iletişim bilgilerine erişememeli.
- Personel için `shipment_operations(*)` gibi geniş sorgular kullanılmamalı.
- Personel ekranı, yalnızca ilgili görev için gereken alanları döndüren dar RPC/DTO kullanmalı.
- Ödeme yetkisi yalnızca dekont yükleme ve aynı işlem akışında ödemeyi kaydetme yetkisini verir; genel ödeme tablosu, müşteri banka bilgileri, payment reference/note veya audit okuma hakkı vermez.
- Dekont yükleyen ödeme yetkili personel, aynı işlem akışında yüklediği dosyayı önizleyebilir. Diğer personelin dekontları görüntüleyebilmesi ayrı karardır; varsayılan olarak açılmaz.
- Yönetici işlemleri mevcut AAL2 ve `business_admins` kontrollerini korur.

## 3. Ödeme işlemi için güvenlik senaryoları

1. Ödeme izni olmayan personel dekont yükleme RPC/Storage işleminde reddedilir.
2. Ödeme izni olmayan personel ödeme durumunu `paid` yapamaz.
3. Ödeme yetkili personel dekont olmadan `paid` yapamaz.
4. Storage nesnesi bulunmayan veya metadata kaydı gönderiyle eşleşmeyen dekontla ödeme tamamlanamaz.
5. Dekont yükleme başarılı, ödeme kaydetme başarısız ise gönderi `pending` kalır.
6. Tek bir yetkili personel dekontu yükleyip aynı akışta ödemeyi işaretleyebilir; ikinci kişi/ikinci onay aranmaz.
7. `uploaded_by`, `uploaded_at`, `marked_paid_by`, `marked_paid_at` istemcinin gönderdiği değerlere güvenmeden sunucuda belirlenir.
8. Kullanıcı başka gönderinin ID'sini göndererek o gönderiye dekont yükleyemez veya ödemesini kaydedemez.
9. Aynı istek iki kez gönderildiğinde çift ödeme kaydı/çift audit olayı oluşmaz.
10. Ödeme tamamlandıktan sonra mevcut `guard_paid_shipment` kilitleri ve ödeme değişikliği kısıtları atlatılamaz.
11. Yetkisiz kullanıcı Storage path tahminiyle dekont okuyamaz.
12. Müşteri yalnızca kendi gönderisinin dekontunu mevcut müşteri politikasına göre görüntüler.
13. Ödeme yetkili personel, ödeme iznini kaybettikten sonra eski oturum/token ile yeni ödeme işlemi yapamaz; izin her RPC çağrısında sunucuda kontrol edilir.

## 4. Personel ve veri izolasyonu testleri

1. Personel, atanmadığı gönderiyi ID ile sorgulayamaz.
2. Personel, atandığı gönderide yalnızca operasyon DTO'sundaki alanları görür.
3. Personel, `shipment_operations` tablosundan `payment_status`, `approved_amount`, `payment_reference`, `payment_note` gibi finansal alanları doğrudan okuyamaz.
4. Personel, `settings_audit` veya genel finansal audit verisini okuyamaz.
5. Personel, müşterinin telefon numarası, e-posta adresi, açık adresi veya diğer kişisel/iletişim bilgilerini hiçbir personel listeleme, detay, arama, export veya RPC yanıtından elde edemez.
6. Personel, müşterinin başka gönderilerine veya adreslerine erişemez.
7. Personel kendisine `business_admins` rolü atayamaz.
8. Personel kendi izinlerini değiştiremez veya `payments.record` iznini istemci payload'ıyla taklit edemez.
9. Pasif personel üyeliğiyle işlem yapılamaz.
10. Gönderi ataması kaldırıldığında yeni operasyon RPC çağrısı reddedilir.
11. Yönetici AAL1 oturumuyla korumalı yönetim RPC'sine erişemez; AAL2 şartı korunur.

## 5. Müşteri ve sözleşme testleri

1. Müşteri yalnızca kendi gönderi/başvuru verisini okuyabilir.
2. Müşteri başka bir kullanıcının UUID'sini göndererek sipariş, tartım, iade veya dekont bilgisi alamaz.
3. Geçerli aktif sözleşme sürümü kabul edilmeden gönderi oluşturulamaz.
4. Kabul kaydı farklı kullanıcıya, farklı sözleşme hash'ine veya eski sürüme bağlanamaz.
5. Sözleşme kabul zamanı sunucu tarafından atanır.
6. İstemci tarafındaki checkbox manipülasyonu tek başına kabul sayılmaz.
7. Eski gönderilerde sözleşme kabulü yok diye geçmiş kayıtlar bozulmaz.
8. Müşteri yalnızca kendi gönderisindeki değerlendirme ve iade kararını görür/değiştirir.

## 6. Tartım, iade ve eski kayıt testleri

1. Kabul kg + ret kg = değerlendirilen toplam kg kuralı DB seviyesinde korunur.
2. Negatif kg ve kategori dışı kayıt reddedilir.
3. Aynı gönderi/kategori için çakışan değerlendirme istekleri çift kayıt oluşturmaz.
4. Eski gönderilere doğrulanmamış kabul/ret kg backfill edilmez.
5. Müşteri başka gönderinin iade/feragat kararını değiştiremez.
6. İade kargo bedeli müşteriye ait kuralı sunucu tarafında korunur; tutar ve tahsilat yöntemi karara bağlanmadan otomatik ücret uydurulmaz.
7. Feragat ve iade kararının birbiriyle çakışan iki aktif karar oluşturması engellenir.
8. İade durum geçişleri yalnızca izinli sırada yapılır; geçiş geçmişi denetlenebilir kalır.

## 7. Uygulama öncesi kapatılacak kararlar

- Ödeme yetkili personel yalnızca aynı işlem akışında kendi yüklediği dekontu önizleyebilir; diğer personelin dekontlarını görüntüleme yetkisi varsayılan olarak yoktur. Yönetici ve müşterinin mevcut görünürlüğü korunur.
- Personel ödeme yöntemini görebilmeli mi, yoksa yalnızca operasyon için gerekli genel etiket mi gösterilmeli?
- Personel gönderi bazında mı atanacak, yoksa ortak operasyon kuyruğuna mı erişecek?
- Kabul edilen kg'nin ödeme hesabına etkisi nedir?
- İade kısmi olabilir mi; iade ve feragat nasıl iptal edilir?
- Sözleşmenin nihai metni/sürümü ne olacak?

## 8. Test yürütme sırası

1. SQL/RLS/GRANT/Storage policy testleri izole staging/test projesinde.
2. RPC testleri: anon, authenticated AAL1, AAL2 yönetici, sıradan personel, ödeme yetkili personel, başka müşterinin kimliği.
3. İstemci testleri: müşteri, yönetici, personel, ödeme yetkili personel ekranları.
4. Eşzamanlı ödeme kaydı, idempotency ve Storage yükleme/metadata hata senaryoları.
5. Eski gönderi ve mevcut müşteri dekont görüntüleme regresyonu.
6. Sonuçlar raporlanmadan Production veya canlı Supabase'e geçilmez.
