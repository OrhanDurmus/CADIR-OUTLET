# ÇADIR OUTLET — Reddedilen Ürün İadesi ve Feragat Akışı

Tarih: 5 Aralık 2026  
Dal: `feature/customer-requested-updates`  
Durum: Kaynak incelemesi ve hedef tasarım; uygulama kodu veya migration değildir.

## 1. Kaynakta doğrulanan mevcut durum

Mevcut müşteri arayüzünde:
- Gönderi detayında kategori bazlı müşterinin bildirdiği kg, tartım özeti, kesin ödeme ve kargo takip bilgisi gösteriliyor.
- Reddedilen kategori/kg için ayrı müşteri sekmesi, iade talebi veya feragat işlemi bulunmuyor.
- Müşteri profilinde kayıtlı adresler ve ilk gönderi oluşturma ekranında isteğe bağlı adres seçimi var. Bu, reddedilen ürünlerin geri gönderileceği adresin doğrulandığı anlamına gelmez.
- Gönderi oluşturma ve operasyon verileri mevcut `shipments`, `shipment_items`, `shipment_operations` tablolarında tutuluyor.

Mevcut hedef veri modeli dokümanında iki ayrı kayıt önerilmiş:
- `rejected_goods_decisions`: müşterinin `return` veya `forfeit` kararı.
- `rejected_goods_returns`: iade miktarı, kargo bedeli ve iade yaşam döngüsü.

Mevcut public şemada bu iade tabloları henüz yoktur. Bu belge bunları oluşturmaz.

## 2. Temel iş kuralı: iki ayrı müşteri tercihi

Müşteriye tartım sonucu açık biçimde sunulmalı:
- Onaylanan ürünler: kategori ve kg
- Onaylanmayan ürünler: kategori ve kg
- İade için müşteriye ait kargo ücreti uyarısı
- Kesinleşmiş iade/feragat tercihi

Müşteri yalnızca reddedilen ürünler için karar verebilir. Onaylanan kg iade/feragat ekranına karıştırılmaz.

İki karar:
- `return`: reddedilen ürünleri geri gönderme talebi.
- `forfeit`: reddedilen ürünleri geri istememe / işletmeye bırakma tercihi.

Feragat, müşteriye ödeme yapılacağı veya yapılmayacağı anlamına tek başına gelmez. Bu tercih için ticari karşılık/mahsuplaşma kuralı ayrıca belirlenmelidir; sistem kendiliğinden ödeme veya kesinti üretmemelidir.

## 3. Önerilen müşteri akışı

### Tartım sonucu gösterimi

1. Gönderi `weighed` durumuna ulaştığında müşteri detayında kabul/red özeti gösterilir.
2. Müşteri her kategori için ölçülen, onaylanan ve reddedilen kg değerlerini görür.
3. Reddedilen toplam kg sıfırsa karar bölümü gösterilmez.
4. Reddedilen kg varsa iki seçenek sunulur: “Ürünlerimi geri istiyorum” ve “Ürünleri bırakıyorum”.
5. İade seçilirse, müşteri karar vermeden önce iade kargo ücretinin kendisine ait olduğu açıkça gösterilir.
6. Feragat seçilirse sonuç ve geri alınabilirlik koşulu açıkça gösterilir; onay kutusu/son onay adımıyla tercih kaydedilir.
7. Tercih kaydı sunucu tarafından onaylandıktan sonra müşteri gönderi detayında seçimini ve durumunu görür.

### İade adresi

İlk gönderide kullanılan adresin iade adresi olduğu varsayılmamalıdır. İade talebi sırasında:
- Müşteri mevcut kayıtlı adreslerinden birini seçebilir veya güncel adres ekleyebilir (ürün kararıyla kesinleştirilecek).
- Seçilen adres, iade talebi için sunucu tarafında snapshot olarak saklanmalıdır; sonradan profil adresi değişince açık iade kaydının adresi sessizce değişmemelidir.
- Personel DTO'su açık adresi içermemelidir. Kargo etiketi/teslimat adresine erişim, ayrı ve dar yetkili işlem olarak değerlendirilmelidir.
- Müşteriye ait açık adresin personele gösterilmesi mevcut “ad-soyad dışında kişisel veri gösterme” sınırını ihlal eder; bu nedenle iade kargo etiketinin kim tarafından üretileceği ve adresin nasıl kullanılacağı ayrı tasarlanmalıdır.

## 4. İade yaşam döngüsü

Mevcut hedef modelde önerilen durumlar:

| Durum | Anlamı | İzin verilen sonraki adım (öneri) |
|---|---|---|
| `requested` | Müşteri iade talebi açtı | `awaiting_fee` veya operasyon hazırlığı |
| `awaiting_fee` | Kargo bedeli belirleniyor/bekleniyor | Ücret kesinleşince `ready_to_ship` |
| `ready_to_ship` | Ücret ve gönderim koşulu tamamlandı | `shipped` |
| `shipped` | İade kargoya verildi | `delivered` |
| `delivered` | Müşteriye teslim edildi | Son durum |
| `cancelled` | İade süreci iptal edildi | Son durum; iptal nedeni audit edilir |

Bu tablo önerilen tasarım durumlarıdır; mevcut sistemde çalışan bir state machine değildir.

Kurallar:
- Kargo bedeli belirlenmeden iade `ready_to_ship` veya `shipped` yapılamaz.
- Kargo bedeli ödenmiş gibi işaretlenemez; ücretin tahsil yöntemi ve kanıtı ayrıca tanımlanmalıdır.
- Takip numarası yalnızca kargoya verildiğinde kaydedilir.
- Her durum değişiminde aktör, zaman, önceki/yeni durum ve işlem sonucu audit edilir.
- `delivered` ve `cancelled` son durum kabul edilir; yeniden açma yalnızca Yönetici AAL2 istisnasıyla ve audit kaydıyla değerlendirilebilir.
- İade işlemi, ana gönderinin ödeme durumunu veya aşamasını kendiliğinden değiştirmez.

## 5. Kısmi iade ve miktar tutarlılığı

Kısmi iade kararı henüz kesinleşmemiştir. Bu nedenle ilk uygulamada kısmi iade varmış gibi varsayım yapılmamalıdır.

### Seçenek A — tüm reddedilen miktar

- Müşteri tüm reddedilen kg için iade ister veya tamamından feragat eder.
- Daha basit UI ve veri modeli.
- Kategori bazında reddedilen miktarların tamamı iade kaydına bağlanır.

### Seçenek B — kategori/kg bazında kısmi iade

- Müşteri hangi kategoriden kaç kg geri istediğini seçer.
- Her iade satırı kategori, reddedilen toplam, iade edilecek kg ve kalan kg ilişkisini korur.
- Toplam iade miktarı reddedilen miktarı aşamaz.
- Aynı reddedilen kg ikinci bir iade veya feragat işlemine konu olamaz.
- Birden fazla iade gönderisi ve ücret kaydı gerekebilir.

Veri modelinde `return_kg` alanı önerilmiş olsa da bu alanın tek başına hangi kategoriden ne kadar iade edildiğini ifade etmesi yeterli değildir. Kısmi iade seçilirse kategori bazlı iade satırları ve kalan miktar hesabı ayrıca modellenmelidir.

## 6. Kargo ücreti ve tahsilat

İş talebinde iade kargo ücretinin müşteriye ait olduğu belirtilmiştir. Ancak ücretin miktarı ve tahsil yöntemi henüz tanımlanmamıştır.

Uygulama öncesi şu seçeneklerden biri kararlaştırılmalı:
- Taşıyıcıdan alınan gerçek ücret.
- Sabit ve önceden ilan edilmiş ücret.
- Müşterinin iade gönderisini kendi hesabından/şubesinden ödemesi.

Teknik korumalar:
- Ücret tutarı sunucu/işletme tarafından belirlenir; müşteri veya personel istemcisinden güvenilir tutar kabul edilmez.
- Ücret para birimi ve fiyatın geçerlilik zamanı saklanır.
- `unknown` durumunda tutar yoktur; sıfır ücret anlamına gelmez.
- `unpaid`, `paid` ve `waived` farklı anlamlara sahiptir. Ücretin işletme tarafından karşılanması (`waived`) yalnızca yetkili Yönetici kararı olmalıdır.
- Müşterinin ücret ödediği doğrulanmadan `paid` yapılmaz.
- İade kargo bedeli, müşteriye ödenecek ürün bedelinden otomatik kesilmemelidir; mahsuplaşma için açık ticari karar ve ayrı muhasebe kaydı gerekir.

## 7. Feragat kararı ve geri alınabilirlik

Feragat kararı, ürünün işletmeye bırakılması yönünde müşterinin açık beyanıdır. Şu noktalar karara bağlanmalıdır:
- Müşteri feragat kararını hangi ana kadar değiştirebilir?
- Personel ürünü ayırmaya/paketlemeye başladıktan sonra karar kilitlenir mi?
- Ürün yeniden kullanım, bağış, geri dönüşüm veya imha süreçlerinden hangisine girebilir?
- Müşteriye herhangi bir bedel/mahsuplaşma yapılacak mı?

Teknik öneri:
- Müşterinin kararı `submitted` olarak kaydedilir.
- Operasyon henüz başlamadıysa değiştirme/iptal imkânı ürün kararıyla tanımlanır.
- İade kargoya verildikten veya feragat edilen ürün üzerinde geri döndürülemez işlem başladıktan sonra karar kilitlenir.
- Her değişiklik eski kararı silmek yerine audit geçmişine eklenir.
- Aynı gönderi için eşzamanlı return ve forfeit kararı kabul edilmez.

## 8. Personel ve Yönetici yetki sınırları

### Müşteri

- Yalnızca kendi gönderisindeki reddedilen miktarı ve kararını görür.
- Yalnızca kendi gönderisi için karar oluşturur/değiştirir.
- Başka müşterinin iade kaydını, adresini veya takip numarasını göremez.

### İade yetkili personel

- Aktif personel üyeliği + `returns.process_assigned` izni + gönderiye aktif atama gerekir.
- Yalnızca atanmış iadenin gerekli operasyon alanlarını görür.
- Durum ve takip numarası değişiklikleri RPC üzerinden yapılır.
- Personel müşteri telefonunu, e-postasını, açık adresini, banka bilgisini veya ödeme dekontunu göremez.
- Adres/kargo etiketi işlemi için personel PII sınırını genişletmek yerine, ayrı bir yetkili gönderim servisi veya Yönetici kontrollü akış değerlendirilmelidir.

### Yönetici

- AAL2 + `business_admins` üyeliğiyle iade taleplerini ve ücret istisnalarını yönetir.
- Ücret belirleme/waive etme ve karar kilidini açma gibi istisnalar audit edilir.

## 9. Hedef RPC sözleşmeleri

### `customer_set_rejected_goods_decision(shipment_id, decision, idempotency_key)`

- `auth.uid()` gönderi sahibi olmalı.
- Gönderide pozitif reddedilen miktar bulunmalı.
- `decision` yalnızca `return` veya `forfeit` olmalı.
- Karar gönderi, müşteri ve reddedilen miktar revizyonuyla ilişkilendirilmeli.
- Aynı idempotency anahtarı tekrarlandığında çift karar/iade kaydı oluşmamalı.
- Mevcut karar kilitliyse değişiklik reddedilmeli.
- `return` için iade kaydı oluşturulmalı; ücret durumu başlangıçta `unknown` olmalı.
- `forfeit` için iade kaydı oluşturulmamalı; karar kaydı ve audit oluşturulmalı.

### `staff_process_return(return_id, target_status, expected_revision)`

- Aktif üyelik, `returns.process_assigned` ve ilgili gönderiye aktif atama aranmalı.
- Durum geçişi allowlist/state machine ile kontrol edilmeli.
- Kargo bedeli kesinleşmeden gönderim aşamasına geçilememeli.
- Takip numarası yalnızca `shipped` geçişinde zorunlu olmalı.
- Aktör, zaman, revizyon ve sonuç audit edilmeli.

### Yönetici RPC'leri

Ücret belirleme, `waived` kararı, atama ve istisnai iptal/değişiklik ayrı Yönetici AAL2 RPC'leri olmalı. Personel RPC'si bu ayrıcalıkları kabul etmemeli.

## 10. Kabul testleri

| ID | Senaryo | Beklenen sonuç |
|---|---|---|
| R-01 | Müşteri reddedilen ürünleri geri istemeyi seçer | Tek iade talebi ve durum geçmişi oluşur |
| R-02 | Müşteri reddedilen ürünleri bırakmayı seçer | Açık feragat kaydı oluşur; ticari karşılık uydurulmaz |
| R-03 | Müşteri aynı talebi tekrar gönderir | Idempotency sayesinde çift kayıt oluşmaz |
| R-04 | Yetkisiz personel iade durumunu değiştirir | Reddedilir |
| R-05 | Kargo ücreti henüz belirlenmemiştir | Tutar uydurulmaz; iade gönderim aşamasına geçmez |
| R-06 | Müşteri başka gönderinin UUID'siyle karar vermeye çalışır | Reddedilir |
| R-07 | Reddedilen kg'dan fazla iade kg girilir | Reddedilir |
| R-08 | Aynı miktar hem iade hem feragat için kaydedilmeye çalışılır | Reddedilir |
| R-09 | Kargo bedeli ödenmeden personel `shipped` yapmaya çalışır | Reddedilir |
| R-10 | Personel iade DTO'sundan müşteri adresi/telefonu ister | Alanlar dönmez |
| R-11 | İade teslim edildi | Durum sonlandırılır; aynı iade tekrar gönderilemez |
| R-12 | Yönetici kargo ücretini waive eder | Yalnızca AAL2 yönetici işlemi ve audit ile kaydedilir |
| R-13 | Feragat edilen miktar için ödeme/mahsuplaşma istenir | Açık iş kuralı olmadan otomatik finans kaydı oluşmaz |

## 11. Uygulama öncesi açık kararlar

| Karar | Henüz belirlenmeyen konu |
|---|---|
| R-DEC-01 | İade tüm reddedilen ürünler için mi, kategori/kg bazında kısmi mi? |
| R-DEC-02 | İade kargo ücreti gerçek taşıyıcı bedeli mi, sabit ücret mi, müşteri şubede mi ödeyecek? |
| R-DEC-03 | İade adresi nasıl alınacak ve PII erişim sınırı nasıl korunacak? |
| R-DEC-04 | Feragat karşılığında ödeme/mahsuplaşma olacak mı? |
| R-DEC-05 | Feragat veya iade kararı hangi operasyona kadar değiştirilebilir? |
| R-DEC-06 | İadeyi kim paketleyecek, kargoya verecek ve takip numarasını girecek? |
| R-DEC-07 | Kargo bedelinin ödendiği nasıl doğrulanacak? |
| R-DEC-08 | Bir gönderide farklı kategoriler için ayrı ayrı iade/feragat seçimine izin verilecek mi? |

## 12. Sonuç

İade ve feragat, tek bir buton veya ana gönderi aşaması olarak modellenmemelidir. Müşteri kararı, iade operasyonu, kargo ücreti ve teslimat birbirinden ayrı izlenmelidir. Özellikle kısmi iade, ücret tahsil yöntemi, iade adresi ve feragat karşılığı karara bağlanmadan uygulama kodu yazılması ticari/operasyonel varsayımlar yaratır.

Bu belge yalnızca tasarımdır. Müşteri arayüzü, yönetici paneli, Supabase tabloları/RPC'leri, Storage policy'leri ve canlı veriler değiştirilmemiştir.
