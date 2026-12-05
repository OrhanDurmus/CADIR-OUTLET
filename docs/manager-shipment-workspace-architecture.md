# ÇADIR OUTLET — Yönetici Gönderi Çalışma Alanı Mimarisi

> Tarih: 5 Aralık 2026  
> Hedef dal: `feature/customer-requested-updates`  
> Tür: Kaynak koduna dayalı hedef arayüz ve işlem mimarisi. Uygulama kodu, SQL, RLS, Storage veya canlı veritabanı değişikliği değildir.

## 1. Amaç ve sınır

Yönetici gönderi ekranı; gönderi kimliği, müşteri, beyan edilen ürünler, tartım/kabul-red, reddedilen ürün kararı, ödeme yöntemi, dekont, ödeme, lojistik ve işlem geçmişini tek çalışma alanında toplamalıdır.

Ekran tek yerde bulunabilir; ancak her işlem ayrı sunucu yetkisi ve ayrı durum geçişiyle yürütülmelidir. Bir formun görünmesi veya butonun etkin olması yetki sayılmaz.

Bu tasarım yalnızca mevcut yönetici arayüzünü ve hedef davranışı tanımlar. Personel arayüzü ayrı kalır; personel için yalnızca müşteri ad-soyadı gösterilmesi, telefon/e-posta/açık adresin açılmaması kuralı değişmez.

## 2. Kaynak kodunda doğrulanan başlangıç noktası

İncelenen kaynak: `admin.html` (hedef dal).

- Yönetici girişi `business_admins` üyeliği ve AAL2 doğrulamasıyla korunuyor.
- Gönderi sorgusu `id,user_id,created_at,estimated_total,cancelled,bonus_min_kg_snapshot,bonus_amount,shipment_items(*),shipment_operations(*)` alanlarını alıyor.
- Sorguda `payment_method` ve `payment_label` yok; dolayısıyla gönderi kartı bu kaynaktan seçilen ödeme yöntemini gösteremiyor.
- Müşteri profili `user_id,full_name,phone` ile yükleniyor. Gönderi araması ad ve telefon içeriyor.
- Mevcut teknik kayıt alanı tam gönderi UUID'sini ve müşteri UUID'sini gösteriyor.
- İnsan-okur gönderi kodu uygulamanın başka alanlarında zaten `CO-` + UUID'nin ilk sekiz karakteri biçiminde kullanılıyor.
- Gerçek aşama etiketleri: `pending`, `in_transit`, `received`, `weighed`, `completed`, `rejected`.
- Tartım girdileri kategori bazında mevcut; bonuslu akış `calculate_shipment_weighing` RPC'sini çağırıyor.
- Yönetici formu aşama, takip numarası, gerçek kg, onaylanan tutar, ödeme durumu, referans/not ve fotoğraf saklama alanlarını tek işlemde doğrudan `shipment_operations` tablosuna yazabiliyor.
- Dekont bölümü yalnızca `payment_status='paid'` iken gösteriliyor. Dosya `payment-receipts/<shipment_id>/receipt` yoluna doğrudan yükleniyor.
- Mevcut müşteri dekont okuma davranışı paid sonrası erişimle sınırlı.

## 3. Hedef ekran düzeni

### A. Gönderi başlığı ve kimlik

Üst bölümde:
- İnsan-okur gönderi kodu (mevcut `CO-XXXXXXXX` biçimi korunabilir).
- Oluşturulma tarihi ve yerel saat gösterimi.
- Güncel operasyon aşaması ve iptal/arşiv göstergesi.
- Müşteri ad-soyadı.
- Seçilen ödeme yöntemi ve varsa kullanıcıya gösterilen ödeme etiketi.

Yönetici görünümünde mevcut yönetici yetkileri kapsamında gereken iletişim bilgisi ayrı, kontrollü bir bölümde kalabilir. Personel DTO'suna telefon, e-posta veya açık adres hiçbir koşulda eklenmez.

Ham UUID'ler ana ekrandan kaldırılır. Yönetici teknik tanılama gerektiğinde UUID'leri ikincil “Teknik kayıt” ayrıntısında görebilir; müşteri ve personel ekranlarında gösterilmez.

### B. Beyan edilen ürünler

Her kategori satırı:
- Kategori adı
- Müşterinin gönderdiği/beyan ettiği kg
- İlgili ürün fotoğraflarına erişim
- Varsa fiyat snapshot'ı ve tahmini satır toplamı

Beyan edilen miktar ile tartım sonucu görsel ve veri katmanı olarak birbirinden ayrılır. Müşterinin ilk beyanı sonradan tartım değeriyle ezilmez.

### C. Tartım ve kabul/red

Her kategori için tek satırda:
- Ölçülen toplam kg
- Kabul edilen kg
- Reddedilen kg

Sunucu doğrulamaları:
- Tüm değerler sıfır veya pozitif olmalı.
- Kabul + red toplamı ölçülen kg ile eşleşmeli (tanımlanmış hassasiyet toleransı ile).
- Gönderide bulunmayan kategori kabul edilmemeli.
- Kategori ve toplam limitleri sunucudan doğrulanmalı.
- Fiyat, bonus ve onay tutarı istemciden güvenilir kabul edilmemeli; sunucuda hesaplanmalı.
- Gönderi kilitli, iptal edilmiş veya ödeme sonrası değiştirilemez durumdaysa tartım reddedilmeli.

Mevcut `shipment_operations.actual_items` alanı ile yeni kategori bazlı kabul/red kayıtlarının tek doğruluk kaynağı henüz kesinleşmedi. Bu karar verilmeden çift yazım veya iki farklı hesaplama kaynağı oluşturulmaz.

### D. Reddedilen ürün kararı

Red kg sıfırdan büyükse müşteri kararı ayrı bir bölümde gösterilir:
- Müşterinin seçimi: iade veya feragat.
- Kararın verildiği zaman.
- İade için geçerli durum ve sonraki işlem.
- Kargo ücretinin kaynağı/tutarı yalnızca iş kuralı kesinleştikten sonra gösterilir.

Personel yalnızca atanmış gönderide ve kendisine verilmiş iade işleme izni kapsamında iade operasyonunu ilerletebilir. Feragat/ödeme mahsuplaşması gibi finansal etkiler açık iş kuralı ve ayrı yetki olmadan personel tarafından belirlenemez.

### E. Ödeme alanı

Ayrı ve açık bir ödeme bölümü:
- Müşterinin seçtiği ödeme yöntemi.
- Sunucunun hesapladığı kesin tutar.
- Ödeme durumu.
- Dekont kanıtının durumu (yüklenmedi / yükleme bekliyor / bağlı / geçersiz veya iptal).
- Dekontu yükleyen personel ve sunucu kayıt zamanı.
- Ödemeyi paid işaretleyen kişi ve sunucu kayıt zamanı.

İstenen yöntem, mevcut `shipments.payment_method` ve/veya `payment_label` snapshot alanlarından okunur. Bu alanlar yeni gönderi sorgusuna eklenmelidir; değerler tahmin edilmez.

Ödeme işlemi iki ayrı kontrollü eylem olarak tasarlanır:
1. Dekont yükle: özel Storage alanına yükleme ve sunucu tarafında gönderi/personel/nesne ilişkisini doğrulayan proof metadata kaydı.
2. Ödemeyi işlendi olarak kaydet: yalnızca geçerli, aynı gönderiye bağlı proof mevcutsa ve ödeme durumu uygunsa sunucu RPC'siyle paid geçişi.

Dosya yüklemesi ile veritabanı transaction'ı atomik olmadığından yükleme kaydı, idempotency ve yarım kalan nesneler için temizleme akışı gerekir. Dosya yüklemesi tek başına ödeme durumunu değiştirmez.

Mevcut Storage policy'sindeki `payment_status='paid'` koşulu, proof önce yüklenmesi gereksinimiyle çelişir. Policy değişikliği ancak izole test ve açık onay sonrası tasarlanıp uygulanabilir. Müşterinin dekontu yalnızca paid sonrası okuyabilmesi korunmalıdır.

### F. Lojistik ve aşama

Takip numarası ve operasyon aşaması ödeme alanından ayrı tutulur. Aşama geçişleri sunucu durum makinesi tarafından doğrulanır. Arayüz, yalnızca kaynakta doğrulanmış aşama değerlerini kullanır; yeni durum adları iş kararı olmadan eklenmez.

“Gönderiyi güncelle” gibi tek bir genel buton; tartım, ödeme, dekont, iade ve lojistik değişikliklerini birlikte yazmamalıdır. Her eylem kendi RPC'sine, yetkisine, revision kontrolüne ve audit kaydına sahip olmalıdır.

### G. İşlem geçmişi

Kronolojik olay listesi:
- Tartım kaydı ve değişikliği
- Kabul/red sonucu
- Müşteri iade/feragat kararı
- İade hazırlama/gönderme adımları
- Dekont yükleme
- Paid işaretleme
- Lojistik aşama ve takip numarası değişikliği
- İşlemi yapan kişi ve sunucu zamanı

Geçmiş kayıtları değiştirilebilir güncel form alanı gibi değil, eklemeli audit/olay kayıtları olarak sunulmalıdır. Personel yalnızca kendi izin kapsamındaki operasyon olaylarını görür; yönetim/finans audit JSON alanlarına doğrudan erişemez.

## 4. Yetki sınırları

| İşlem/veri | Yönetici AAL2 | Normal personel | Ödeme izni olan personel |
|---|---|---|---|
| Gönderi operasyon görünümü | Yönetici DTO | Aktif atama + görüntüleme izni | Aktif atama + görüntüleme izni |
| Müşteri ad-soyadı | Evet | Evet, gerekli DTO alanı | Evet, gerekli DTO alanı |
| Telefon/e-posta/açık adres | Mevcut yönetici yetkisi kapsamında | Hayır | Hayır |
| Tartım/kabul-red | Yönetici akışı | Ayrı tartım izni + atama | Yalnızca ayrıca tartım izni varsa |
| İade operasyonu | Yönetici akışı | Ayrı iade izni + atama | Yalnızca ayrıca iade izni varsa |
| Dekont yükleme | Evet | Hayır | `payments.record` + atama |
| Paid işaretleme | Evet | Hayır | `payments.record` + atama |
| Dekont görüntüleme/indirme | Yönetici AAL2 | Hayır | Varsayılan hayır; ayrı karar gerekir |
| Personel/izin/atama yönetimi | Evet | Hayır | Hayır |
| Hassas tablolara doğrudan SELECT/UPDATE | Mevcut admin RLS sınırları | Hayır | Hayır |

Ödeme izni, müşterinin kişisel verilerine veya tüm finansal tablolara erişim anlamına gelmez. İzin anahtarı sabit allowlist üzerinden sunucu tarafında kontrol edilir. İstemci tarafından gönderilen rol veya actor kimliği yetki kaynağı olamaz.

## 5. İstemci ve sunucu sözleşmesi

Arayüzün çağıracağı hedef RPC grupları (isimler tasarım amaçlıdır; mevcut fonksiyon oldukları anlamına gelmez):
- Yönetici gönderi detayı ve geçmişi: `admin_get_shipment_operations`
- Personel atanmış gönderi listesi/detayı: `staff_get_assigned_shipments`, `staff_get_shipment_detail`
- Tartım: `staff_record_weighing`
- Aşama: `staff_update_shipment_stage`
- Dekont metadata bağlama: `staff_register_payment_proof`
- Paid geçişi: `staff_mark_shipment_paid`
- İade: `staff_process_return`

Her değiştirici çağrı:
- Oturum kimliğini `auth.uid()` üzerinden alır.
- Yönetici için üyelik + AAL2; personel için aktif üyelik + sabit izin + aktif atama kontrolü yapar.
- `expected_revision` ile eski ekranın yeni veriyi ezmesini önler.
- Uygun yerde idempotency anahtarı kullanır.
- Actor ve sunucu zamanını kaydeder.
- Açık alan allowlist'i olan DTO döndürür.
- Yetkisiz kaydın varlığını açığa çıkarmayan hata yanıtı verir.

Personel istemcisine `profiles`, `addresses`, `shipment_bank_recipients`, `settings_audit` veya ödeme kanıtı nesnelerine genel tablo/bucket erişimi açılmaz.

## 6. Kullanılabilirlik ve mobil düzen

- Geniş ekranda başlık ve özet üstte; operasyon bölümleri aşağıda sıralı kartlar halinde.
- Dar ekranda tek sütun; yatay taşan tablo yerine kategori başına dikey satır/kart.
- Ana eylemler bağlama göre görünür; ödeme butonu tartım ve gerekli proof tamamlanmadan etkinleşmez.
- Kritik eylemlerde işlem özeti ve açık onay gösterilir.
- Kaydetme sırasında çift tıklama engellenir; sonuç ve hata mesajları ilgili bölümde gösterilir.
- Bir bölümdeki hata diğer bölümlerin girilmiş verisini sessizce kaybettirmez.
- Klavye odağı, etiketler, kontrast ve dokunma hedefleri korunur.

## 7. Uygulama sırası ve bağımlılıklar

1. İş kararlarını kilitle: personel atama modeli, izin anahtarları, AAL, iade/kargo ücreti, dekont görüntüleme.
2. Veri modeli ve tek doğruluk kaynağı: tartım satırları, revision, proof metadata, ödeme olayları, iade kayıtları.
3. RPC ve yetki katmanı: önce okuma DTO'ları, sonra tartım/aşama, sonra proof ve paid, sonra iade.
4. RLS ve Storage policy tasarımı: mevcut müşteri ve yönetici erişimini koruyan negatif testler.
5. İzole test ortamında senaryolar: yetkisiz personel, atamasız personel, proof olmadan paid, başka gönderinin proof'u, tekrar çağrı, eşzamanlı düzenleme, müşteri PII sızıntısı.
6. Arayüz entegrasyonu: yönetici çalışma alanı ve ayrı personel ekranı.
7. UAT ve açık yayın onayı; ancak bundan sonra migration/deploy planı.

## 8. Açık kararlar ve blokajlar

- Personel atama stratejisi (tekil atama, ortak kuyruk veya hibrit) kesin değil.
- Personel için AAL seviyesi kesin değil.
- Tartımda `actual_items` ile yeni kabul/red satırlarının tek doğruluk kaynağı kararı kesin değil.
- Kısmi iade, kargo ücretinin tutarı/hesaplama/ödeme yöntemi ve feragat mahsuplaşması kesin değil.
- Dekontu yükleyen personelin kendi yüklediği dosyayı görüntüleyip görüntüleyemeyeceği kesin değil.
- Dekont saklama ve silme süresi kesin değil.
- Sözleşme metni ve sürümü henüz sağlanmadı.
- İnsan-okur gönderi kodu için mevcut `CO-` biçiminin kalıcı ve çakışmasız kod olarak kabulü ayrıca doğrulanmalı.

Bu kararlar verilmeden canlı şema/policy değişikliği veya ödeme akışının uygulanması güvenli değildir.

## 9. Sonuç

Yönetici ekranı tek bir gönderi çalışma alanı olabilir; ancak tartım, iade, dekont, ödeme ve lojistik işlemleri tek bir genel UPDATE çağrısına bağlanmamalıdır. Ekranın her bölümü ayrı sunucu yetkisi ve işlem sözleşmesiyle çalışmalıdır.

**Bu belge yalnızca mimari tasarımdır.** Uygulama kodu değiştirilmedi; Supabase'e SQL, migration veya veri yazılmadı; Storage policy değiştirilmedi; deploy veya PR yapılmadı.
