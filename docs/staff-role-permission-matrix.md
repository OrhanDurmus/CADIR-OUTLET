# ÇADIR OUTLET — Personel Rol ve İzin Matrisi

Tarih: 5 Aralık 2026  
Dal: `feature/customer-requested-updates`  
Durum: Tasarım belgesi; canlı yetki veya veritabanı değişikliği değildir.

## 1. Temel model

Personel yetkisi tek bir genel "personel" rolüyle verilmez. Üç koşul birlikte aranır:

1. Kullanıcının aktif `staff_memberships` kaydı bulunur.
2. İşlem için gereken açık izin `staff_permission_grants` içinde aktiftir.
3. Gönderi üzerinde aktif `shipment_assignments` kaydı bulunur.

Bu üç koşul her sunucu RPC çağrısında yeniden doğrulanır. Arayüzde butonu gizlemek veya istemci tarafında rol kontrolü yapmak yetki kontrolü sayılmaz.

Yönetici ayrıcalıkları `business_admins` üyeliği + AAL2 üzerinden devam eder. Personel izinleri Yönetici yetkisi yerine geçmez.

## 2. Önerilen izin anahtarları

| İzin anahtarı | Kapsam | Verilmeyen yetkiler |
|---|---|---|
| `shipment.view_assigned` | Atanmış gönderinin dar operasyon özetini ve detayını görme | Telefon, e-posta, açık adres, IBAN, ödeme referansı/notu, genel müşteri listesi |
| `shipment.weigh` | Atanmış gönderide kategori bazlı tartım/kabul-red kaydı | Doğrudan tablo UPDATE, ödeme durumu değiştirme, ödeme tutarını istemciden belirleme |
| `shipment.stage_update` | Atanmış gönderinin izin verilen operasyon aşamasını ilerletme | Serbest aşama yazımı, iptal/arsiv/yönetici işlemleri, ödeme durumunu değiştirme |
| `returns.process` | Atanmış gönderinin iade/teslim operasyon adımlarını yürütme | Müşteri yerine iade/terk tercihi verme, ücret/mahsup kuralı belirleme |
| `payments.record` | Atanmış gönderiye dekont yükleme ve ayrı ödeme işaretleme işlemini yürütme | Genel finans raporları, banka alıcı/IBAN verisi, payment reference/note listesi, başka personelin dekontlarını okuma |

`shipment.view_assigned` her operasyon izninin önkoşulu olarak zorunlu kabul edilmelidir. İzinler ayrı ayrı verilir ve geri alınır. `payments.record` varsayılan olarak hiçbir personele verilmez.

## 3. İşlem matrisi

| İşlem | Normal personel | Tartım izni | Aşama izni | İade izni | Ödeme izni | Yönetici AAL2 |
|---|---:|---:|---:|---:|---:|---:|
| Atanmış gönderi özetini görme | Evet* | Evet* | Evet* | Evet* | Evet* | Evet |
| Atanmış gönderide ad-soyad görme | Evet* | Evet* | Evet* | Evet* | Evet* | Evet |
| Telefon/e-posta/açık adres görme | Hayır | Hayır | Hayır | Hayır | Hayır | Mevcut yönetici kapsamı |
| Kategori tartımı/kabul-red kaydı | Hayır | Evet | Hayır | Hayır | Hayır | Evet |
| Operasyon aşaması güncelleme | Hayır | Hayır | Evet | Hayır | Hayır | Evet |
| İade operasyonu işleme | Hayır | Hayır | Hayır | Evet | Hayır | Evet |
| Dekont yükleme | Hayır | Hayır | Hayır | Hayır | Evet | Evet |
| Ödemeyi paid işaretleme | Hayır | Hayır | Hayır | Hayır | Evet | Evet |
| Dekont görüntüleme/indirme | Hayır | Hayır | Hayır | Hayır | Varsayılan hayır** | Evet |
| Personel/izin/atama yönetimi | Hayır | Hayır | Hayır | Hayır | Hayır | Evet |
| Finans raporu/CSV | Hayır | Hayır | Hayır | Hayır | Hayır | Evet |
| Genel müşteri araması | Hayır | Hayır | Hayır | Hayır | Hayır | Mevcut yönetici kapsamı |

`*` Aktif üyelik + ilgili gönderiye aktif atama + `shipment.view_assigned` gerekir.  
`**` Personelin kendi yüklediği dekontu görüntüleme hakkı da ayrıca kararlaştırılmalıdır; yükleme izni otomatik okuma hakkı vermez.

## 4. DTO alan izin listesi

### Personel gönderi listesi

İzin verilen alanlar (iş ihtiyacı doğrulanarak):
- İnsan tarafından okunabilir gönderi kodu
- Oluşturulma tarihi
- İzin verilen operasyon aşaması
- Kategori etiketleri ve müşterinin bildirdiği kg
- Atama durumu ve personel için gerekli görev özeti
- Müşteri `full_name`

Varsayılan olarak hariç:
- `user_id`, müşteri UUID, auth metadata
- `phone`, e-posta
- `addresses.address/city/district/label`
- `payment_reference`, `payment_note`
- IBAN, hesap sahibi, banka alıcı snapshot'ı
- Dekont object path ve signed URL
- Genel finans kayıtları, audit JSON ve iç sistem hata ayrıntıları

### Tartım DTO'su

- Gönderi kodu ve müşteri ad-soyadı
- Kategori kodu/etiketi
- Müşterinin bildirdiği kg
- Yetkili kullanıcının girdiği kabul edilen ve reddedilen kg
- Sunucunun hesapladığı sonuçlar için gerekli, açıkça izin verilen alanlar

İstemciden fiyat, bonus, kesin ödeme tutarı veya ödeme durumu kabul edilmez. Hesaplama sunucu tarafında yapılır. Kabul/red miktarlarının toplamı ve negatif/limit dışı değerler sunucuda doğrulanır.

### Ödeme DTO'su

Ödeme izni olmayan personele ödeme tutarı, ödeme durumu, dekont veya banka bilgisi dönülmez.

Ödeme izni olan personele yalnızca atanmış gönderide şu işlemi tamamlamak için gereken bilgiler sunulur:
- Gönderi kodu ve müşteri ad-soyadı
- Sunucuda hesaplanmış ödenecek tutar (görev için gerçekten gerekliyse)
- Dekont yükleme durumu (var/yok; dosya yolu değil)
- Ödeme iş akışının durumu

IBAN, müşteri banka alıcı bilgisi, ödeme referansı/notu, genel ödeme listesi ve diğer gönderilerin dekontları dönülmez.

## 5. Yönetici kontrol yüzeyi

Yalnızca Yönetici AAL2:
- Personel oluşturma/pasifleştirme
- İzin verme/geri alma
- Gönderi atama/atamayı kaldırma
- Personel listesini ve işlem geçmişini görüntüleme
- Finans raporları ve tüm dekontları görüntüleme
- İş kararlarına bağlı ayar ve katalog yönetimi

Her değişiklikte actor, hedef personel/gönderi, önceki-yeni değer, zaman ve sonuç audit edilmelidir. İzin geri alındığında sonraki RPC çağrısı hemen reddedilmelidir; açık oturum veya eski istemci state'i erişimi sürdürmemelidir.

## 6. Yetki kontrol sırası

Her personel RPC'si:
1. `auth.uid()` doğrular.
2. Aktif personel üyeliğini doğrular.
3. Gerekli izin anahtarını doğrular.
4. Gönderinin aktif atamasını doğrular.
5. Gönderinin mevcut durumunun işleme uygunluğunu doğrular.
6. Yalnızca allowlist alanlarını döndürür/değiştirir.
7. Revizyon/idempotency kontrolü uygular.
8. Aktörü ve sonucu audit eder.

İşlem reddedildiğinde müşteri veya gönderi varlığını sızdırmayan genel hata döndürülür. Yönetici AAL2 kontrolü personel RPC'lerine gevşek bir alternatif olarak kullanılmaz; yönetici işlemleri ayrı fonksiyon sınırında kalır.

## 7. Uygulama öncesi kararlar

- Atama modeli: yalnızca Yönetici ataması mı, yoksa ortak kuyruk + atomik claim mi?
- Her personele `shipment.view_assigned` otomatik mi verilecek, yoksa ayrı mı?
- Personel AAL2 zorunluluğu ve oturum süresi.
- Ödeme personelinin kendi yüklediği dekontu görüntüleme hakkı.
- Aynı kişinin dekont yükleyip ödemeyi paid işaretlemesi kabul edilecek mi?
- İade personeli için gerçek durum adları ve yetkili geçişler.
- Operasyon personelinin hangi aşamaları güncelleyebileceği.

Bu kararlar verilmeden izin anahtarları ve DTO tasarımı uygulanabilir migration/RPC olarak kabul edilmemelidir.

## 8. Güvenlik testleri

- Aktif üyeliği olmayan kullanıcı tüm personel RPC'lerinde reddedilir.
- Pasif personel eski oturumla işlem yapamaz.
- İzni olmayan personel ilgili RPC'yi doğrudan çağırınca reddedilir.
- Ataması olmayan personel gönderi UUID'sini bilse bile detay veya işlem alamaz.
- Başka personele atanmış gönderi görünmez.
- `shipment.view_assigned` olmadan operasyon izni tek başına veri döndürmez.
- Normal personel telefon, e-posta, adres, IBAN ve dekont URL'si elde edemez.
- `payments.record` olmayan kullanıcı ödeme RPC'sini doğrudan çağırınca reddedilir.
- `payments.record` izni finans raporlarını veya başka dekontları açmaz.
- İzin geri alındıktan sonraki ilk çağrı reddedilir.
- Yönetici RPC'si AAL1 oturumda reddedilir.
- Müşteri kendi gönderi ve dekont erişimini korur; başka müşterinin verisini alamaz.
