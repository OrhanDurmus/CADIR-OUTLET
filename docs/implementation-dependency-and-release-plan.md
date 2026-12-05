# ÇADIR OUTLET — Uygulama Bağımlılık, Aşama ve Doğrulama Planı

> Tarih: 5 Aralık 2026  
> Hedef dal: `feature/customer-requested-updates`  
> Tür: Önceliklendirilmiş uygulama planı. Kod, migration veya canlı sistem değişikliği değildir.

## 1. Amaç

Bu plan, müşteri talepleri için hazırlanmış veri modeli, RPC sözleşmeleri, güvenlik incelemeleri, arayüz mimarileri ve test matrisini tek bir uygulanabilir sıraya bağlar.

Ana kural: Bir aşamanın çıkış koşulları tamamlanmadan sonraki aşamaya geçilmez. Özellikle canlı Supabase, Storage, migration, ödeme veya yayın işlemi ayrı açık onay gerektirir.

## 2. Değişmez güvenlik ve çalışma sınırları

- Yalnızca `feature/customer-requested-updates` dalında çalışılır.
- `main` ve üretim dalı değiştirilmez.
- Üretim müşteri verisi testte kullanılmaz.
- İlk uygulama ve doğrulama izole geliştirme/test ortamında sentetik verilerle yapılır.
- Personel yalnızca gerekli operasyon DTO'sunu alır; müşteri ad-soyadı dışında telefon, e-posta ve açık adres gösterilmez.
- Ödeme izni, müşteri PII'si veya tüm finansal tablolara erişim sağlamaz.
- Ödeme paid olmadan önce geçerli dekont kanıtı zorunludur.
- İstemciden gelen rol, actor ID, fiyat, bonus veya kesin tutar yetki/hesap kaynağı değildir.
- Hassas yazma işlemleri genel tablo UPDATE yerine sunucu tarafı yetkili RPC'lerle yapılır.
- Her kritik değişiklik actor, sunucu zamanı, revision ve gerektiğinde idempotency ile izlenir.
- Testler, kod incelemesi ve CI başarıları tek başına canlıya geçiş izni değildir.

## 3. Uygulamaya başlamadan önce kilitlenecek kararlar

Aşağıdaki kararlar teknik uygulamayı doğrudan etkiler. Codex bunları tahmin ederek seçmemelidir.

| Karar | Seçenek/eksik bilgi | Etkilediği alan | Blokladığı aşama |
|---|---|---|---|
| Personel atama modeli | Yönetici tekil ataması / ortak kuyruk / hibrit claim | Atamalar, liste DTO'su, eşzamanlı işlem | Veri modeli ve personel RPC |
| Personel güvence seviyesi | AAL1 mi, AAL2 mi? | Oturum ve hassas personel işlemleri | RPC ve arayüz |
| Tartım tek doğruluk kaynağı | Mevcut `shipment_operations.actual_items` genişletilecek mi, yeni satır tablosu mu? | Kabul/red, fiyat, müşteri detayları | Tartım şeması/RPC |
| Kısmi iade | Reddedilen miktarın bir kısmı iade edilebilir mi? | İade miktarı, stok/ürün takibi | İade veri modeli |
| İade kargo bedeli | Kim belirler, nasıl tahsil edilir, hangi durumda gönderim açılır? | İade durumu ve ödeme | İade RPC/UI |
| Feragat karşılığı | Ürün bırakma tercihi herhangi bir mahsuplaşma doğurur mu? | Finansal hesap | İade/ödeme entegrasyonu |
| Dekont görünürlüğü | Yükleyen personel kendi yüklediği dekontu görebilir mi? | Storage SELECT ve DTO | Storage policy |
| Dekont saklama süresi | Süre ve silme/retention kuralı | Storage cleanup ve yasal süreç | Proof uygulaması |
| Sözleşme metni | Nihai metin, sürüm ve yürürlük tarihi | Kabul kaydı ve müşteri ekranı | Sözleşme uygulaması |
| Gönderi kodu | `CO-` + ilk 8 UUID karakteri kalıcı kod olarak yeterli mi? | İnsan-okur referans | Kod üretimi/benzersizlik |
| İade adresi | Kayıtlı adres seçimi mi, yeni adres mi; adresi kim işleyebilir? | Gizlilik ve kargo operasyonu | İade UI/RPC |
| Ödeme rolünün kapsamı | Proof yükleme + paid işaretleme dışında bir işlem var mı? | İzin allowlist'i | Personel izin yönetimi |
| Personel assignment kuralı | Aynı gönderiye aynı anda kaç aktif personel atanabilir? | Constraint ve concurrency | Atama modeli |

Karar verilmeyen alanlar için bağımsız işler sürdürülebilir; ancak ilgili bloklu aşamaya geçilmez.

## 4. Aşama haritası

| Aşama | Başlık | Çıktı | Ön koşul |
|---|---|---|---|
| 0 | Kaynak ve kapsam sabitleme | Başlangıç SHA'ları, dosya envanteri, kabul kriterleri | Mevcut feature branch |
| 1 | İş kararlarını kilitleme | Karar kaydı ve onaylanmış kurallar | Aşama 0 |
| 2 | Veri modeli ve migration taslağı | İlişkiler, constraint, index, revision ve rollback tasarımı | İlgili iş kararları |
| 3 | Yetki/RPC çekirdeği | Admin/staff/customer RPC'leri, DTO allowlist'i, ACL tasarımı | Aşama 2 |
| 4 | Tartım ve kabul/red | Sunucu hesaplaması, kategori satırları, revision ve audit | Tartım doğruluk kaynağı kararı |
| 5 | Sözleşme kabulü | Etkin sözleşme, hash/sürüm, gönderiyle atomik kabul | Sözleşme metni/sürümü |
| 6 | Dekont ve ödeme | Önce proof, sonra paid; Storage telafi ve idempotency | Ödeme iş kuralı ve proof policy tasarımı |
| 7 | İade/feragat | Müşteri kararı, iade yaşam döngüsü, ücret ve adres akışı | İade kararları |
| 8 | Personel ve atama | Üyelik, dar izinler, atama, personel ekranı | Atama ve AAL kararları |
| 9 | Yönetici/müşteri arayüz entegrasyonu | Gönderi çalışma alanı ve müşteri sekmeleri | İlgili RPC'ler testten geçmiş |
| 10 | Uçtan uca güvenlik ve regresyon | Test raporu, negatif erişim kanıtları, kabul sonucu | Aşamalar 3–9 |
| 11 | Yayın hazırlığı | Release checklist, migration sırası, geri dönüş planı | Test ve müşteri kabulü |
| 12 | Canlıya geçiş | Ayrı onaylı migration/deploy | Açık yazılı yayın onayı |

## 5. Aşama ayrıntıları ve çıkış kapıları

### Aşama 0 — Kaynak ve kapsam sabitleme

İşler:
1. Feature branch'in başlangıç ve güncel HEAD commit'ini doğrula.
2. `admin.html`, `index.html`, mevcut SQL/migration dosyaları, Storage policy tanımları ve test yapılandırmasını envanterle.
3. Önceden hazırlanan 7+ tasarım belgesini kaynakla eşleştir; belgedeki öneri ile mevcut uygulamayı ayır.
4. Müşterinin ilk yedi talebini ve sonradan eklediği kararları tek kabul kriteri listesinde tut.

Çıkış koşulu:
- Kaynak envanteri güncel.
- Mevcut davranış / hedef davranış / öneri ayrımı açık.
- `main` ve canlı kaynaklarda değişiklik yok.

### Aşama 1 — İş kararlarını kilitleme

İşler:
1. Bölüm 3'teki kararlar için müşteriden/işletme sahibinden net yanıtları kaydet.
2. Her karar için seçenek, seçilen değer, karar sahibi, tarih ve etkilediği gereksinimi yaz.
3. Belirsiz kalan kararları açık blokaj olarak tut; varsayılan değer uydurma.

Çıkış koşulu:
- Bir sonraki aşamaya girecek veri modeli kararları yazılı.
- İade/ödeme/sözleşme gibi belirsiz kurallar teknik varsayıma dönüştürülmemiş.

### Aşama 2 — Veri modeli ve migration taslağı

Tasarım kapsamı:
- Personel üyelikleri, izin grant'leri ve gönderi atamaları.
- Kabul/red tartım satırları veya mevcut alanın kontrollü genişletilmesi.
- Sözleşme sürüm/hash ve kabul kanıtı.
- Dekont metadata/proof kayıtları.
- Ödeme olayları ve actor ayrımı.
- Reddedilen ürün kararı ve iade yaşam döngüsü.
- Revision/concurrency ve idempotency kayıtları.
- Gerekli FK, unique/check constraint, index, RLS ve Storage policy etkileri.

İşler:
1. Mevcut tablo/trigger/function bağımlılıklarını yeniden doğrula.
2. Yeni tabloların silme davranışı ve tarihçe korumasını tanımla.
3. Eski kayıtlar için geriye dönük veri uydurulmayacağını garanti et.
4. Her migration için ön koşul, veri etkisi, lock/performans etkisi ve rollback/forward-fix planı yaz.
5. DDL yalnızca taslak olarak hazırlanır; henüz çalıştırılmaz.

Çıkış koşulu:
- Şema taslağı, ilişkiler ve migration sırası kod incelemesinden geçmiş.
- Eski alanlarla yeni alanlar arasında tek doğruluk kaynağı belirlenmiş.
- Rollback/forward-fix ve veri kurtarma yaklaşımı yazılı.

### Aşama 3 — Yetki ve RPC çekirdeği

İşler:
1. Admin AAL2 ve business_admins kontrolünü RPC içinde doğrula.
2. Staff aktif üyelik, sabit izin ve aktif atamayı her çağrıda doğrula.
3. Customer sahiplik kontrolünü auth.uid() ile yap.
4. Personel DTO'su için alan allowlist'i uygula; full_name dışında telefon/e-posta/açık adres döndürme.
5. Hassas tablolarda personel doğrudan SELECT/UPDATE yetkisi açma.
6. SECURITY DEFINER, owner, search_path, RLS bypass ve EXECUTE ACL denetimini yap.
7. Her değiştirici RPC için idempotency, revision ve güvenli hata davranışını tanımla.

Çıkış koşulu:
- Yetkisiz kullanıcı doğrudan RPC çağrısıyla arayüz kontrollerini aşamıyor.
- Müşteri A/B izolasyonu ve personel PII negatif testleri geçiyor.
- Fonksiyon izinleri yalnızca gereken rollere açık.

### Aşama 4 — Tartım ve kabul/red

İşler:
1. Her kategori için ölçülen, kabul edilen ve reddedilen kg alanlarını tek kaynaktan üret.
2. Kabul + red = ölçülen toplam kontrolünü sunucuda uygula.
3. Fiyat/bonus/tutar hesaplarını sunucuya taşı.
4. Paid/locked/cancelled gönderi değişikliklerini engelle.
5. Revision ile eşzamanlı güncellemeyi kontrol et.
6. Audit olayını aynı transaction içinde oluştur.

Çıkış koşulu:
- 6 kg örneğinde 4 kg kabul + 2 kg red doğru gösteriliyor.
- Negatif, aşırı hassasiyetli, eksik kategori ve stale revision testleri geçiyor.
- Müşteri iki ayrı ürün sekmesini yalnızca kendi gönderisinde görüyor.

### Aşama 5 — Sözleşme kabulü

İşler:
1. İşletmenin verdiği nihai sözleşme metnini sürümleyerek sakla.
2. Etkin sözleşme metnini müşteri ekranında tam ve okunabilir göster.
3. Onay kutusunu varsayılan işaretsiz yap.
4. Sunucu kabul kanıtını kullanıcı/request/sürüm/hash/zaman ile bağla.
5. Gönderi oluşturma ile kabul kaydını tek transaction içinde oluştur.
6. Eski RPC imzası üzerinden sözleşmesiz bypass kalmadığını doğrula.

Çıkış koşulu:
- Onaysız gönderi sunucu tarafından oluşturulamıyor.
- Tekrarlanan request ikinci gönderiyi oluşturmuyor.
- Sözleşme değişirse eski kabul yeni sürüm yerine kullanılamıyor.

### Aşama 6 — Dekont ve ödeme

İşler:
1. Ödeme yöntemini shipment kartı/detay DTO'suna ekle.
2. Ödeme tutarını sunucunun kesinleştirdiği kaynaktan göster.
3. Proof upload için kısa ömürlü ve gönderiye/personel aktörüne bağlı akış tasarla.
4. Storage yüklemesinden sonra proof metadata'yı doğrula ve bağla.
5. Paid RPC'si proof varlığını, gönderi bağını, yetkiyi ve durum uygunluğunu yeniden doğrulasın.
6. Proof yükleyen ve paid işaretleyen aktörleri ayrı kaydet.
7. Yarım kalan Storage nesneleri için cleanup ve idempotency uygula.
8. Müşterinin dekontu yalnızca paid sonrası okuyabilme kuralını koru.

Çıkış koşulu:
- Proof olmadan paid geçişi imkânsız.
- Başka gönderinin proof'u kullanılamıyor.
- Normal personel ödeme işlemi yapamıyor.
- Ödeme personeli yalnızca `payments.record` izni ve aktif atama ile işlem yapabiliyor.
- Storage/DB hata senaryoları telafi edilebiliyor.

### Aşama 7 — İade ve feragat

İşler:
1. Müşterinin yalnızca reddedilen miktar için karar vermesini sağla.
2. İade adresini snapshot olarak koru; personel PII sınırını ihlal etmeden kargo sürecini tasarla.
3. Kısmi/tam iade kararını uygula.
4. Kargo ücretini belirleme/tahsil etme kuralını uygula.
5. Feragatın finansal etkisini yalnızca açık iş kararı varsa uygula.
6. İade state machine, actor/time/revision ve audit kayıtlarını ekle.

Çıkış koşulu:
- İade ücret/şartları belirsizken sevkiyat adımı açılamıyor.
- Müşteri kendi reddedilen ürün kararı dışında başka gönderiyi etkileyemiyor.
- Personel yetkisiz iade/ücret değişikliği yapamıyor.

### Aşama 8 — Personel ve atama

İşler:
1. Yönetici personel üyeliği oluşturur, askıya alır ve iptal eder.
2. İzinler ayrı ayrı verilir/geri alınır.
3. Yönetici gönderi atar; assignment geçmişi korunur.
4. Personel yalnızca atanmış gönderileri listeler.
5. Personel ekranı müşteri ad-soyadı dışında PII göstermez.
6. Ödeme izni operasyon izinlerinden bağımsız kalır.
7. Atama iptali/üyelik iptali mevcut oturum ve RPC erişimini anında etkisiz kılar.

Çıkış koşulu:
- Pasif personel, izinsiz personel ve atamasız personel negatif testleri geçiyor.
- Ödeme yetkisi olmayan personel dekont yükleyemiyor veya paid işaretleyemiyor.
- Personel doğrudan tablo sorgusuyla kapsam dışı veri alamıyor.

### Aşama 9 — Arayüz entegrasyonu

Yönetici:
- Tek gönderi çalışma alanı; bölümlere ayrılmış tartım, red/iade, ödeme, dekont, lojistik ve geçmiş.
- “Gönderiyi güncelle” genel doğrudan UPDATE akışı kaldırılır; işlem bazlı RPC çağrıları kullanılır.
- Ödeme yöntemi görünür.
- Teknik UUID ana görünümden kaldırılır; gerekli teknik ayrıntı ikincil görünümde tutulur.

Müşteri:
- Onaylanan/Onaylanmayan Ürünler sekmeleri.
- İade/feragat kararı ve durum bilgisi.
- Sözleşme onayı.
- İnsan-okur gönderi kodu ve anlaşılır geçmiş.
- Dekont paid sonrası mevcut görünürlük sınırında.

Personel:
- Ayrı ekran; yalnızca atanmış operasyonlar ve izin verilen eylemler.

Çıkış koşulu:
- UI, sunucu yetkisini tekrar etmez; yalnızca kullanıcı deneyimi kontrolü sağlar.
- Mobil ve masaüstü akışları kullanılabilir.
- Hata ve tekrar deneme durumları güvenli.

### Aşama 10 — Uçtan uca güvenlik ve regresyon

Test setleri:
- Mevcut belgede tanımlanan 45 senaryonun tamamı.
- Müşteri A/B veri izolasyonu.
- Personel aktif/pasif, izinli/izinsiz ve atanmış/atamasız negatif testleri.
- Telefon/e-posta/açık adres sızıntısı taraması.
- Proof olmadan paid, yanlış gönderi proof'u ve Storage/DB kısmi başarısızlık testleri.
- Sözleşmesiz eski RPC çağrısı ve idempotency tekrarları.
- Eşzamanlı tartım/ödeme/atama ve stale revision testleri.
- Mevcut gönderi oluşturma, müşteri hesap ekranı, fotoğraf ve dekont erişimi regresyonları.

Çıkış koşulu:
- Tüm kritik testler geçer.
- Hiçbir kritik/yüksek güvenlik açığı açık kalmaz.
- Test raporu commit ve test ortamı bilgisiyle saklanır.
- Başarısız testler için açık hata kaydı vardır; görmezden gelinmez.

### Aşama 11 — Yayın hazırlığı

İşler:
1. Migration sırasını ve geri dönüş planını son kez gözden geçir.
2. Secret/config ve ortam ayrımını doğrula.
3. Backup/restore stratejisini ve Storage dosyalarının etkisini doğrula.
4. CI, statik analiz, erişim testleri ve müşteri UAT sonucunu kaydet.
5. Release checklist ve yayın notlarını hazırla.

Çıkış koşulu:
- Tüm kabul kriterleri ve müşteri UAT onayı yazılı.
- Yayın adımları, etkilenecek kaynaklar ve rollback sorumluları belli.
- Kullanıcının ayrıca açık yayın onayı alınmış.

### Aşama 12 — Canlıya geçiş

Bu aşama yalnızca ayrıca açık onay verildiğinde yapılır. Önceki aşamaların tamamlanmış olması otomatik yayın yetkisi değildir.

- Onaylanan migration'lar kontrollü sırada uygulanır.
- Canlı smoke testler yalnızca önceden belirlenen güvenli kapsamda yapılır.
- İzleme ve rollback/forward-fix planı hazır tutulur.
- Başarılı/başarısız sonuç, commit ve migration kimlikleriyle raporlanır.

## 6. Test kapısı — asgari kritik senaryolar

| Alan | Başarısız sayılacak durum |
|---|---|
| Yetki | Personel doğrudan hassas tablo okuyabiliyor veya atamasız gönderiyi değiştirebiliyor |
| PII | Personel telefon, e-posta veya açık adres alabiliyor |
| Tartım | Kabul + red toplamı ölçülen kiloya eşit değil veya istemci tutarı belirleyebiliyor |
| Sözleşme | Sözleşme kabulü olmadan gönderi oluşturulabiliyor |
| Dekont | Geçerli proof olmadan paid yapılabiliyor |
| Proof sahipliği | Başka gönderinin proof'u bağlanabiliyor |
| İade | Ücret/karar kuralları belirsizken sevkiyat yapılabiliyor |
| Eşzamanlılık | Eski ekran yeni veriyi sessizce eziyor |
| Audit | Kritik değişiklikte aktör veya sunucu zamanı eksik |
| Regresyon | Mevcut müşteri gönderi/fotoğraf/dekont akışı bozuluyor |

## 7. Codex çalışma protokolü

Her görev Codex'e tek ve sınırlı paket olarak verilir:

1. Önce yalnızca incele ve planla; değişiklik yapma.
2. Etkilenecek dosya, tablo, RPC, policy, test ve riskleri listele.
3. Kapsam dışı dosya ve ortamları açıkça belirt.
4. Uygulama için kullanıcı onayı gereken adımı beklet.
5. Değişiklik sonrası diff, test çıktısı ve güvenlik etkisini raporla.
6. Bir görev tamamlanmadan sonraki görev paketine geçme.
7. Her commit feature branch üzerinde, küçük ve geri alınabilir olmalı.
8. Force push, main'e merge, canlı migration, deploy veya gerçek müşteri verisiyle test yok; bunlar ayrı onay gerektirir.

Codex'in raporunda mutlaka şu ayrım bulunmalı:
- Gerçekten değiştirilen dosyalar.
- Yalnızca incelenen dosyalar.
- Çalıştırılan testler ve gerçek sonuçları.
- Çalıştırılmayan testler ve nedenleri.
- Canlı sistemde yapılan/yapılmayan işlemler.
- Commit SHA ve branch HEAD.

## 8. Şu anki proje durumu

- Ayrı feature branch mevcut.
- Önceki gereksinim, güvenlik, veri modeli, RPC, ödeme, sözleşme, iade ve arayüz mimarisi belgeleri hazırlanmış durumda.
- Bu plan, belgeleri sıralı bir uygulama yoluna bağlıyor.
- Uygulama kodu henüz değiştirilmedi.
- Migration uygulanmadı.
- Canlı Supabase/Storage değiştirilmedi.
- Deploy ve PR yapılmadı.
- Açık iş kararları halen uygulama blokajı.

## 9. İlk gerçek uygulama paketi

Codex erişimi hazır olduğunda ilk paket doğrudan kod yazmak olmamalıdır:

**Paket 1 — Read-only implementation readiness**
- Feature branch HEAD ve working tree doğrula.
- Tüm mevcut migration/SQL dosyalarını envanterle.
- `admin.html` ve `index.html` çağrı noktalarını güncel kaynakla eşleştir.
- Mevcut RPC imzaları, trigger bağımlılıkları, RLS/Storage policy'leri ile hedef tasarım arasındaki farkları raporla.
- Test komutlarını ve izole ortam gereksinimlerini belirle.
- Hiçbir dosyayı değiştirme; SQL çalıştırma; migration/deploy yapma.
- Çıktı: uygulama öncesi fark ve risk raporu.

Bu rapor onaylandıktan sonra ilk dar kod paketi seçilir. Önerilen sıra: önce güvenli okuma DTO/RPC tasarımı ve testleri; ardından tartımın tek doğruluk kaynağı; sonra sözleşme, ödeme kanıtı ve iade/personel akışları. Sıra, aşama 1 kararlarına göre güncellenebilir.

## 10. Sonuç

Bu planın amacı hızlıca çok dosya değiştirmek değil; mevcut sistemi kırmadan, her adımı kanıtlanabilir ve geri alınabilir biçimde tamamlamaktır. Codex geldiğinde ilk görev salt okunur hazırlık denetimidir. Uygulama, migration ve yayın ayrı onay kapılarından geçecektir.

**Bu belge yalnızca planlamadır.** Kod, Supabase, Storage, migration, deploy veya PR üzerinde işlem yapılmamıştır.
