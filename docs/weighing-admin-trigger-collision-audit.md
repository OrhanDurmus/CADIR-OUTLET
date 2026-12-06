# ÇADIR OUTLET — Tartım ve Yönetici Formu Çakışma Denetimi

> Tarih: 6 Aralık 2026  
> Dal: `feature/customer-requested-updates`  
> Tür: Kaynak kodu incelemesi; canlı sistem değişikliği değildir.

## 1. İncelenen kaynak

- `admin.html` — mevcut dal içindeki güncel dosya.
- `index.html` — müşteri gönderi detay ve geçmiş ekranı.
- Önceden salt-okunur incelenmiş Supabase fonksiyon/trigger tanımları ve tartım uyumluluk blueprint'i.

Bu denetimde tarayıcı, staging veya gerçek müşteri verisiyle test yapılmadı.

## 2. Kaynakta doğrulanan mevcut Yönetici yazma yolu

`admin.html` içindeki gönderi formu:

1. Gönderinin mevcut `shipment_operations` kaydını okuyor.
2. Bonus snapshot'ı NULL değilse kategori başına tek bir “Tartılan gerçek ağırlık” girdisi gösteriyor.
3. Kategori kilolarını `actual_items` JSON nesnesine dönüştürüyor.
4. `calculate_shipment_weighing(p_shipment, p_items)` RPC'sini çağırıyor.
5. RPC'den dönen `actual_kg` ve `approved_amount` değerlerini form verisine koyuyor.
6. Aynı form gönderisinde `shipment_operations` tablosuna doğrudan INSERT veya UPDATE yapıyor.
7. Aynı form aşama, takip numarası, ödeme durumu/referansı/notu ve fotoğraf saklama alanlarını da güncelleyebiliyor.

Dolayısıyla tartım, aşama ve ödeme tek bir geniş Yönetici formu üzerinden aynı kayıt üzerinde birleştirilmiş durumda.

## 3. Trigger/RPC çakışması

Önceki salt-okunur Supabase tanım incelemesinde doğrulanan mevcut davranış:

- `enforce_catalog_weighing` trigger'ı `actual_items` bulunduğunda `calculate_shipment_weighing` fonksiyonunu çağırıyor.
- Bu hesaplama fonksiyonu `auth.uid()`, AAL2 ve `business_admins` üyeliği kontrolü yapıyor.
- `actual_items` yokken tartılmış/tamamlanmış aşamaya, paid durumuna veya hesaplanmış ağırlık/tutar alanlarına geçiş reddediliyor.
- Paid kayıtların finansal alanları için ayrıca kilit/koruma trigger'ları bulunuyor.

**Sonuç:** Personel RPC'si yazmak tek başına yeterli değildir. Yeni personel tartım verisi mevcut trigger zincirine girerse eski Yönetici-only RPC çağrısına takılır. Bu nedenle mevcut Yönetici fonksiyonunun AAL2 kontrolü gevşetilmemelidir.

## 4. Veri anlamı ve rapor etkisi

Kaynak kullanım denetiminde:

- `actual_items` Yönetici formunun kategori bazlı mevcut tartım girdisidir.
- `actual_kg` müşteri detayında, Yönetici istatistiklerinde ve müşteri geçmiş özetlerinde toplam gerçek tartım olarak kullanılır.
- `approved_amount` müşteri ödeme görünümü, finans raporları ve CSV çıktılarında kullanılır.
- Müşteri ekranı kategori bazında kabul/red miktarı okumaz; yalnızca toplam gerçek ağırlık ve kesin ödeme gösterir.

Bu nedenle `actual_kg` alanını yeni akışta sessizce “kabul edilen kg” olarak yeniden tanımlamak mevcut raporları yanlış hale getirebilir.

## 5. Güvenli hedef ayrımı

- Eski gönderiler mevcut `legacy` tartım semantiği ve Yönetici akışıyla çalışmaya devam etmelidir.
- Yeni kabul/red gönderileri ayrı bir tartım sürüm işareti ve kategori bazlı ölçülen/kabul/red kayıtları kullanmalıdır.
- Her kategori için sunucu tarafında `measured_kg = accepted_kg + rejected_kg` doğrulanmalıdır.
- Yeni sürümlü gönderiler eski `actual_items` yazma yoluna geri düşmemelidir.
- Personel istemcisine hassas tablolarda doğrudan INSERT/UPDATE verilmemeli; görev, tartım ve aşama eylemleri dar RPC sözleşmeleriyle yürütülmelidir.
- `actual_kg` ve `approved_amount` eski kayıtlar için tarihsel anlamını korumalıdır. Yeni rapor projeksiyonu sürüm ayrımını açıkça yapmalıdır.
- Kabul kg üzerinden ödeme ve bonus eşiğinin hangi kilo üzerinden hesaplanacağı netleşmeden yeni finansal hesaplama kesinleştirilmemelidir.

## 6. Bağımsız uygulama için gerekli iş kararları

Kodla varsayılmaması gereken kararlar:

1. Kabul edilen kg mi, yoksa başka bir baz mı ödeme hesabına girecek?
2. Bonus eşiği ölçülen kg üzerinden mi, kabul edilen kg üzerinden mi hesaplanacak?
3. Personel tartım için AAL2/MFA zorunlu olacak mı?
4. Personel yalnızca kendisine atanmış gönderileri mi görecek? Önceki tasarım önerisi açık Yönetici atamasıdır; bu iş kararı henüz kesin onaylı değildir.
5. Aşama geçişleri ve tartımın hangi aşamada açılacağı.

Bu kararlar netleşene kadar yeni tartımın finansal sonucu veya personel yetki sınırı uydurulmamalıdır.

## 7. Güvenli sonraki geliştirme sırası

1. Yeni bir başlangıç snapshot'ı ile dal ve kaynak SHA'larını sabitle.
2. Personel üyelik/izin/atama tabloları ve RPC'lerini yalnızca geliştirme tasarımında tamamla.
3. Sürümlü tartım veri modelini ve eski trigger'dan ayrımını izole Supabase test ortamında doğrula.
4. Yeni tartım RPC'si ve negatif yetki testlerini tamamla.
5. Ancak bundan sonra Yönetici ve personel arayüzlerini yeni RPC'lere bağla.
6. Müşteri kabul/red görünümünü ve raporları sürüm ayrımıyla güncelle.

## 8. Güvenlik sınırları

Bu denetimde Supabase'e bağlanılarak yeni sorgu veya yazma yapılmadı; tablo, fonksiyon, trigger, RLS, Storage policy değiştirilmedi. Migration, deploy, PR veya merge yapılmadı. `main` dalına dokunulmadı.
