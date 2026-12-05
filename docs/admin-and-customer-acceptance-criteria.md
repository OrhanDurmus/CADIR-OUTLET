# Yönetici Paneli — Mevcut Form ve Yeni Kabul Kriterleri

Branch: feature/customer-requested-updates
Kaynak: admin.html okuması. Bu belge tasarım/kabul kriteridir; uygulama kodu değildir.

## Mevcut davranış
- Yönetici gönderileri shipments, shipment_items ve shipment_operations ilişkileriyle okuyor.
- Kategori tartımında her kategori için tek bir gerçek ağırlık girdisi var.
- Tartım önizlemesi kategori birim fiyatları ve bonus üzerinden tutar hesaplıyor.
- Gönderiyi güncelle butonu şu anda form açıldığında aktif.
- Form gönderiminde paid için actual_kg ve approved_amount zorunlu; sonra shipment_operations tablosuna doğrudan INSERT/UPDATE yapılıyor.
- Dekont alanı yalnızca payment_status=paid iken gösteriliyor. Dosya payment-receipts/<shipment_id>/receipt yoluna yükleniyor.
- Mevcut kodda dekont yükleyen kişi ve yükleme zamanını ayrı metadata kaydına yazan mekanizma görünmüyor.
- Ödeme yöntemi shipments.payment_method / payment_label verisinde mevcut; panelde görünür etiketi eklenebilir.

## Yeni yönetici tartım ekranı — kabul kriterleri
Her kategori için müşteri beyanı kg (salt okunur), fiili değerlendirilen toplam kg, onaylanan kg ve onaylanmayan kg gösterilir. Değerler negatif olamaz. Onaylanan + onaylanmayan = fiili değerlendirilen toplam olmalı. Kategori ve gönderi toplamları tutarlı olmalı. Kategori dağılımı kaydedilmeden tartıldı aşamasına geçilememeli. Onaylanmayan ürünler müşteri detayında kategori ve kg ile görünmeli. Ödeme/bonus hesabının hangi miktarı baz alacağı netleşmeden hesaplama kodu değiştirilmemeli.

## Ödeme kanıtı — kabul kriterleri
- Ödeme yetkili kullanıcı paid durumunu kaydedebilir ve kanıt dosyası yükleyebilir.
- Paid kaydından önce kanıt metadata'sı ve Storage nesnesi sunucu tarafında bulunmalı.
- Metadata: shipment_id, storage_path, uploaded_by (auth.uid), uploaded_at (server timestamp), content_type, byte_size; hash opsiyonel.
- Butonun UI aktifliği yardımcıdır; gerçek kontrol RPC/DB katmanında yapılır.
- Kanıt doğrulama/onay statüsü eklenmez.
- Ödeme yetkili Staff için ilk kapsam ödeme durumunu kaydetme ve kanıt yüklemedir. Kanıt görüntüleme yetkisi açıkça kararlaştırılmadı; otomatik verilmez.
- Manager kanıtı görüntüleyebilir.
- Ödeme yetkisi olmayan Staff doğrudan tablo veya Storage üzerinden işlem yapamaz.
- Dosya yüklenip DB kaydı başarısız olursa yetim dosya temizliği ve güvenli tekrar deneme tanımlanır.

## Müşteri detayları — kabul kriterleri
- Onaylanan ürünler ve Onaylanmayan ürünler ayrı sekmeler.
- Her sekmede kategori ve kg görünür.
- İade/feragat yalnızca reddedilen miktar için yapılır.
- İade öncesinde kargo ücretinin müşteriye ait olduğu açıkça belirtilir.
- Karar shipment + kategori + kg bazında sunucu tarafında kaydedilir; tekrar çağrı mükerrer talep oluşturmaz.
- Mevcut durum çizelgesi, ödeme referansı/notu ve müşteri dekont görüntüleme korunur.
- Teknik UUID yerine insan tarafından okunabilir gönderi kodu gösterilir.

## Ayrıştırılması gereken konu
Mevcut payment-receipts dosyası müşteriye gösteriliyor. Yeni ödeme kanıtı müşteriye de gösterilecek mi, yoksa yalnızca işletme içi mi kalacak? Bu cevap olmadan tek bucket ve tek Storage policy tasarımı yapılmamalı.

## Test kabul kriterleri
- Ödeme yetkisi olmayan Staff paid kaydı yapamaz ve kanıt yükleyemez.
- Ödeme yetkisi olan Staff kanıt olmadan paid kaydı yapamaz.
- Yükleyen kullanıcı ve zaman sunucudan türetilir; istemciden gelen uploader bilgisi kabul edilmez.
- Dosya yoksa doğrudan RPC/REST çağrısı reddedilir.
- Onaylanan + onaylanmayan kg eşitliği DB tarafında doğrulanır.
- Müşteri yalnızca kendi gönderisi için karar verebilir.
- Eski gönderilerde assessment yoksa mevcut detay ve tutarlar değişmez.
