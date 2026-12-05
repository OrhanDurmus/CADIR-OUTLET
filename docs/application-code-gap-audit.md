# ÇADIR OUTLET — Uygulama Kodu Boşluk Denetimi

Tarih: 5 Aralık 2026  
İncelenen dal: `feature/customer-requested-updates`  
İncelenen kaynaklar: `admin.html`, `index.html`, mevcut RPC tasarım ve Supabase erişim belgeleri.

> Bu belge kaynak kodun statik incelemesidir. Uygulama çalıştırılmadı; gerçek müşteri verisi kullanılmadı. Bu denetim sırasında uygulama kodu veya Supabase şeması değiştirilmedi.

## 1. Dal ve kapsam doğrulaması

- İncelenen dalın ucu: `f10c50206b07fc3a8670063e437b7a6ecb04935a`.
- Depo kökünde `admin.html` ve `index.html` mevcut.
- Kök listesinde ayrı bir `staff.html` bulunmuyor.
- Bu dalda önceki çalışma kapsamında yalnızca `docs/` belgeleri eklenmişti; uygulama dosyaları bu denetimde değiştirilmedi.
- `README.md` dosyası yalnızca 14 bayt; uygulama mimarisi için anlamlı bir açıklama sunmuyor.

## 2. Mevcut uygulama akışından doğrulananlar

### Yönetici arayüzü — `admin.html`

1. Yönetici girişi Supabase Auth e-posta/şifre ile yapılıyor. `business_admins` üyeliği kontrol ediliyor; yönetim ekranı için AAL2 aranıyor.
2. Gönderi listesi `shipments`, `shipment_items`, `shipment_operations` tablolarından doğrudan istemci sorgusuyla yükleniyor.
3. Müşteri kimlik bilgileri `profiles` tablosundan `user_id,full_name,phone` alanlarıyla çekiliyor. Yönetici kartında hem ad soyad hem telefon gösteriliyor.
4. Gönderi kartında teknik kayıt alanı hem gönderi UUID'sini hem müşteri UUID'sini gösteriyor.
5. Yönetici formunda gerçek aşama değerleri şu şekilde tanımlı:
   - `pending` — Talep alındı
   - `in_transit` — Kargoda
   - `received` — Teslim alındı
   - `weighed` — Tartıldı
   - `completed` — Tamamlandı
   - `rejected` — Reddedildi
6. Yönetici gönderi formu aşama, takip numarası, gerçek toplam ağırlık, kesin ödeme tutarı, ödeme durumu, ödeme referansı ve ödeme notunu düzenliyor.
7. Kategori bazlı tartım girdileri `shipment_items` satırlarından oluşturuluyor ve `shipment_operations.actual_items` JSON alanına yazılacak şekilde hazırlanıyor. Bu, kategori bazlı gerçek ağırlık kaydının başlangıç altyapısının bulunduğunu gösteriyor; ancak kabul/red ayrımı veya reddedilen ürün kararı mevcut formda görünmüyor.
8. Dekont bölümü yalnızca `payment_status === 'paid'` olduğunda oluşturuluyor. Bu bölümden dosya `payment-receipts` bucket'ına `<shipment_id>/receipt` yoluyla yükleniyor.
9. Yönetici listesi sorgusunda gönderinin `payment_method` veya `payment_label` alanı seçilmiyor; kart başlığında da seçilmiş ödeme yöntemi gösterilmiyor.
10. Yönetici gönderi listesinde müşteri telefonu arama alanına dahil ediliyor.

### Müşteri arayüzü — `index.html`

1. Müşteri fotoğrafları yükledikten sonra doğrudan ödeme/sonraki adıma geçebiliyor. Fotoğraf akışı ile `submit_photo_shipment` çağrısı arasında sözleşme kabulü veya kabul kaydı görünmüyor.
2. Gönderi oluşturma sırasında `submit_photo_shipment` RPC'sine `p_request, p_address, p_payment, p_items, p_counts, p_photos` gönderiliyor.
3. Müşteri gönderi geçmişi `shipments`, `shipment_items`, `shipment_operations` ilişkilerini doğrudan sorguluyor.
4. Müşteri tarafında gönderi kodu `CO-` + UUID'nin ilk sekiz karakteri olarak oluşturuluyor. Teknik UUID yerine okunabilir kısa kodun temel sunum biçimi zaten var.
5. Müşteri detayında kargo takip numarası, tartılan toplam ağırlık, kesin ödeme ve ödeme yöntemi gösteriliyor. Ödeme tamamlanınca dekont indirme alanı açılıyor.
6. Müşteri tarafında reddedilen ürün kilogramı için ayrı sekme, iade/terk tercihi veya iade takibi görünmüyor.
7. Müşteri profilinde ad soyad ve telefon alanları bulunuyor; bunlar müşteri hesabının kendi profil ekranı.

## 3. Yedi talebe göre kod boşlukları

| Talep | Kaynakta görülen mevcut durum | Kod düzeyindeki boşluk |
|---|---|---|
| 1. Kabul/red kilogramı | Kategori bazlı gerçek tartım girdisi var; toplam gerçek kg ve ödeme hesaplanıyor. | Her kategori/ürün için kabul edilen ve reddedilen kg ayrımı, müşteri detayında iki ayrı sekme ve toplamların tutarlılık kontrolü yok. |
| 2. Reddedilen ürünü iade etme veya bırakma | `rejected` aşaması var. | Müşteri kararı, iade gönderisi, kargo ücreti, iade durumları ve terk/mahsuplaşma akışı yok. |
| 3. Ödeme/gönderi öncesi zorunlu sözleşme | Fotoğraf yükleme ve gönderi RPC akışı var. | Sözleşme gösterimi, zorunlu kabul, sürüm/hash/zaman kaydı ve RPC tarafında kabul doğrulaması yok. |
| 4. Gönderiyi güncellemeden önce dekont | Yönetici formunda ödeme durumu düzenleniyor; dekont yükleme yalnızca ödeme `paid` olduktan sonra açılıyor. | İstenen sıra ters: önce dekont yüklenmeli, sonra ödeme tamamlandı olarak işaretlenebilmeli. Form gönderimi de dekont kaydı olmadan engellenmeli. |
| 5. Personel ödeme izni | Ayrı personel ekranı/üyelik/izin yönetimi görünmüyor. | Personel üyeliği, dar kapsamlı izin verme/geri alma, sunucu tarafı yetki kontrolü ve personel işlemlerinin denetim kaydı yok. |
| 6. Yönetici kartında seçilen ödeme yöntemi | Müşteri gönderi kaydında ödeme yöntemi tutuluyor; müşteri ekranında gösteriliyor. | Yönetici gönderi liste sorgusu ödeme yöntemi alanlarını seçmiyor ve kartta göstermiyor. |
| 7. Teknik kayıt bilgisini anlaşılır hale getirme | Müşteri görünümünde `CO-XXXXXXXX` kısa gönderi kodu var. | Yönetici teknik kayıt alanı tam gönderi ve müşteri UUID'sini gösteriyor. Müşteri tarafındaki gönderi kodunun kalıcı/tekil iş kuralı olup olmadığı ayrıca doğrulanmalı. |

## 4. Güvenlik ve mimari riskler

### 4.1 Personel için mevcut doğrudan tablo erişimi uygun değil

Yönetici ekranı doğrudan tabloları sorguluyor. Bu mevcut yönetici erişim modelinin parçası; ancak aynı sorguları personel ekranına kopyalamak güvenli olmaz. Özellikle:

- `profiles` sorgusu `full_name` ile birlikte `phone` alanını da döndürüyor.
- `shipment_operations(*)` ödeme referansı/notu ve finansal alanları da döndürebilir.
- `shipment_bank_recipients` IBAN ve hesap sahibi bilgisini içeriyor.
- Dekont bucket'ı hassas dosya içeriyor.

Personel arayüzü için doğrudan tablo SELECT/UPDATE yerine dar alan listeli, sunucuda üyelik + izin + gönderi ataması kontrolü yapan RPC/DTO yaklaşımı gereklidir. Personel görünümünde müşteri ad soyadı dışında telefon, e-posta ve açık adres gösterilmemelidir.

### 4.2 Dekont yükleme ve ödeme işaretleme sırası çakışıyor

İstenen iş akışı:
1. Yetkili kullanıcı dekontu yükler.
2. Sistem dosya kaydını ve yükleyeni kaydeder.
3. Yetkili kullanıcı ödemeyi tamamlandı olarak işaretler.
4. Gönderi güncelleme/ilerletme işlemi dekont yoksa reddedilir.

Mevcut yönetici arayüzü ise dekont yükleme alanını yalnızca ödeme zaten `paid` olduğunda gösteriyor. Önceki Supabase Storage politika denetiminde de `receipt_admin_upload` politikasının ödeme `paid` olmasını şart koştuğu saptanmıştı. Bu nedenle yalnızca arayüz değişikliği yeterli değildir; Storage politikası, metadata/RPC ve ödeme durum geçişi birlikte yeniden tasarlanmalıdır. Canlı politika bu çalışma kapsamında değiştirilmemiştir.

### 4.3 Kategori bazlı tartım ve kabul/red hesabı

Mevcut `actual_items` alanı kategori bazlı gerçek tartımı taşıyor. Fakat kabul edilen ve reddedilen kg aynı şey değildir. Yeni modelde her kategori için:
- bildirilen kg,
- kabul edilen kg,
- reddedilen kg,
- varsa tartım/inceleme notu

birbirinden ayrı ve toplamı doğrulanabilir olmalıdır. Ödeme hesabının yalnızca kabul edilen kg üzerinden mi yapılacağı iş kararı olarak kesinleştirilmeden formül kodlanmamalıdır.

### 4.4 Kısa gönderi kodu

Müşteri ekranında UUID'den türetilen ilk sekiz karakter gösteriliyor. Bu mevcut UX iyileştirmesi için başlangıçtır; fakat çakışma yönetimi ve kalıcı benzersiz kod garantisi vermez. Yeni kod üretimi veritabanında benzersiz kısıtla sağlanmalı; tam UUID yalnızca yetkili teknik inceleme bağlamında kalmalıdır.

## 5. Önerilen uygulama sırası

1. **Kritik ödeme akışı:** Dekontu önce yükleme, yükleyen kimliği/zamanı, sonra ödeme işaretleme; Storage ve RPC yetkileriyle birlikte.
2. **Tartım veri modeli:** Kategori bazında kabul/red kg; ödeme formülünü iş kararıyla bağlama.
3. **Personel yetki altyapısı:** Üyelik, dar izinler, gönderi ataması, RPC DTO'ları ve audit.
4. **Personel arayüzü:** Ayrı `staff.html`; ad soyad dışındaki müşteri iletişim/adres verileri kapalı.
5. **Müşteri sözleşmesi:** Fotoğraf akışından sonraki adımda zorunlu kabul ve sunucu tarafı kabul kaydı.
6. **Reddedilen ürün akışı:** Müşteri kararı, iade/terk ve personel işlem adımları.
7. **Yönetici görünümü:** Seçilen ödeme yöntemi ve anlaşılır gönderi referansı.
8. **Uçtan uca test:** Özellikle yetkisiz personel erişimi, dekontsuz ödeme, tekrar RPC, eşzamanlı güncelleme, müşteri PII sızıntısı ve iade sınırları.

## 6. Bu denetimde yapılmayanlar

- Uygulama HTML/JS dosyaları değiştirilmedi.
- Yeni personel sayfası oluşturulmadı.
- Supabase tablosu, RPC, trigger, RLS veya Storage politikası değiştirilmedi.
- Migration hazırlanıp uygulanmadı.
- Test veya deploy çalıştırılmadı.
- PR açılmadı ve `main` dalına dokunulmadı.

## 7. Uygulamaya geçmeden önce açık kalması gereken iş kararları

- Kabul edilen kg üzerinden ödeme hesaplanması ve reddedilen kg'nin fiyat/bonus etkisi.
- Reddedilen ürünlerin kısmi mi, tamamının mı iade edilebileceği.
- İade kargo ücretinin belirlenmesi ve tahsil şekli.
- Ürünü bırakma/terk kararının mali sonucu.
- Personel atamasının yönetici ataması mı, ortak kuyruk/claim modeli mi olacağı.
- Dekontu yükleyen personelin aynı zamanda ödemeyi işaretleyip işaretleyemeyeceği.
- Personelin kendi yüklediği dekontu görüntüleyip indirebilmesi.
- Personel işlemlerinde AAL2 gerekip gerekmediği.
- Sözleşme metni ve sürümünün müşteri tarafından sağlanması.
- Kısa gönderi kodunun biçimi ve benzersizlik garantisi.
