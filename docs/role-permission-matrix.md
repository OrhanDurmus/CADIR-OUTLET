# ÇADIR OUTLET — Rol ve Yetki Matrisi

> Durum: Tasarım belgesi. Uygulama kodu, SQL migration, canlı veri veya yetki politikası değiştirilmemiştir. Bu matris mevcut şema denetimi ve müşteri gereksinimleri temelinde önerilen hedef erişim modelidir.

## 1. Roller

- **Anonim:** Oturum açmamış kullanıcı.
- **Müşteri:** Yalnızca kendi gönderi ve hesabıyla ilgili müşteri işlemlerini yapar.
- **Personel:** Aktif personel üyeliği ve aktif gönderi ataması kapsamındaki operasyonları yürütür.
- **Ödeme yetkili personel:** Personel rolüne ek olarak ayrı ve dar kapsamlı `payments.record` iznine sahiptir.
- **Yönetici:** `business_admins` üyeliği ve AAL2 doğrulamasıyla yönetim işlemlerini yapar.

Ödeme yetkisi ayrı bir personel alt rolüdür; müşterinin kişisel verilerine veya tüm finansal tablolara erişim sağlamaz.

## 2. Yetki matrisi

| İşlem / veri | Anonim | Müşteri | Personel | Ödeme yetkili | Yönetici |
|---|---|---|---|---|---|
| Kendi profilini görüntüleme | Hayır | Evet | Yalnızca görev DTO'sunda gerekli ad-soyad | Aynı | Evet |
| Telefon / e-posta / açık adres | Hayır | Kendi verisi | Hayır | Hayır | Evet, görev gereği |
| Gönderi oluşturma | Hayır | Evet | Hayır | Hayır | Yönetim ihtiyacına göre |
| Kendi gönderisini görüntüleme | Hayır | Evet | Yalnızca aktif atanmış görev DTO'su | Aynı | Evet |
| Atanmamış gönderileri görme | Hayır | Hayır | Hayır | Hayır | Evet |
| Başkasına atanmış gönderiyi görme | Hayır | Hayır | Hayır | Hayır | Evet |
| Operasyon durumunu güncelleme | Hayır | Hayır | Yalnızca izinli ve atanmış aşamada | Aynı | Evet |
| Ürün/kilo değerlendirmesi | Hayır | Hayır | Yalnızca ayrıca tanımlı operasyon izni varsa | Aynı | Evet |
| Onaylanan/reddedilen kilo kararı | Hayır | Hayır | Varsayılan hayır; açık iş izni gerekir | Aynı | Evet |
| İade talebini görüntüleme/işleme | Hayır | Kendi talebi | Yalnızca atanmış ve izinli operasyon adımı | Aynı | Evet |
| Ödeme yöntemini görme | Hayır | Kendi seçimi | Hayır; operasyon DTO'suna eklenmez | Hayır; ödeme işlemi için gerekli değilse gösterilmez | Evet |
| Ödeme durumunu görme | Hayır | Kendi gönderisi | Yalnızca iş akışı için gerekli sınırlı durum | Atanmış görevde gerekli durum | Evet |
| Dekont yükleme | Hayır | Mevcut müşteri akışı kapsamında | Hayır | Evet, atanmış gönderide | Evet |
| Dekontu okuma/indirme | Hayır | Mevcut müşteri kuralı kapsamında | Hayır | Varsayılan hayır; kendi yüklediği dosyayı görme ayrıca kararlaştırılmalı | Evet |
| Ödemeyi `paid` yapma | Hayır | Hayır | Hayır | Evet, dekont yükleme ile aynı kontrollü akışta | Evet |
| Ödeme referansı/notu | Hayır | Mevcut müşteri akışındaki sınırlar | Hayır | Hayır | Evet |
| Personel ekleme/pasifleştirme | Hayır | Hayır | Hayır | Hayır | Evet |
| Personel izni verme/geri alma | Hayır | Hayır | Hayır | Hayır | Evet |
| Gönderi atama/değiştirme | Hayır | Hayır | Hayır | Hayır | Evet |
| Genel denetim kayıtları | Hayır | Hayır | Hayır | Hayır | Evet |
| Sistem ayarları | Hayır | Hayır | Hayır | Hayır | Evet |

## 3. Operasyon izinlerinin ayrılması

Personel için tek bir geniş `staff` yetkisi yerine sabit ve dar izin kodları önerilir:

| İzin kodu | Kapsam |
|---|---|
| `shipments.view_assigned` | Aktif atanmış gönderinin operasyon DTO'sunu görüntüleme |
| `shipments.update_stage` | İzin verilen operasyon aşamasını güncelleme |
| `weighing.record` | Tartım verisini kaydetme |
| `assessment.record` | Onaylanan/reddedilen ürün ve kilo değerlendirmesini kaydetme |
| `returns.process` | İade/elden çıkarma talebinin izinli operasyon adımlarını yürütme |
| `payments.record` | Dekont yükleme ve ödeme durumunu tek kontrollü akışta `paid` yapma |

Bu kodlar öneridir; gerçek iş adımları müşteri onayıyla kesinleştirilmelidir. Personel üyeliği tek başına bu izinlerin tamamını vermemelidir.

## 4. Sunucu tarafı doğrulama

Her personel RPC çağrısı en az şu kontrolleri yapmalıdır:

1. Oturum açmış kullanıcı mevcut mu?
2. Kullanıcının aktif personel üyeliği var mı?
3. İstenen sabit izin kodu aktif mi?
4. Gönderi için aktif atama mevcut mu?
5. Gönderinin mevcut aşaması istenen işlemi destekliyor mu?
6. İşlem, ilgili durum geçişi ve mevcut veritabanı kısıtlarıyla uyumlu mu?
7. Ödeme işlemi ise ayrıca `payments.record` izni ve dekont kanıtı mevcut mu?

Kontroller ve veri değişikliği tek transaction/RPC içinde yapılmalıdır. İstemciden gelen `user_id`, rol, izin veya “yönetici” bayrağına güvenilmemelidir.

## 5. Mevcut şemayla ilgili uygulama riskleri

- `profiles` tablosunda telefon ve ad-soyad aynı satırdadır. RLS satır erişimini sınırlar; aynı tabloya SELECT izni verilmişse sütunları gizlemek için tek başına yeterli değildir. Personel için doğrudan geniş SELECT yerine dar RPC/DTO gerekir.
- `addresses` tablosuna personel SELECT erişimi verilmemelidir.
- `shipment_operations` içinde ödeme referansı/notu ve finansal alanlar bulunur. Personel bu tabloya doğrudan SELECT/UPDATE almamalıdır.
- `settings_audit` eski/yeni JSON içinde finansal alanlar içerebilir. Personel ve ödeme yetkili personel bu tabloyu okuyamamalıdır.
- `payment-receipts` bucket'ının mevcut müşteri ve Yönetici erişimi korunmalıdır. Personel için geniş bucket okuma politikası eklenmemelidir.
- Mevcut tartım hesaplama trigger'ı Yönetici/AAL2 kontrolüyle bağlantılıdır. Personel tartım güncellemesi için bu mantık rol kontrolünden ayrıştırılmadan güvenli biçimde açılamaz.
- Ödeme kanıtı yüklenmeden `paid` geçişi yapılmasını engelleyen sunucu tarafı kontrol gerekir; yalnızca butonu gizlemek yeterli değildir.

## 6. Olumsuz güvenlik testleri

1. Anonim kullanıcı tüm personel RPC'lerinden reddedilir.
2. Pasif personel üyeliği olan kullanıcı reddedilir.
3. Normal personel `payments.record` olmadan dekont yükleyemez ve `paid` yapamaz.
4. Ödeme yetkili personel de başka personele atanmış gönderide ödeme işlemi yapamaz.
5. Ödeme yetkisi olmayan personel izin kodunu istemci payload'ına ekleyerek yetki kazanamaz.
6. Personel `profiles` sorgusuyla telefon alamaz.
7. Personel `addresses` sorgusuyla adres alamaz.
8. Personel `shipment_operations` sorgusuyla ödeme referansı/notu veya finansal alanları alamaz.
9. Personel `settings_audit` kayıtlarını okuyamaz.
10. Personel başka bir gönderi ID'si göndererek görev kapsamını aşamaz.
11. Atama veya izin geri alındıktan sonra yeni RPC çağrısı reddedilir.
12. Dekont kanıtı yoksa ödeme RPC'si `paid` durumuna geçmez.
13. Yönetici AAL1 ile korumalı yönetim RPC'si çalıştıramaz.
14. Mevcut müşteri kendi gönderi ve dekont akışını kullanmaya devam eder.
15. Mevcut Yönetici AAL2 iş akışı korunur.

## 7. Açık kararlar

- Hangi personel hangi operasyon izinlerine sahip olacak?
- Tartım ile ürün kabul/red kararını aynı personel yapabilecek mi?
- İade/elden çıkarma işlemini kim yürütecek?
- Ödeme yetkili personel yalnızca yüklediği dekontu görüntüleyebilecek mi, yoksa yükleme sonrası dosya erişimi de kapalı mı kalacak?
- Personel oturumlarında AAL2 zorunlu olacak mı?

Bu kararlar kesinleşmeden izinler varsayılan olarak kapalı tutulmalıdır.
