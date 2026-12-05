# ÇADIR OUTLET — RPC, Ekran ve Veri Alanı Eşleştirme Sözleşmesi

> Tarih: 6 Aralık 2026  
> Dal: `feature/customer-requested-updates`  
> Durum: Kaynak belgelerinden türetilmiş hedef eşleştirme; uygulama kodu veya migration değildir.

## 1. Amaç

Bu belge, Yönetici, Personel ve Müşteri ekranlarındaki eylemleri hedef sunucu RPC sözleşmeleriyle eşleştirir. Hedef RPC adları tasarım adlarıdır; mevcut Supabase fonksiyonları oldukları anlamına gelmez.

İlkeler:
- Personel için ayrı `staff.html`; mevcut `admin.html` Yönetici AAL2 alanında kalır.
- Personel verisi dar DTO ile gelir; doğrudan geniş tablo SELECT/UPDATE yoktur.
- Personel müşteri ad-soyadını görebilir; telefon, e-posta ve açık adres göremez.
- Ödeme izni ayrı ve dar kalır.
- Her değiştirici eylem sunucuda yetki, atama, durum, revision/idempotency ve audit kontrollerinden geçer.
- Genel “Gönderiyi Güncelle” tek çağrıyla ilgisiz alanları birlikte yazmaz.

## 2. Ekran → RPC eşleştirmesi

| Ekran / kullanıcı eylemi | Hedef RPC | Yetki | Temel girdi | Başarı sonucu |
|---|---|---|---|---|
| Yönetici personel listesini açar | `admin_get_staff_roster` | business_admins + AAL2 | sayfalama | Personel, aktiflik ve izin özeti |
| Yönetici personel ekler | `admin_create_staff` | business_admins + AAL2 | auth user ID | Aktif/pasif başlangıç üyeliği; audit |
| Yönetici personeli pasifleştirir/etkinleştirir | `admin_set_staff_status` | business_admins + AAL2 | membership ID, status, expected revision | Üyelik durumu; atama etkisizleştirme; audit |
| Yönetici izin verir | `admin_grant_staff_permission` | business_admins + AAL2 | membership ID, kanonik izin | Aktif izin kaydı; audit |
| Yönetici izni geri alır | `admin_revoke_staff_permission` | business_admins + AAL2 | membership ID, kanonik izin | İzin kapanır; sonraki çağrı reddedilir |
| Yönetici atanmamış gönderileri inceler | Yönetici gönderi DTO'su (mevcut admin okuma yüzeyi veya hedef RPC) | business_admins + AAL2 | filtre/sayfalama | Atanmamış işler |
| Yönetici gönderiyi personele atar | `admin_assign_shipment` | business_admins + AAL2 | shipment ID, membership ID | Aktif atama; audit |
| Yönetici atamayı kaldırır | `admin_revoke_shipment_assignment` | business_admins + AAL2 | assignment ID, expected revision | Atama kapanır; geçmiş korunur |
| Personel görev listesini açar | `staff_get_assigned_shipments` | aktif üyelik + `shipment.view_assigned` | cursor, page size | Dar görev listesi |
| Personel gönderi detayını açar | `staff_get_shipment_detail` | aktif üyelik + `shipment.view_assigned` + aktif atama | shipment ID | Dar operasyon DTO'su |
| Personel tartımı kaydeder | `staff_record_weighing` | `shipment.weigh` + aktif üyelik/atama | kategori satırları, expected revision, idempotency key | Kategori tartım/kabul/red ve sunucu hesapları |
| Personel aşamayı ilerletir | `staff_update_shipment_stage` | `shipment.stage_update` + aktif üyelik/atama | hedef stage, revision, idempotency key | İzinli state transition; audit |
| Personel iade operasyonu yürütür | `staff_process_return` | `returns.process` + aktif üyelik/atama | return ID, hedef durum, revision | İzinli iade adımı; audit |
| Ödeme personeli dekont yükleme kaydı oluşturur | `staff_register_payment_proof` | `payments.record` + aktif üyelik/atama | shipment ID, tek kullanımlık upload token, idempotency | Proof metadata; yükleyen ve zaman |
| Ödeme personeli ödemeyi işler | `staff_mark_shipment_paid` | `payments.record` + aktif üyelik/atama | shipment ID, proof ID, idempotency | Paid geçişi; işaretleyen ve zaman |
| Müşteri reddedilen ürün tercihi verir | `customer_set_rejected_goods_decision` | auth.uid() gönderi sahibi | shipment ID, return/forfeit, idempotency | Müşteri kararı ve zaman |
| Müşteri kendi gönderi detayını açar | `customer_get_shipment_detail` (hedef DTO) | auth.uid() gönderi sahibi | shipment ID | Kendi gönderi, tartım, karar ve uygun dekont görünümü |
| Müşteri gönderi oluşturur ve sözleşmeyi kabul eder | Mevcut `submit_photo_shipment` için hedef genişletme | authenticated + sahiplik kontrolleri | mevcut payload + sunucu doğrulamalı sözleşme kabul referansı | Gönderi ve sözleşme kabulü aynı transaction |

## 3. Personel DTO alan eşleştirmesi

### 3.1 Görev listesi

Dönmesi önerilen alanlar:
- İnsan-okur gönderi kodu
- Oluşturulma zamanı
- Operasyon aşaması
- Müşteri ad-soyadı
- Görev için gerekli kategori/ürün özeti
- Aktif atama kimliği (yalnızca gerekli opaque referans)
- Revision

Kesinlikle dönmemesi gerekenler:
- Telefon, e-posta, açık adres, şehir/ilçe
- Müşteri UUID/auth metadata
- IBAN/banka alıcısı
- Ödeme referansı/notu
- Dekont path veya imzalı URL
- Genel audit JSON ve finans tabloları

### 3.2 Tartım detayı

Dönmesi gerekenler:
- Gönderi kodu, tarih, müşteri ad-soyadı
- Kategori kodu ve ekranda gösterilecek etiket
- Müşterinin beyan ettiği kilo
- Mevcut tartım revizyonu
- Personelin yapmaya yetkili olduğu işlem özeti

Yazılabilir girdi:
- kategori kodu
- measured_kg
- accepted_kg
- rejected_kg
- expected_revision
- idempotency_key

İstemciden kabul edilmeyecek finansal alanlar:
- unit_price
- bonus
- approved_amount / total_amount
- payment_status / paid_at
Bunlar sunucu tarafında hesaplanır veya ayrı ödeme RPC'sine aittir.

### 3.3 Ödeme DTO'su

Ödeme izni olmayan personele ödeme tutarı, dekont var/yok bilgisi veya finansal kayıt dönülmez.

Ödeme yetkili personele yalnızca atanmış görev için gerekli:
- gönderi kodu
- müşteri ad-soyadı
- gerekiyorsa sunucuda hesaplanmış ödenecek tutar
- proof yükleme durumunun sınırlı göstergesi

IBAN, ödeme referansı/notu, genel finans listesi ve başka gönderilerin dekontları dönmez.

## 4. Yönetici ekranı ile mevcut kaynak arasındaki sınır

Mevcut `admin.html` Yönetici AAL2 yüzeyidir ve geniş tablo sorguları içerir. Hedef personel RPC'leri bu sorguların kopyası değildir.

Mevcut Yönetici ekranındaki ödeme yöntemi gösterimi daha önce `payment_method` ve `payment_label` alanlarının liste sorgusu ve kart detayına eklenmesiyle feature branch üzerinde değiştirilmiştir. Bu, personel ekranına ödeme yönteminin otomatik olarak gösterileceği anlamına gelmez.

Personel ödeme yöntemini görmeli mi sorusu açık karardır; varsayılan DTO'ya eklenmez.

## 5. Mevcut fonksiyonlar ile hedef RPC'lerin ayrımı

Aşağıdakiler mevcut canlı Supabase kaynak incelemesinde bulunan fonksiyonlardır:
- `public.calculate_shipment_weighing`
- `public.submit_catalog_shipment`
- `public.submit_catalog_shipment_once`
- `public.submit_photo_shipment`

Aşağıdakiler ise hedef tasarım RPC adlarıdır; mevcut fonksiyon olarak kabul edilmemelidir:
- `staff_get_assigned_shipments`
- `staff_get_shipment_detail`
- `staff_record_weighing`
- `staff_update_shipment_stage`
- `staff_register_payment_proof`
- `staff_mark_shipment_paid`
- `staff_process_return`
- `customer_set_rejected_goods_decision)
- `customer_get_shipment_detail)
- Yönetici personel/izin/atama RPC grubu

Mevcut `calculate_shipment_weighing` fonksiyonu AAL2 + `business_admins` kontrolü içerir. Personel için bu kontrolü gevşetmek yerine yeni dar tartım RPC'si tasarlanmalıdır.

## 6. Kritik işlem zincirleri

### 6.1 Tartım
1. Personel görev detayını alır.
2. Sunucu aktif üyelik + görüntüleme izni + atamayı doğrular.
3. Personel kategori satırlarını gönderir.
4. Tartım RPC'si `shipment.weigh`, atama, aşama, kilit, revision ve idempotency kontrollerini yapar.
5. Kategori ölçülen = kabul + red doğrulanır.
6. Sunucu tutar/bonus kararları kesinleşmişse hesaplar; audit yazar.
7. Yeni tartım satırları tek doğruluk kaynağı olur; legacy alanlar uyumluluk tasarımına göre korunur.

### 6.2 Ödeme
1. Ödeme yetkili personel proof yükleme akışını başlatır.
2. Storage nesnesi gönderi ve personel kapsamıyla yüklenir.
3. Sunucu nesneyi doğrular ve proof metadata kaydını oluşturur.
4. Ayrı paid RPC'si geçerli proof'u doğrular.
5. Paid durumu, ödeme olayı ve audit transaction içinde kaydedilir.
6. Dekont yükleyen ve paid işaretleyen actor ayrı kaydedilebilir.
7. Müşterinin mevcut paid sonrası dekont okuma kuralı korunur.

### 6.3 Sözleşme ve gönderi oluşturma
1. Müşteriye etkin sözleşme metni/sürümü gösterilir.
2. Kabul edilmezse gönderi oluşturma sunucuda reddedilir.
3. Sunucu etkin sözleşme sürüm/hash'ini belirler.
4. Gönderi ve kabul kanıtı aynı transaction içinde yazılır.
5. Mevcut `submit_photo_shipment` fotoğraf, adres, kategori ve idempotency kontrollerini korur.

## 7. Açık kararlar — kodlamayı etkileyenler

| Konu | Neden gerekli |
|---|---|
| Personel AAL2 | RPC oturum güvenliği ve Storage yükleme sınırı |
| Dekontu yükleyenin önizleme hakkı | Storage read policy ve UI |
| Personelin ödeme yöntemini görmesi | DTO alan listesi |
| Kabul kg'nin ödeme formülüne etkisi | Tartım RPC ve finans raporları |
| Bonus eşiği | Sunucu hesaplaması |
| İade kısmi/tam ve kargo bedeli | Return RPC/state machine |
| Sözleşme metni ve sürümü | submit_photo_shipment sözleşmesi |
| Aşama geçişlerinin tam listesi | stage RPC allowlist |
| Atama modelinin onayı | admin/personel UI ve assignment constraint |

## 8. Test kabul kapısı

- Her RPC rol/izin/atama testini doğrudan çağrıda geçmelidir.
- Personel DTO'su telefon/e-posta/açık adres içermez.
- Ödeme izni genel finans ve dekont okuma sağlamaz.
- Atama/izin iptali bir sonraki çağrıyı kapatır.
- Tartım revision/idempotency ve kabul+red eşitliğini uygular.
- Dekont olmadan paid geçişi reddedilir.
- Müşteri sözleşme kabulü olmadan gönderi oluşturamaz.
- Müşteri sadece kendi gönderisini ve dekontunu görür.
- Eski kayıtlar yeni tartım anlamına zorla dönüştürülmez.
- Yönetici AAL2 mevcut erişimi korunur.

## 9. Yapılmayan işlemler

Bu belge uygulama kodu değildir. RPC, tablo, policy, trigger veya migration oluşturulmamış; canlı Supabase değiştirilmemiş; deploy, PR veya merge yapılmamıştır.

**Sonuç:** Her ekran eylemi ayrı bir sunucu sözleşmesine bağlanmalıdır. Personel arayüzü yalnızca dar RPC/DTO kullanmalı; Yönetici ve müşteri mevcut güvenlik sınırlarında kalmalıdır.
