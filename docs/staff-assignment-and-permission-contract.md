# ÇADIR OUTLET — Personel Atama ve Yetki Sözleşmesi Birleştirme

> Tarih: 6 Aralık 2026  
> Dal: `feature/customer-requested-updates`  
> Durum: Atama modeli kullanıcı tarafından onaylandı; bu belge hâlâ hedef tasarımdır, uygulama/migration/canlı yetki değişikliği değildir.

## 1. Amaç

Bu belge, mevcut personel atama, rol matrisi, erişim matrisi ve arayüz tasarım notlarında yer alan ortak kuralları tek bir hedef sözleşmede toplar. Belgelerdeki isim farklılıklarını görünür kılar; henüz karara bağlanmamış iş davranışlarını kesinleşmiş gibi sunmaz.

Kaynak belgeler:
- `docs/staff-assignment-model.md`
- `docs/staff-role-permission-matrix.md`
- `docs/role-permission-matrix.md`
- `docs/admin-staff-interface-architecture.md`
- `docs/access-matrix-and-security-test-plan.md`
- `docs/rpc-contracts-and-authorization-design.md`

## 2. Atama modeli

### Önerilen ilk sürüm: Yönetici ataması + atanmamış işler kuyruğu

İlk sürüm için önerilen davranış:
1. Yeni gönderi atanmamış olarak oluşur.
2. Yönetici, atanmamış gönderiyi uygun personele atar.
3. Personel yalnızca kendisine aktif atanmış gönderileri görür.
4. Yönetici atamayı değiştirebilir veya geri alabilir.
5. Atama iptal edildiği anda eski personelin sonraki sunucu çağrısı reddedilir.
6. Atama geçmişi silinmez; eski satır kapatılır ve geçmiş olarak tutulur.
7. Aynı gönderide aynı anda tek aktif ana sorumlu varsayılır. Birden fazla görevli gereksinimi ortaya çıkarsa model ayrıca genişletilir.

Ortak operasyon kuyruğu ve atomik claim/lease modeli ilk sürüm kapsamına alınmaz. Bu, iş hacmi gerektirirse sonraki aşamada yeniden değerlendirilebilir.

**Karar durumu (6 Aralık 2026):** Kullanıcı, Yönetici ataması + personelin yalnızca kendisine atanmış gönderileri görmesi modelini açıkça onayladı. Bu onay atama modelini kapsar; tek aktif sorumlu kısıtı, personel AAL2 seviyesi ve diğer açık iş kararlarını otomatik olarak onaylamaz. Henüz kodlanmış veya canlıya uygulanmış değildir.

## 3. Tek kanonik izin sözlüğü önerisi

Önceki belgelerde aynı kavram için farklı anahtarlar kullanılmıştır. Uygulama öncesinde tek sözlük seçilmesi gerekir.

| Kanonik öneri | Önceki belgelerde görülen karşılıklar | Yetki kapsamı |
|---|---|---|
| `shipment.view_assigned` | `shipments.view_assigned` | Atanmış gönderinin dar operasyon DTO'sunu görüntüleme |
| `shipment.weigh` | `weighing.record` | Atanmış gönderide tartım ve kabul/red verisini kaydetme |
| `shipment.stage_update` | `shipments.update_stage` | İzinli operasyon aşama geçişi |
| `returns.process` | `returns.process_assigned` | Atanmış gönderide izinli iade operasyon adımları |
| `payments.record` | Aynı | Dekont yükleme ve kontrollü paid işaretleme |

Kurallar:
- Bu tablo önerilen tek sözlüktür; migration veya mevcut veritabanında tanımlı izinler değildir.
- `shipment.view_assigned`, diğer operasyon izinlerinin önkoşuludur.
- `payments.record` hiçbir personele varsayılan olarak verilmez.
- İzin anahtarları serbest metin olarak istemciden kabul edilmez; sunucuda sabit allowlist kullanılır.
- İzin verme/geri alma yalnızca Yönetici AAL2 tarafından yapılır.
- İzin geri alındığında sonraki RPC çağrısı hemen reddedilir.

## 4. Personel işleminde üçlü yetki kontrolü

Her personel işleminde sunucu tarafında birlikte kontrol edilir:

1. Aktif personel üyeliği.
2. İstenen işlem için aktif kanonik izin.
3. İlgili gönderiye aktif atama.

Bunlara ek olarak gönderi aşaması, iptal/paid kilidi, beklenen revision ve idempotency kontrolü uygulanır.

İstemci ekranında buton gizlemek, gönderi UUID'sini bilmek veya istemci payload'ına izin adı eklemek yetki sağlamaz.

Yönetici ayrı güvenlik alanında kalır: mevcut `business_admins` üyeliği + AAL2. Personel üyeliği Yönetici rolüne dönüşmez.

## 5. Kişisel veri sınırı — değişmez kural

Personel ve ödeme yetkili personel için müşteri görünürlüğü:
- Müşterinin **ad-soyadı** gösterilebilir.
- Telefon numarası gösterilmez.
- E-posta gösterilmez.
- Açık adres, şehir/ilçe ve adres etiketi gösterilmez.
- Müşteri UUID'si ve auth metadata gereksiz yere DTO'ya eklenmez.
- Genel müşteri arama ekranı bulunmaz.

Ödeme izni bu sınırı genişletmez. Ödeme personeli de yalnızca atanmış gönderinin ödeme işlemi için gereken dar bilgiyi görür.

Personel doğrudan `profiles`, `addresses`, `shipments`, `shipment_operations` veya `settings_audit` tablolarına geniş SELECT/UPDATE alamaz. Personel ekranları alan allowlist'i olan RPC/DTO kullanır.

## 6. Ödeme izninin sınırı

`payments.record` yalnızca:
- Atanmış gönderiye dekont yükleme.
- Sunucunun doğruladığı dekont kanıtıyla ödemeyi `paid` işaretleme.

Bu izin şunları vermez:
- Genel finans raporu/CSV erişimi.
- Banka alıcısı, IBAN, ödeme referansı veya ödeme notu okuma.
- Başka gönderilerin ödeme kayıtlarını görme.
- Başka personelin dekontunu görüntüleme.
- Müşteri telefon/e-posta/adresini görme.
- Personel/izin/atama yönetimi.

Dekontu yükleyen kişi ile ödemeyi işaretleyen kişi ayrı ayrı kaydedilir; aynı kişi olabilmesi de mümkündür. İkinci onay/ikinci kişi şartı bu tasarımın parçası değildir.

Dekont yoksa `paid` geçişi sunucuda reddedilir. Storage upload ve DB metadata/paid işlemi farklı sistem sınırları olduğundan idempotency, bekleyen upload ve orphan temizliği ayrıca uygulanmalıdır.

### Dekont önizleme kararı

Belgelerde personelin kendi yüklediği dekontu önizleyebilmesi konusunda farklı ifadeler bulunuyor. Güvenli varsayılan:
- Personelin başka birinin yüklediği dekontu görmesi kapalı.
- Yükleme izni otomatik olarak genel okuma/indirme izni vermez.
- Kendi yüklediği dosyayı aynı akışta önizleme hakkı ayrı ve açık karar gerektirir.
- Yönetici AAL2 ve müşterinin mevcut dekont görünürlüğü korunur.

Bu konu onaylanmadan personel için genel Storage read policy oluşturulmaz.

## 7. Ekran ve dosya sınırları

| Yüzey | Sorumluluk |
|---|---|
| `admin.html` | Yönetici AAL2; tüm yönetim, atama, personel/izin, müşteri ve finans işlemleri |
| `staff.html` | Personel görev listesi ve dar operasyon DTO'su |
| `index.html` | Müşteri kendi gönderisi, sözleşme, kabul/red ve iade akışları |
| Personel RPC/DTO katmanı | Üyelik, izin, atama, durum ve alan allowlist kontrolleri |
| RLS/GRANT | Geniş hassas tablo erişimini engelleme |
| Storage policy | Dekont yükleme/okuma kapsamını gönderi ve personel iznine bağlama |

Mevcut `admin.html` personel ekranı olarak yeniden kullanılmaz; çünkü müşteri telefonu, geniş gönderi/operasyon alanları ve finansal modüller içerir.

## 8. AAL2 kararı

Yönetici işlemleri için mevcut AAL2 zorunluluğu korunur.

Personel oturumlarında AAL2 zorunluluğu, özellikle ödeme işlemleri için ayrıca karara bağlanmalıdır. Bu belge personel için AAL1/AAL2 tercihini kesinleştirmez. Karar verilene kadar hassas personel RPC'leri ve Storage politikaları için güvenlik seviyesi varsayılmaz.

## 9. Yetki testleri — ortak kabul kapısı

- Aktif üyeliği olmayan kullanıcı personel RPC'sine erişemez.
- Pasif personel eski oturumla yeni işlem yapamaz.
- İzin yoksa ilgili RPC doğrudan çağrıldığında reddedilir.
- Atama yoksa gönderi UUID'si bilinse bile liste/detay/işlem verisi dönmez.
- Başka personele atanmış gönderi açılamaz.
- Atama/izin geri alındıktan sonraki ilk çağrı reddedilir.
- `shipment.view_assigned` olmadan işlem izni veri döndürmez.
- Personel DTO'sunda müşteri ad-soyadı dışında kişisel iletişim verisi bulunmaz.
- Ödeme izni genel finans veya başka dekont erişimi vermez.
- Dekont olmadan paid işlemi yapılamaz.
- Personel doğrudan tablo sorgusu ile DTO sınırını aşamaz.
- Yönetici AAL1 ile korumalı yönetim işlemi yapamaz.
- Müşterinin kendi gönderi/dekont görünürlüğü ve Yönetici AAL2 akışı bozulmaz.

## 10. Uygulama öncesi açık kararlar

| Konu | Şu anki durum |
|---|---|
| Yönetici ataması + atanmamış işler kuyruğu | **Kullanıcı onayladı (6 Aralık 2026); uygulama bekliyor** |
| Tek aktif ana sorumlu | İlk sürüm önerisi; çoklu görevli ihtiyacı doğrulanmalı |
| Kanonik izin anahtarları | Öneri; uygulama öncesi sabitlenmeli |
| Personel AAL2 | Açık |
| Kendi yüklediği dekontu önizleme | Açık; varsayılan kapalı |
| Personelin ödeme yöntemini görmesi | Açık; ihtiyaç doğrulanmalı |
| Tartım ve kabul/red aynı kişide mi? | Operasyon kararı |
| İzinli aşama geçişlerinin kesin listesi | State machine ve iş akışı onayı gerekli |

## 11. Yapılmayan işlemler

Bu belge:
- Uygulama kodu oluşturmaz/değiştirmez.
- SQL veya migration oluşturmaz/çalıştırmaz.
- Canlı Supabase RLS, GRANT, RPC veya Storage policy değiştirmez.
- PR, merge veya deploy yapmaz.
- Açık iş kararlarını kullanıcı adına kesinleştirmez.

**Sonuç:** Personel erişiminin tek sözleşmesi; aktif üyelik + açık izin + aktif gönderi ataması + dar DTO olmalıdır. Ödeme izni bu güvenlik sınırını genişletmemelidir.
