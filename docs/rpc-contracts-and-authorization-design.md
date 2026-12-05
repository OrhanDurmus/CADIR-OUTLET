# ÇADIR OUTLET — RPC Sözleşmeleri ve Yetki Kontrol Tasarımı

> Tarih: 5 Aralık 2026  
> Hedef dal: `feature/customer-requested-updates`  
> Tür: Tasarım sözleşmesi; fonksiyon/migration kodu değildir.

## 1. Genel RPC güvenlik sözleşmesi

Her RPC aşağıdaki kurallara uymalıdır:

1. Kimlik yalnızca doğrulanmış oturumdan `auth.uid()` ile alınır. İstemciden gelen `user_id`, `actor_id`, `role`, `is_admin` gibi alanlar yetki kaynağı kabul edilmez.
2. Yönetici RPC'leri `business_admins` üyeliğini ve JWT AAL2 seviyesini sunucu tarafında doğrular.
3. Personel RPC'leri aktif `staff_memberships`, aktif ilgili `staff_permission_grants` ve hedef gönderi için aktif `shipment_assignments` kaydını her çağrıda kontrol eder.
4. İzin anahtarları istemciden serbest metin olarak alınmaz; her RPC kendi sabit izin anahtarını kullanır.
5. Müşteri RPC'leri sahipliği `auth.uid()` ile kontrol eder.
6. Personel RPC'leri hassas tablolara genel SELECT/UPDATE açmaz; açık alan allowlist'i olan DTO döndürür.
7. Tüm tablo/fonksiyon isimleri schema-qualified olmalı; fonksiyonlarda sabit `search_path` kullanılmalı.
8. SECURITY DEFINER varsayılan değil istisnadır. Kullanılıyorsa owner, RLS bypass etkisi, iç çağrılar ve EXECUTE ACL ayrıca incelenir.
9. Her değiştirici RPC idempotency ve eşzamanlılık ihtiyacını açıkça tanımlar.
10. Hata yanıtları başka kullanıcıya ait kayıt varlığını sızdırmamalıdır; uygun durumlarda genel `not found or not permitted` yanıtı tercih edilir.

## 2. Kimlik doğrulama yardımcı kontrolleri

Bunlar doğrudan istemciye açılacak RPC'ler değil, yalnızca güvenli sunucu fonksiyonlarının içinde kullanılacak ortak kontrollerdir.

### `private.require_admin_aal2()`
- Girdi: yok.
- Kontrol: `auth.uid()` mevcut; JWT `aal='aal2'`; `business_admins` içinde üyelik var.
- Çıktı: doğrulanmış admin user ID.
- Hata: kimlik yoksa veya koşullar sağlanmıyorsa yetkisiz.
- Erişim: yalnızca gerekli fonksiyon sahibi/DB rolü; authenticated için doğrudan EXECUTE açılmaz.

### `private.require_staff_permission(permission_key)`
- Girdi: yok; izin anahtarı fonksiyon içinde sabitlenir.
- Kontrol: `auth.uid()`; aktif üyelik; sabit izin grant'i; iptal edilmemiş kayıt.
- Çıktı: aktif membership ID.
- Hata: genel yetkisiz yanıtı.
- Not: Atama kontrolü bu yardımcıya gömülmez; hedef gönderi bazında ayrıca yapılır.

### `private.require_assigned_shipment(shipment_id, membership_id)`
- Girdi: hedef gönderi ve doğrulanmış üyelik.
- Kontrol: aktif assignment; gönderi iptal/tamamlanma durumu; işlem için uygun aşama.
- Çıktı: doğrulanmış gönderi ID.
- Not: İzin ve atama iki ayrı kontrol olarak kalır.

## 3. Yönetici RPC'leri

| RPC | Girdi | Yetki | Çıktı / etki |
|---|---|---|---|
| `admin_create_staff` | `target_user_id` | Admin AAL2 | Personel üyeliği oluşturur; aynı kullanıcı için aktif mükerrer üyelik reddedilir |
| `admin_set_staff_status` | `membership_id, status, expected_revision` | Admin AAL2 | Aktif/pasif/iptal durumu; atamalar geçersizleştirilir veya etkisiz olur |
| `admin_grant_staff_permission` | `membership_id, permission_key` | Admin AAL2 | Allowlist'teki izni verir; actor ve zaman audit edilir |
| `admin_revoke_staff_permission` | `membership_id, permission_key` | Admin AAL2 | İzni geri alır; geçmiş kaydı korunur |
| `admin_assign_shipment` | `shipment_id, membership_id` | Admin AAL2 | Atama oluşturur; üyelik aktifliği ve gönderi durumu kontrol edilir |
| `admin_revoke_shipment_assignment` | `assignment_id, expected_revision` | Admin AAL2 | Atama kapatılır; geçmiş korunur |
| `admin_get_staff_roster` | sayfalama parametreleri | Admin AAL2 | Personel ve izin özeti; müşteri PII içermez |
| `admin_get_shipment_operations` | `shipment_id` | Admin AAL2 | Yönetici için tam operasyon görünümü; mevcut admin erişim sınırları korunur |

Kurallar:
- Yönetici hedef kullanıcıyı yalnızca geçerli auth user kaydı üzerinden ekler.
- İzin anahtarı sabit allowlist ile kontrol edilir.
- Personel üyeliği veya izin değişikliği audit kaydı olmadan tamamlanmış sayılmaz.
- AAL2 kontrolü yalnızca arayüzde değil RPC içinde yapılır.

## 4. Personel okuma RPC'leri

### `staff_get_assigned_shipments(cursor, page_size)`
**Yetki:** `shipment.view_assigned` + aktif personel üyeliği.

Dönen alanlar:
- Gönderi için sunucu tarafından üretilmiş insan-okur kodu
- Oluşturulma zamanı
- Operasyon aşaması
- Gerekli kategori/ürün özeti
- Müşteri adı-soyadı
- Personelin işlem yapabilmesi için gerekli atama/revision bilgisi

Dönmemesi gereken alanlar:
- Telefon, e-posta, açık adres
- IBAN ve banka alıcısı
- Ödeme referansı ve ödeme notu
- Dekont object path veya imzalı URL
- `settings_audit` JSON alanları
- Gereksiz müşteri UUID'leri ve auth metadata

### `staff_get_shipment_detail(shipment_id)`
**Yetki:** `shipment.view_assigned` + aktif atama.

Dönen alanlar:
- İnsan-okur gönderi kodu ve tarih
- Müşteri ad-soyadı
- Operasyon için gerekli fotoğraf/ürün bilgileri
- İstenen kilo ve işlem için gerekli kategori satırları
- Güncel durum ve revision

Fotoğraf gösterimi gerekiyorsa Storage erişimi ayrı ve dar policy ile kontrol edilir. Müşteri adresi veya iletişim bilgisi DTO'ya eklenmez.

## 5. Tartım ve kabul/red RPC'si

### `staff_record_weighing(shipment_id, lines, expected_revision, idempotency_key)`

**Yetki kontrolleri:**
1. Aktif oturum.
2. Aktif personel üyeliği.
3. Sabit `shipment.weigh` izni.
4. Hedef gönderiye aktif atama.
5. Gönderi tartıma uygun aşamada; iptal/tamamlanmış/paid korumaları geçerli.
6. `expected_revision` güncel revision ile eşleşir.

**Girdi satırı alanları:**
- `category_code`
- `measured_kg`
- `accepted_kg`
- `rejected_kg`

İstemciden kabul edilen finansal alanlar:
- `unit_price`
- `approved_amount`
- `bonus`
- `total_amount`

Bunlar güvenilir değildir ve RPC girdisi olarak kabul edilmemelidir. Birim fiyat snapshot'ı sunucudan alınır; tutarlar sunucuda hesaplanır.

**Başarı etkisi:**
- Her kategori için toplam/kabul/red doğrulanır.
- Tartım satırları ve mevcut operasyon özeti aynı transaction içinde güncellenir.
- Actor ID ve sunucu zamanı yazılır.
- Revision artırılır.
- Audit olayı oluşur.

**Reddedilecek durumlar:**
- Yetkisiz personel veya aktif atama yok.
- Negatif kilo, hassasiyet/limit ihlali.
- Kabul + red toplamı ölçülen kiloya eşit değil.
- Gönderide olmayan kategori.
- Stale revision veya paid/locked gönderi.
- Aynı idempotency anahtarı farklı payload ile kullanılmış.

**Açık tasarım bağımlılığı:** Mevcut `shipment_operations.actual_items` alanı ile yeni tartım satırlarının tek doğruluk kaynağı seçilmeden bu RPC uygulanamaz.

## 6. Aşama güncelleme RPC'si

### `staff_update_shipment_stage(shipment_id, target_stage, expected_revision, idempotency_key)`

**Yetki:** `shipment.stage_update` + aktif atama.

- `target_stage` serbest metin değildir; sunucu allowlist ve durum makinesiyle kontrol eder.
- İzin verilen geçişler mevcut gerçek stage değerleri ve iş akışı incelenerek tanımlanmalıdır.
- İstemci doğrudan `payment_status`, `approved_amount`, `paid_at`, `payment_reference` yazamaz.
- Paid veya completed korumaları korunur.
- Revision ile eşzamanlı güncelleme engellenir.
- Her geçiş actor/time ile audit edilir.

Bu belgede gerçek stage enum/değer listesi varsayılmamıştır; kaynak kod ve UI akışıyla doğrulanmadan liste oluşturulmayacaktır.

## 7. İade RPC'leri

### `customer_set_rejected_goods_decision(shipment_id, decision, idempotency_key)`
**Yetki:** Gönderi sahibi müşteri.

- Karar `return` veya `forfeit` allowlist'inde olmalıdır.
- Gönderide reddedilen kilo bulunmalıdır.
- Müşteri yalnızca kendi gönderisini etkileyebilir.
- Karar zamanı sunucuda atanır.
- Karar değiştirme kilidi, iade başlamış mı ve ürün teslim edilmiş mi gibi iş kararlarına bağlıdır.

### `staff_process_return(return_id, target_status, expected_revision)`
**Yetki:** `returns.process_assigned` + iade kaydına bağlı gönderide aktif atama.

- Durum geçişi sunucu durum makinesiyle kontrol edilir.
- Kargo bedeli net değilse `ready_to_ship` veya `shipped` geçişi yapılamaz.
- Personel kargo bedeli uyduramaz/değiştiremez; ücretin kaynağı ayrıca tanımlanmalıdır.
- Actor/time/revision audit edilir.

## 8. Dekont yükleme ve ödeme RPC'leri

### `staff_register_payment_proof(shipment_id, upload_token, idempotency_key)`
**Yetki:** `payments.record` + aktif atama.

- Upload token/path sunucu tarafından üretilmiş ve tek kullanımlık olmalıdır.
- Dosya `payment-receipts` private bucket'ında bulunmalı.
- Path gönderi ve upload eden personel üyeliğine bağlı olmalı.
- MIME ve byte boyutu sunucu/Storage tarafında doğrulanmalı.
- Metadata kaydı `uploaded_by_membership_id` ve sunucu zamanı ile oluşturulmalı.
- Bu fonksiyon tek başına `payment_status='paid'` yapmaz.
- Personel dekontu okuyamaz; görüntüleme hakkı ayrı tasarım kararıdır.

### `staff_mark_shipment_paid(shipment_id, proof_id, idempotency_key)`
**Yetki:** `payments.record` + aktif atama.

- Proof aynı gönderiye bağlı ve `linked` durumunda olmalıdır.
- Dosya metadata ve Storage object varlığı doğrulanmalıdır.
- Gönderi iptal/paid/completed/uygunsuz aşamada olmamalıdır.
- Paid geçişi, `shipment_payment_events` kaydı ve audit aynı DB transaction'ında yapılmalıdır.
- `paid_at` mevcut sunucu trigger'ı tarafından yönetilir.
- `marked_paid_by` actor olarak ödeme olayı tablosunda tutulur.
- İstemciden ödeme referansı, notu veya onay tutarı kabul edilmez.
- Dosyayı yükleyen kişi ile paid yapan kişi aynı olmak zorunda değildir.

**Storage/DB ayrımı:** Dosya yüklemesi DB transaction'ıyla atomik değildir. Önce kısa ömürlü upload kaydı/nesnesi, sonra doğrulanmış proof metadata, sonra paid transaction akışı gerekir. Yarım kalmış yüklemeler için cleanup görevi tanımlanmalıdır.

## 9. Müşteri gönderi ve sözleşme RPC'leri

### `submit_photo_shipment` hedef genişletmesi
- Mevcut `auth.uid()`, adres sahipliği, fotoğraf path, kategori, request idempotency ve fiyat snapshot kontrolleri korunur.
- Sözleşme sürümü ve hash'i istemciden güvenilir kabul edilmez.
- Sunucunun etkin sözleşme kaydı ile kabul eşleşmesi doğrulanır.
- Kabul kaydı ve gönderi aynı transaction içinde oluşturulur.
- Sözleşme kabul edilmediyse gönderi oluşturulmaz.

### `customer_get_shipment_detail(shipment_id)`
- `auth.uid()` gönderi sahibi olmalıdır.
- Müşteri kendi gönderi kodu, ürün ayrımı, durum geçmişi ve ilgili dekontu yalnızca mevcut paid sonrası okuma kuralına göre görebilir.
- Başka müşterinin kaydı için veri sızdırmayan yanıt verilir.

## 10. EXECUTE ve tablo erişim matrisi

| Yüzey | anon | authenticated customer | normal staff | payment staff | admin AAL2 |
|---|---:|---:|---:|---:|---:|
| Müşteri gönderi oluşturma RPC | Hayır | Evet | Hayır | Hayır | Gereksiz |
| Müşteri kendi gönderi DTO | Hayır | Sahiplik | Hayır | Hayır | Admin yüzeyi ayrı |
| Personel atanmış liste/detay | Hayır | Hayır | İzin+atama | İzin+atama | Yönetici yüzeyi ayrı |
| Tartım RPC | Hayır | Hayır | İzin+atama | İzin+atama yalnızca ayrıca verilmişse | AAL2 admin akışı |
| Ödeme proof yükleme | Hayır | Hayır | Hayır | payments.record+atama | Admin AAL2 |
| Paid işaretleme | Hayır | Hayır | Hayır | payments.record+atama | Admin AAL2 |
| Personel/izin/atama yönetimi | Hayır | Hayır | Hayır | Hayır | AAL2 |
| Hassas tablolara doğrudan SELECT | Hayır | Yalnızca mevcut müşteri RLS yüzeyi | Hayır | Hayır | Mevcut admin politikaları |
| `settings_audit` okuma | Hayır | Hayır | Hayır | Hayır | AAL2 |

Not: “payment staff” ayrı bir rol değildir; aktif personel üyeliği + `payments.record` iznidir. İlgili diğer operasyon izinleri ayrıca verilebilir.

## 11. Hata kodları ve güvenli hata davranışı

Önerilen sabit hata sınıfları:
- `AUTH_REQUIRED`
- `NOT_PERMITTED`
- `NOT_FOUND_OR_NOT_PERMITTED`
- `INVALID_STATE_TRANSITION`
- `STALE_REVISION`
- `INVALID_INPUT`
- `PROOF_REQUIRED`
- `PROOF_INVALID`
- `IDEMPOTENCY_CONFLICT`

Hata mesajları başka müşterinin gönderi varlığını, kullanıcı e-postasını, ödeme kanıtı yolunu veya rol/üyelik ayrıntılarını ifşa etmemelidir.

## 12. Uygulama öncesi zorunlu doğrulamalar

- [ ] Mevcut tüm `stage` değerleri ve geçişleri uygulama kodundan doğrulandı.
- [ ] Tartım için tek doğruluk kaynağı kararı verildi.
- [ ] Personel atama modeli kesinleşti.
- [ ] Personel için AAL seviyesi kararı verildi.
- [ ] Dekontun personel tarafından görüntülenip görüntülenemeyeceği kararlaştırıldı.
- [ ] Kısmi iade ve kargo ücreti kuralları belirlendi.
- [ ] Sözleşme metni ve sürümü sağlandı.
- [ ] RPC DTO alanları UI ekranlarıyla eşleştirildi.
- [ ] Negatif yetki testleri izole ortamda hazırlandı.
- [ ] Fonksiyon sahibi, SECURITY DEFINER, search_path, RLS bypass ve EXECUTE ACL gözden geçirildi.

## 13. Sonuç

Bu sözleşmeler, personelin doğrudan tablo yazması yerine her işlemin kendi yetki, atama, durum ve veri sınırına sahip olmasını sağlar. Ödeme personeli yalnızca açıkça verilmiş `payments.record` izniyle proof yükleyip ödeme işaretleyebilir. Personel müşteri telefonuna, adresine veya finansal ayrıntılarına erişim kazanmaz.

**Bu belge yalnızca tasarımdır.** Herhangi bir RPC, tablo, policy veya migration oluşturulmamıştır. Açık iş kararları ve ayrıca uygulama onayı olmadan canlı değişiklik yapılmayacaktır.
