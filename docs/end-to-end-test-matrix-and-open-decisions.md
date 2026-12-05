# ÇADIR OUTLET — Uçtan Uca Test Matrisi ve Açık Karar Kaydı

> Tarih: 5 Aralık 2026  
> Hedef dal: `feature/customer-requested-updates`  
> Durum: Tasarım/test hazırlığı. Uygulama kodu ve migration değildir.

## 1. Test ortamı ve güvenlik sınırları

Testler yalnızca izole geliştirme/test ortamında, sentetik kullanıcılar ve sentetik gönderilerle yürütülmelidir.

- Üretim müşteri verisi kullanılmaz.
- Canlı Supabase şemasına test amacıyla kayıt eklenmez/değiştirilmez.
- Migration, Storage policy, RPC veya deploy işlemi ayrıca açık onay olmadan yapılmaz.
- Testler hem olumlu akışları hem yetkisiz erişim denemelerini kapsar.
- RLS tek başına kolon gizliliği sağlamaz; personel arayüzüne yalnızca güvenli RPC DTO'ları dönmelidir.

## 2. Test aktörleri

| Aktör | Beklenen yetki sınırı |
|---|---|
| Müşteri A | Yalnızca kendi gönderileri, kendi sözleşme kabulü ve kendi dekont görünürlüğü |
| Müşteri B | Müşteri A'nın gönderi, fotoğraf, dekont ve kişisel verilerine erişemez |
| Normal personel | Aktif üyelik + ilgili operasyon izni + aktif gönderi ataması; yalnızca gerekli operasyon verileri |
| Ödeme yetkili personel | Normal personel sınırlarına ek olarak dar `payments.record` izni; dekont yükleme ve ödeme işaretleme |
| Yönetici | `business_admins` üyeliği + AAL2 ile yönetim işlemleri |
| Yönetici AAL1 | Hassas yönetim işlemlerine erişemez |
| Pasif personel | Hiçbir personel RPC'sini kullanamaz |

Not: Yukarıdaki izin anahtarları hedef tasarım adlarıdır; mevcut veritabanında bu personel/izin modeli henüz bulunmuyor.

## 3. Uçtan uca kabul testleri

### A. Gönderi oluşturma ve sözleşme

| ID | Senaryo | Beklenen sonuç |
|---|---|---|
| C-01 | Müşteri geçerli ürün, fotoğraf ve adresle; güncel sözleşmeyi kabul ederek gönderi oluşturur | Gönderi tek kez oluşturulur; kabul sürümü/hash'i, kullanıcı ve sunucu zamanı kaydedilir |
| C-02 | Müşteri sözleşmeyi kabul etmeden devam etmeye çalışır | Sunucu gönderi oluşturmayı reddeder; yalnızca arayüz kontrolü yeterli sayılmaz |
| C-03 | Müşteri başka kullanıcıya ait adres ID'si gönderir | İşlem reddedilir |
| C-04 | Fotoğraf path'i başka kullanıcı/request/kategori prefix'ine aittir | İşlem reddedilir |
| C-05 | Aynı idempotency anahtarı ve aynı payload tekrar gönderilir | Aynı gönderi ID'si döner; ikinci gönderi oluşmaz |
| C-06 | Aynı idempotency anahtarı farklı payload ile kullanılır | İşlem reddedilir |
| C-07 | Kategori pasif veya ödeme yöntemi devre dışıdır | Gönderi oluşturulmaz |
| C-08 | İstemci fiyat/bonus değerini manipüle eder | Sunucu ayar snapshot'ı esas alınır; istemci değeri kabul edilmez |

### B. Tartım ve kabul/red kilo ayrımı

| ID | Senaryo | Beklenen sonuç |
|---|---|---|
| W-01 | Atanmış ve `weighing.record` izni olan personel tartım kaydeder | Yetkili RPC işlemi kabul eder; ağırlık ve tutar sunucuda hesaplanır |
| W-02 | İzni olmayan personel tartım RPC'sini çağırır | Reddedilir |
| W-03 | Aktif ataması olmayan personel gönderi ID'sini bilir | Reddedilir |
| W-04 | Pasif/üyeliği iptal edilmiş personel çağrı yapar | Reddedilir |
| W-05 | Personel doğrudan mevcut hesaplama fonksiyonunu çağırır | Yönetici AAL2 kontrolünü aşamaz |
| W-06 | Müşteri 6 kg gönderir; 4 kg kabul, 2 kg red kaydedilir | Toplam/alt toplam tutarlılığı korunur; müşteri iki ayrı liste görür |
| W-07 | Negatif, aşırı hassasiyetli veya geçersiz kategori kilosu gönderilir | Reddedilir |
| W-08 | Ödenmiş gönderinin kilo/tutarı değiştirilmeye çalışılır | Mevcut paid koruması işlemi reddeder |
| W-09 | Aynı gönderi üzerinde iki personel eş zamanlı işlem yapar | Kilit/versiyon/claim kontrolü ile kayıp güncelleme engellenir |

### C. Reddedilen ürünlerin iadesi veya bırakılması

| ID | Senaryo | Beklenen sonuç |
|---|---|---|
| R-01 | Müşteri reddedilen ürünleri geri istemeyi seçer | İade talebi ve durum geçmişi oluşur |
| R-02 | Müşteri reddedilen ürünleri bırakmayı seçer | Açık ve geri alınamaz/geri alınabilir kuralına uygun tercih kaydı oluşur |
| R-03 | Müşteri aynı talebi tekrar gönderir | Yinelenen talep oluşmaz |
| R-04 | Yetkisiz personel iade durumunu değiştirir | Reddedilir |
| R-05 | İade kargosu henüz ücretlendirilmemiştir | Tutar uydurulmaz; gönderim/ücret adımı beklemede kalır |

### D. Dekont ve ödeme

| ID | Senaryo | Beklenen sonuç |
|---|---|---|
| P-01 | Ödeme izni olmayan personel dekont yüklemeyi dener | Reddedilir |
| P-02 | Ödeme izni olan ve atanmış personel geçerli dekont yükler | Dosya private bucket'a kaydedilir; yükleyen ID ve sunucu zamanı tutulur |
| P-03 | Dekont yüklenmeden ödeme `paid` yapılmaya çalışılır | Reddedilir |
| P-04 | Dekont yüklendikten sonra ödeme yetkili personel ödemeyi işaretler | `paid` geçişi ve işaretleyen ID/zamanı kaydedilir |
| P-05 | Dekontu yükleyen ve ödemeyi işaretleyen farklı kişilerdir | Her iki aktör ayrı ayrı doğru kaydedilir |
| P-06 | Yanlış MIME, aşırı dosya boyutu veya geçersiz path kullanılır | Yükleme reddedilir |
| P-07 | Storage yüklemesi başarılı, metadata yazımı başarısız olur | Yeniden deneme güvenli olur; sahipsiz dosya temizlenebilir |
| P-08 | DB ödeme işlemi başarısız olur | Gönderi paid görünmez; dekont kaydı tutarlı bekleme durumunda kalır |
| P-09 | Ödeme tamamlandıktan sonra tutar/referans değiştirilmeye çalışılır | Mevcut finansal korumalar işlemi reddeder |
| P-10 | Müşteri ödeme tamamlandıktan sonra kendi dekontunu açar | Mevcut müşteri okuma kuralı korunur |
| P-11 | Personel başka müşterinin dekontunu okumayı dener | Reddedilir |
| P-12 | Normal personel ödeme referansı/notu/audit verisini sorgular | Veri dönmez |

### E. Kişisel veri ve rol izolasyonu

| ID | Senaryo | Beklenen sonuç |
|---|---|---|
| S-01 | Normal personel atanmış gönderiyi açar | Müşterinin yalnızca ad-soyadı ve operasyon için gerekli gönderi bilgisi görünür |
| S-02 | Personel telefon, e-posta veya açık adres alanlarını ister | DTO/API bu alanları döndürmez |
| S-03 | Ödeme personeli ödeme ekranını açar | Ödeme işlemi için gerekli sınırlı bilgi görünür; kişisel veri kapsamı genişlemez |
| S-04 | Personel doğrudan `profiles`, `addresses`, `shipments`, `shipment_operations` veya audit tablolarını sorgular | Hassas tablo erişimi verilmediği için reddedilir |
| S-05 | Müşteri B, Müşteri A'nın gönderi UUID'sini kullanır | Erişim reddedilir |
| S-06 | Yönetici AAL1 ile yönetim RPC'si çağırır | Reddedilir |
| S-07 | Yönetici AAL2 ile personel izni/ataması değiştirir | İşlem audit kaydıyla tamamlanır |

### F. Müşteri arayüzü ve teknik kayıt

| ID | Senaryo | Beklenen sonuç |
|---|---|---|
| U-01 | Müşteri gönderi detayını açar | Ham UUID yerine okunabilir gönderi kodu gösterilir |
| U-02 | Müşteri gönderi geçmişini açar | Tarih, durum ve anlaşılır açıklamalar gösterilir |
| U-03 | Müşteri onaylanan/onaylanmayan ürün sekmelerini açar | Kilo ve kategori listeleri birbirinden ayrıdır |
| U-04 | Yönetici gönderi detayını açar | Seçilen ödeme yöntemi görünür |

## 4. Açık iş kararları — uygulama öncesi kapanmalı

Bu maddeler kaynak koddan çıkarılamaz; iş sahibinin kararı gerekir. Karar verilene kadar ilgili özellikte varsayım yapılıp kodlanmamalıdır.

| Karar ID | Konu | Seçenekler / netleştirilecek nokta | Önerilen güvenli varsayılan |
|---|---|---|---|
| D-01 | Personel gönderi dağıtımı | Yönetici ataması / ortak kuyruk / süreli sahiplenme | Açık müşteri verisi erişimini azaltmak için Yönetici ataması |
| D-02 | Personel operasyon izinleri | Tartım, kabul-red, aşama güncelleme, iade işleme ayrı mı? | Her işlem için ayrı dar izin |
| D-03 | Atama kapsamı | Tek gönderi / toplu atama / vardiya | Tekil gönderi atamasıyla başlamak |
| D-04 | Reddedilen ürün iadesi | Tüm red ürünleri mi, kısmi kilo seçimi mi? | Müşteri açıkça seçmeden otomatik karar verilmemesi |
| D-05 | İade kargo ücreti | Sabit ücret / gerçek kargo bedeli / ödeme yöntemi | Ücret tutarı belirlenmeden iade gönderimini tamamlamamak |
| D-06 | Ürünleri bırakma | Ücretsiz bırakma mı, bedel/mahsuplaşma var mı? | Ticari karşılık netleşmeden ücret/ödeme varsaymamak |
| D-07 | Dekont görünürlüğü | Yükleyen kendi dosyasını görebilsin mi? | Personel için varsayılan olarak görüntüleme yok; Yönetici erişimi devam |
| D-08 | Ödeme işaretleme | Yükleyen kişi aynı anda paid yapabilir mi? | Aynı kişi yapabilir; her iki eylem audit edilir |
| D-09 | Personel oturum güvencesi | AAL2 personel için zorunlu mu? | Hassas ödeme ve yönetim işlemlerinde güçlü oturum; nihai auth kararı ayrıca belgelenmeli |
| D-10 | Sözleşme metni | Metin, sürümleme ve yürürlük tarihi | Kullanıcı metni sağlamadan sözleşme içeriği üretilmemeli |
| D-11 | Gönderi kodu | Format ve benzersizlik | UUID'den ayrı, sunucu tarafından üretilen tahmin edilmesi zor olmayan insan-okur kod |
| D-12 | Müşteri ad-soyad gösterimi | Hangi operasyon ekranlarında? | Sadece atanmış gönderide, gerekli personel rolüne |
| D-13 | Kilo ve tutar hesabı | Red ürünlerin ödeme tutarına etkisi | Onaylanan kilo/tutarın finansal etkisi iş kuralı olarak kesinleştirilmeli |

## 5. Uygulama öncesi tamamlanma kapısı

Uygulama koduna geçmeden önce:
- [ ] D-01–D-13 kararları kapatıldı veya kapsam dışı bırakıldı.
- [ ] Personel izin anahtarları ve ekran/işlem eşlemesi onaylandı.
- [ ] RPC giriş noktaları ve DTO alan listeleri onaylandı.
- [ ] Dekont upload/metadata/paid sırası ve hata telafisi onaylandı.
- [ ] Kilo, red ürün, iade ve ödeme tutarı hesaplama kuralı kesinleşti.
- [ ] Sözleşme metni ve sürümleme yöntemi sağlandı.
- [ ] İzole test projesi/ortamı doğrulandı.
- [ ] Test verilerinin sentetik olacağı doğrulandı.

## 6. Bu belgenin kapsamı dışında kalanlar

Bu belge:
- Migration değildir.
- SQL çalıştırma talimatı değildir.
- Canlı tablo/policy/RPC değişikliği yapmaz.
- Uygulama kodunun tamamlandığı anlamına gelmez.
- Müşteriyle kararlaştırılmamış ticari şartları kesinleştirmez.

**Sonuç:** Gereksinimlerin teknik kabul ölçütleri artık test edilebilir hale getirildi. Açık iş kararları kapatılmadan özellikle iade, dekont görünürlüğü ve personel atama davranışları kodlanmamalıdır.
