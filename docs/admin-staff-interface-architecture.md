# Yönetici ve Personel Ayrı Arayüz / Veri Katmanı Tasarımı

> Durum: Kaynak koduna dayalı mimari tasarım. Uygulama kodu, SQL, RLS, Storage veya canlı veritabanı değişikliği yapılmamıştır.

## 1. Mevcut kaynakta doğrulanan durum

İncelenen dosya: `admin.html` (feature/customer-requested-updates dalı).

- Yönetim paneli açılışında oturumdaki kullanıcı `business_admins` tablosunda doğrulanıyor.
- Yönetici paneli `auth.mfa.getAuthenticatorAssuranceLevel()` ile AAL2 arıyor; AAL2 yoksa TOTP doğrulama/kurulum akışı çalışıyor.
- Oturum belirli aralıklarla tekrar kontrol ediliyor.
- Panelin modül yükleyicisi tek bir yönetici ekranı: istatistik, gönderiler, müşteriler, marka, yıldız üyelikleri, kampanya ve katalog/ödeme yöntemi ayarları.
- Müşteri yönetimi sorgusu `profiles(user_id, full_name, phone)` alanlarını alıyor ve arama hem ad-soyad hem telefon üzerinde yapılıyor.
- Gönderi listesi `shipments` ile birlikte `shipment_items(*)` ve `shipment_operations(*)` alanlarını geniş biçimde yüklüyor.
- Gönderi listesi için müşteri profili ayrıca `full_name, phone` alanlarıyla alınıyor.
- Gönderi detayında ödeme ve operasyon verileri aynı panelde gösteriliyor.
- Ödeme dekontu `payment-receipts` Storage alanından okunuyor.

Bu nedenle mevcut `admin.html` personel için doğrudan yeniden kullanıma uygun bir güvenlik sınırı değildir.

## 2. Hedef mimari

### Yönetici arayüzü

- Mevcut `admin.html` Yöneticiye özel kalır.
- Giriş: `business_admins` üyeliği + AAL2.
- Yönetici müşteri telefon/e-posta/adres gibi kişisel iletişim verilerini görür.
- Tüm gönderiler, finansal alanlar, dekontlar, ayarlar, personel ve izin yönetimi mevcut Yönetici korumasıyla çalışır.
- Yönetici işlemleri sunucu tarafında tekrar doğrulanır; sadece sayfanın giriş kontrolüne güvenilmez.

### Personel arayüzü

- Ayrı `staff.html` dosyası ve ayrı oturum/izin kontrolü.
- Giriş: aktif personel üyeliği; görev/atama kapsamı her RPC çağrısında sunucuda kontrol edilir.
- Ekran yalnızca personelin işini yapması için gereken gönderileri ve operasyon alanlarını alır.
- Müşteri gösterimi yalnızca `full_name`; telefon, e-posta, açık adres, ilçe/şehir ve diğer kişisel iletişim alanları DTO'ya eklenmez.
- Personel arayüzü Yönetici modüllerini (finans merkezi, müşteri arama, ayarlar, kampanya, kategori/ödeme yöntemi, yıldız üyelikleri, personel yönetimi) içermez.
- Normal personel ödeme işlemi yapamaz.
- Ödeme yetkili personel, özel `payments.record` izni varsa yalnızca dekont yükleme + aynı işlemde `paid` işaretleme akışını kullanır. Bu izin müşteri iletişim verisini veya genel finans tablolarını açmaz.
- Personelin başka personel veya müşteri kayıtlarını arayabileceği genel bir arama alanı bulunmaz.

## 3. Personel DTO tasarımı

Personel liste/ayrıntı RPC'si için önerilen alanlar (nihai kolon/alan adları uygulama aşamasında doğrulanacak):

- Gönderi: insan okunabilir gönderi kodu, oluşturulma zamanı, operasyon aşaması, atanmış görev.
- Müşteri: yalnızca `full_name`.
- Operasyon: görev için gerekli kategori/ürün miktarları, fotoğraf/ürün inceleme durumu ve izin verilen aşama alanları.
- Ödeme yetkisi olmayan personel: ödeme tutarı, ödeme durumu, banka bilgisi, dekont, payment reference/note alanları DTO'da bulunmaz.
- Ödeme yetkili personel: sadece kendisine atanmış/işlem yapmaya yetkili gönderi için dekont yükleme ve ödeme kaydetme iş akışının gerektirdiği asgari durum bilgisi. Genel ödeme kayıt listesi veya finans raporu yok.

Personel RPC'si şu alanları hiçbir koşulda döndürmemeli:
- `profiles.phone`
- Auth e-posta adresi
- `addresses.address`, `city`, `district`, `label`
- `shipment_bank_recipients` içeriği
- `shipment_operations.payment_reference`, `payment_note`, genel finansal alanlar
- `settings_audit` kayıtları

## 4. Backend sınırları

1. Personel üyelik, aktiflik, görev ataması ve izin kontrolü her RPC çağrısında sunucu tarafında yapılır.
2. Personel UI'sı için doğrudan geniş tablo SELECT/UPDATE yetkisi verilmez.
3. Personel liste ve detayları dar alan döndüren RPC'lerden alınır.
4. Personel operasyon güncellemesi doğrudan `shipment_operations` INSERT/UPDATE ile yapılmaz.
5. Ödeme yetkili personelin dekont yüklemesi Storage policy + gönderi ataması + `payments.record` izniyle sınırlandırılır.
6. Ödeme işaretleme RPC'si dekont Storage nesnesini ve metadata kaydını doğrular; dekont yoksa `paid` işlemi reddedilir.
7. Dekont yükleme ve ödeme işaretleme tek kişinin tek akışında yapılır; ikinci onay/ikinci personel gerekmez.
8. Müşteri dekont görünürlüğünün mevcut davranışı korunur.
9. Yönetici müşteri kişisel veri erişimi AAL2 + `business_admins` ile devam eder.
10. Personel rolü `business_admins` tablosuna yazılmaz; kullanıcı metadata/JWT user_metadata rol beyanları yetki kaynağı yapılmaz.

## 5. Önerilen dosya sorumlulukları

| Dosya / katman | Sorumluluk |
|---|---|
| `admin.html` | Yalnızca Yönetici paneli; AAL2 ve tüm yönetim modülleri |
| `staff.html` | Personel paneli; dar operasyon görünümü |
| `index.html` | Müşteri uygulaması; kendi gönderi/sözleşme/iade/dekont akışları |
| Supabase private schema | Personel üyeliği, görev ataması, özel izinler ve güvenli yardımcı kontroller |
| Supabase RPC | Personel liste/detay/operasyon ve ödeme kaydetme işlemleri |
| RLS / GRANT | Personelin geniş tablolara doğrudan erişimini kapatan en az ayrıcalık sınırı |
| Storage policies | Dekont yükleme/okuma işlemlerini rol, görev ve gönderi kapsamıyla sınırlandırma |

## 6. Negatif güvenlik testleri

- Personel doğrudan `profiles` SELECT ile başka müşterinin telefonunu okuyamaz.
- Personel `addresses` SELECT ile müşteri açık adresini okuyamaz.
- Personel Yönetici panelini açamaz; `business_admins` üyeliği yoktur.
- Normal personel `staff.html` üzerinden ödeme kaydedemez.
- Ödeme yetkili personel başka gönderiye dekont yükleyemez.
- Ödeme yetkili personel müşteri telefon/e-posta/adresini göremez.
- Personel doğrudan `shipment_operations` üzerinden finansal alanları okuyamaz veya güncelleyemez.
- Personel rolünü veya iznini istemci payload'ıyla yükseltemez.
- Personel ataması/üyeliği kaldırıldıktan sonra eski oturumla RPC çağrısı reddedilir.
- AAL1 Yönetici hassas Yönetici RPC'lerine erişemez.
- Yönetici AAL2 müşteri iletişim alanlarını görüntüleyebilir.
- Müşteri yalnızca kendi gönderi ve mevcut dekontunu görüntüleyebilir.

## 7. Uygulama sırası

1. Personel veri modeli ve personel RPC tasarımını kesinleştir.
2. Personel rol/atama/izin tabloları için migration taslağı hazırla.
3. Personel DTO'su için RLS/GRANT/Storage tasarımını test ortamında doğrula.
4. Ayrı `staff.html` arayüzünü oluştur.
5. Mevcut `admin.html` Yönetici panelini koru; personel koşullu modüller ekleyerek karıştırma.
6. Dekont yükleme + ödeme kaydetme tek akışını güvenli RPC'ye bağla.
7. Müşteri arayüzü ve eski dekontlar için regresyon testi yap.
8. Tüm negatif güvenlik testleri geçmeden staging/Production geçişi yapma.

## 8. Açık kararlar

- Personel gönderi ataması tek tek mi yapılacak, yoksa ortak operasyon kuyruğu mu olacak?
- Normal personelin görebileceği ürün fotoğrafları ve gönderi operasyon alanlarının kesin kapsamı.
- Ödeme yetkili personel kendi yüklediği dekontu aynı akışta önizleyebilir; başka personelin dekontunu görme yetkisi varsayılan kapalı.
- Personel oturumunda AAL2 zorunlu olacak mı? Bu karar, ödeme yetkili personel için ayrıca güvenlik değerlendirmesiyle verilmeli.

Bu belge yalnızca mimari planı kaydeder; hiçbir canlı erişim iznini veya uygulama davranışını değiştirmez.
