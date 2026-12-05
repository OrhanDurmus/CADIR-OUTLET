# Personel Görev ve Gönderi Atama Modeli — Karşılaştırma ve Öneri

> Durum: İş akışı kararı için tasarım notu. Henüz personel tabloları, uygulama kodu, SQL migration veya canlı yetki değişikliği yapılmadı.

## 1. Karşılaştırılan modeller

### Model A — Ortak operasyon kuyruğu

Aktif personel, ortak kuyruktaki gönderileri görür ve izin verilen görevleri üstlenir.

**Artıları**
- Yönetici her gönderiyi tek tek atamak zorunda kalmaz.
- İş yükü hızlı değişen ekiplerde bekleyen işler görünür kalır.
- Personel izinleri görev türüne göre ayrılabilir.

**Eksileri**
- Aynı gönderiye birden fazla personelin müdahale etme riski vardır.
- Görev sahipliği ve sorumluluk takibi için ayrıca “işi üstlenme/claim” mekanizması gerekir.
- Ekip büyüdükçe çakışma ve koordinasyon yükü artabilir.

**Gerekli güvenlik kontrolleri**
- Personel yalnızca kendisine açık operasyon kuyruğunun dar DTO'sunu alır.
- Bir gönderi görevi atomik biçimde tek personel tarafından üstlenilir veya kilitlenir.
- Görev üstlenme ve bırakma olayları denetim kaydına yazılır.
- Kişisel veri sınırı değişmez: müşteri için yalnızca `full_name`; telefon, e-posta, adres ve diğer kişisel bilgiler yok.
- Ödeme izni ayrı kalır; ortak kuyruğa erişim ödeme yetkisi vermez.

### Model B — Yönetici tarafından tekil gönderi ataması

Yönetici gönderileri belirli personele atar. Personel yalnızca kendisine atanmış gönderileri görür ve görevlerini yürütür.

**Artıları**
- Her gönderinin sorumlusu açıktır.
- Personelin erişim kapsamı en dar biçimde sınırlandırılabilir.
- Atama/geri alma geçmişi denetlenebilir.
- Küçük ekipte süreç ve sorumluluk daha nettir.

**Eksileri**
- Yönetici üzerinde atama ve yeniden atama işi oluşur.
- İzinli personel yoksa gönderi bekleyebilir.
- Atama ekranı, bekleyen/atanmamış işler için ek takip gerektirir.

**Gerekli güvenlik kontrolleri**
- Her RPC çağrısında aktif atama doğrulanır.
- Atama kaldırılırsa personelin sonraki çağrısı hemen reddedilir.
- Personel başka personele ait gönderiyi ID değiştirerek açamaz.
- Kişisel veri sınırı değişmez: yalnızca `full_name`.
- Ödeme yetkisi atamadan bağımsız ve ayrıca kontrol edilir.

## 2. Ortak güvenlik kuralları

Her iki modelde de:
- Personel `profiles`, `addresses`, `shipments`, `shipment_operations` tablolarını geniş SELECT ile doğrudan kullanmaz.
- Personel için yalnızca gerekli alanları döndüren RPC/DTO kullanılır.
- Telefon, e-posta, açık adres, şehir/ilçe, banka bilgisi, ödeme referansı/notu ve genel audit bilgisi personel yanıtında bulunmaz.
- Ödeme yetkili personel de müşteri kişisel verilerine erişemez.
- Normal personel ödeme dekontu yükleyemez veya ödemeyi `paid` yapamaz.
- Ödeme yetkili personel dekontu yükler ve aynı işlem akışında ödemeyi işaretler; ikinci onay/ikinci kişi yoktur.
- Dekont yoksa ödeme `paid` yapılamaz.
- Personel yetkileri istemci payload'ından değil sunucu tarafındaki aktif üyelik/izin/atama kayıtlarından doğrulanır.
- Yönetici `business_admins` + AAL2 korumasında kalır.

## 3. Önerilen hibrit işleyiş

Öneri: **Model B'yi temel alıp, yalnızca atanmış olmayan işleri Yönetici için ayrı “Atanmamış işler” kuyruğunda tutmak.**

1. Yeni gönderi varsayılan olarak “Atanmamış” durumunda oluşur.
2. Yönetici gönderiyi personele atar.
3. Personel yalnızca kendisine atanmış işleri görür.
4. Yönetici isterse atamayı değiştirir veya geri alır.
5. Atama değiştiği anda eski personelin erişimi yeni RPC çağrılarında kapanır.
6. Yönetici, tüm gönderileri ve atama geçmişini görebilir.
7. Ödeme yetkisi, personel üyeliğine ek özel izin olarak ayrı kontrol edilir; atama otomatik ödeme izni vermez.
8. İleride ekip büyürse ortak kuyruk/işi üstlenme modeli eklenebilir; ilk sürümde gereksiz eşzamanlı işlem karmaşıklığı yaratılmaz.

Bu öneri, küçük/orta ölçekli bir operasyon ekibi için daha kolay denetlenebilir bir ilk sürüm varsayımına dayanır. Ekip büyüklüğü veya iş hacmi farklıysa ortak kuyruk modeli tekrar değerlendirilebilir.

## 4. Önerilen veri modeli

### `staff_members`
- `id`
- `user_id` (unique)
- `display_name` veya profil ilişkisi
- `is_active`
- `created_at`, `updated_at`
- `created_by`

### `staff_permissions`
- `staff_id`
- `permission_code`
- `granted_by`
- `granted_at`
- `revoked_at`
- Sabit izin kodları; ilk sürümde yalnızca gereken operasyon izinleri ve ayrı `payments.record`.

### `shipment_staff_assignments`
- `id`
- `shipment_id`
- `staff_id`
- `assigned_by`
- `assigned_at`
- `revoked_by`
- `revoked_at`
- İsteğe bağlı `assignment_note`; müşteri kişisel verisi içermemeli.

Atama geçmişi silinmemeli; eski atama satırı revoke edilerek geçmiş korunmalı. Aynı gönderide aynı anda tek aktif ana sorumlu olacaksa bunu transaction/unique partial index ile garanti etmek gerekir. Birden fazla görevli/rol ataması gerekecekse unique kuralı shipment + active assignment scope'a göre netleştirilmeli.

## 5. Yönetici ve personel ekran akışları

### Yönetici
- Atanmamış gönderiler kuyruğu.
- Gönderi seç → personel ata/değiştir/geri al.
- Personel listesi ve aktiflik durumu.
- Her personelin görev/izin kapsamı.
- Ödeme yetkisini ayrıca ver/geri al.
- Atama geçmişi ve işlem denetim izi.

### Personel
- “Görevlerim” listesi.
- Gönderi kodu, tarih, operasyon durumu, müşteri `full_name`.
- Yalnızca görev için gereken ürün/fotoğraf bilgileri.
- Kişisel iletişim bilgileri ve açık adres yok.
- Ödeme yetkisi yoksa ödeme/dekont kontrolleri hiç görünmez ve backend çağrısı da reddeder.
- Ödeme yetkisi varsa yalnızca izinli gönderide dekont yükle + paid işaretle akışı görünür.

## 6. Test kabul kriterleri

1. Atanmamış gönderi personel RPC'sinde görünmez.
2. Personel A, Personel B'ye atanmış gönderiyi açamaz.
3. Atama iptal edilince eski personelin sonraki çağrısı reddedilir.
4. Personel gönderi ID'sini değiştirerek başka gönderiye erişemez.
5. Personel DTO'sunda müşteri `full_name` dışında kişisel veri bulunmaz.
6. Personel doğrudan profiles/addresses sorgusuyla telefon/adres alamaz.
7. Ödeme yetkisi olmayan personel dekont yükleyemez ve paid işaretleyemez.
8. Ödeme yetkili personel, dekont olmadan paid işaretleyemez.
9. Ödeme yetkili personel dekont yükleyip aynı akışta paid işaretleyebilir.
10. Atama, izin veya personel üyeliği pasif hale gelirse erişim sonraki çağrıda kapanır.
11. Yönetici AAL2 ile tüm atamaları yönetebilir; AAL1 ile korumalı işlemler reddedilir.

## 7. Karar durumu

- Tasarım önerisi: Yönetici ataması + personel “Görevlerim” ekranı.
- Bu öneri henüz kullanıcı tarafından kesin iş kuralı olarak onaylanmış değildir.
- Uygulamaya başlamadan önce atama modelinin onaylanması gerekir.
- Diğer bağımsız tasarım ve hazırlık çalışmaları bu karar beklenirken sürdürülebilir.
