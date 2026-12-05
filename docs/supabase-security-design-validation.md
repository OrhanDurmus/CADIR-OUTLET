# ÇADIR OUTLET — Supabase Resmî Dokümantasyonuyla Güvenlik Tasarımı Doğrulaması

> İnceleme tarihi: 5 Aralık 2026  
> Kapsam: Hedef veri modeli ve RPC taslağının Supabase'in güncel resmî dokümantasyonuyla masa başı karşılaştırması.  
> Bu çalışma salt okunur dokümantasyon incelemesidir. Proje veritabanına bağlanılmadı; SQL, RLS, grant, Storage veya uygulama değişikliği yapılmadı.

## 1. Doğrulanan resmî kurallar

### 1.1 Exposed şemalarda RLS zorunluluğu

Supabase, exposed şemalardaki tablolarda RLS'nin etkin olmasını şart koşan güvenlik yaklaşımını belgeliyor. SQL ile oluşturulan tablolarda RLS'nin ayrıca etkinleştirilmesi ve yalnızca gerekli Postgres rolüne gerekli grant'lerin verilmesi gerekiyor.

**ÇADIR OUTLET etkisi**
- Yeni tabloların tamamı için RLS durumu açıkça tasarlanmalı.
- RLS tek başına yeterli değil; tablo/kolon grant'leri ayrıca en az yetki ilkesine göre belirlenmeli.
- Personel tablosuna SELECT grant verip yalnızca RLS ile telefon/adres sütunlarını saklamaya çalışılmamalı.
- Personel DTO'su ve tablo erişimi ayrı güvenlik sınırları olarak ele alınmalı.

Kaynak: https://supabase.com/docs/guides/database/postgres/row-level-security

### 1.2 SECURITY DEFINER fonksiyonları

Resmî dokümantasyon, SECURITY DEFINER fonksiyonlarının çağıranın yetkileri yerine fonksiyon sahibinin yetkileriyle çalıştığını ve RLS'yi aşabildiğini açıklıyor. Bu nedenle yalnızca bir izin hatasını çözmek için SECURITY DEFINER eklenmemeli.

Gerçekten gerekiyorsa:
- Fonksiyon mümkünse API'ye açık olmayan bir şemada tutulmalı.
- Fonksiyon gövdesi çağıran kullanıcıyı `auth.uid()` ile doğrulamalı.
- `search_path` sabitlenmeli; nesneler şema adıyla nitelendirilmeli.
- Varsayılan PUBLIC EXECUTE ayrı değerlendirilip gereksiz rollerden kaldırılmalı.
- Yalnızca gerekli çağıran role EXECUTE verilmeli.
- SECURITY DEFINER kodu, RLS ve rol kontrolleri ayrıca test edilmeli.

**ÇADIR OUTLET etkisi**
Hedef RPC taslağında geçen fonksiyonların hepsi otomatik olarak SECURITY DEFINER yapılmayacak. Önce SECURITY INVOKER ile yapılabilirlik incelenecek. Hassas tablo erişimini kontrollü biçimde aşması gereken dar yardımcılar için ayrı güvenlik incelemesi yapılacak. API'ye açık fonksiyon ile private yardımcı arasındaki çağrı ve EXECUTE zinciri uygulama öncesinde açıkça çizilecek.

Kaynak: https://supabase.com/docs/guides/database/postgres/row-level-security

### 1.3 RLS'de JWT ve MFA

Resmî dokümantasyon:
- `auth.uid()` kimliği belirlemek için kullanılabilir; oturum yoksa null döner.
- `user_metadata` kullanıcı tarafından değiştirilebilir; yetkilendirme kaynağı yapılmamalıdır.
- `app_metadata` kullanıcı tarafından değiştirilemez; ancak JWT içeriği token yenilenene kadar eski kalabilir.
- MFA seviyesi JWT içindeki `aal` değeriyle RLS kurallarında kontrol edilebilir.

**ÇADIR OUTLET etkisi**
- Personel izinleri için mevcut tasarımda önerildiği gibi veritabanındaki aktif üyelik/izin kayıtları esas alınacak; istemci payload'ı veya `user_metadata` kullanılmayacak.
- Yetki iptalinin anında geçerli olması isteniyorsa yalnızca JWT'deki `app_metadata` rolüne güvenilmeyecek.
- Yönetici AAL2 şartı hem korumalı veritabanı işlemlerinde hem de uygulamanın mevcut oturum kontrolüyle uyumlu biçimde doğrulanmalı.

Kaynak: https://supabase.com/docs/guides/database/postgres/row-level-security

### 1.4 Storage politika kapsamı ve yükleme

Storage erişimi `storage.objects` tablosundaki RLS politikalarıyla kontrol edilir. Politikalar yükleme, indirme, listeleme, taşıma, kopyalama, güncelleme, silme ve signed URL oluşturma gibi işlemleri etkiler.

Dokümantasyondaki önemli ayrım:
- Yeni dosya yükleme için INSERT politikası gerekir.
- `upsert` kullanılıyorsa INSERT'e ek olarak SELECT ve UPDATE izinleri gerekir.
- Storage nesne metadata'sı SQL'den doğrudan değiştirilmemeli; dosya işlemleri Storage API üzerinden yapılmalıdır.

**ÇADIR OUTLET etkisi**
- Mevcut dekont yüklemesi `upsert: false` olarak raporlandığından yeni ödeme kanıtı akışında gereksiz SELECT/UPDATE erişimi varsayılmayacak.
- Personelin yalnızca belirli gönderi için dosya yüklemesi, path doğrulaması ve metadata kaydı birlikte tasarlanmalı.
- `storage.objects` kayıtları doğrudan INSERT/UPDATE/DELETE ile yönetilmeyecek.
- Mevcut müşteri dekont okuma ve Yönetici erişimi korunurken personel için genel bucket okuma politikası eklenmeyecek.

Kaynaklar:
- https://supabase.com/docs/guides/storage/security/access-control
- https://supabase.com/docs/guides/storage/schema/design

### 1.5 Yeni tabloların Data API'ye açılması

Supabase changelog'a göre yeni tabloların Data ve GraphQL API'ye otomatik açılması 2026-10-30 itibarıyla tüm projelerde kapatılmıştır. Yeni tablolar için API erişimi bilinçli biçimde yapılandırılmalıdır.

**ÇADIR OUTLET etkisi**
- Yeni tabloların public şemada oluşturulması tek başına PostgREST erişimi sağlayacağı anlamına gelmez.
- Her tablo için gerçekten doğrudan API erişimi gerekip gerekmediği sorgulanmalı.
- Personel tablolara doğrudan erişmeyecekse bu tabloları API'ye açmak yerine kontrollü RPC erişim modeli tercih edilmeli.
- Gerekli grant'ler RLS ile birlikte ve açıkça tasarlanmalı.

Kaynak: https://supabase.com/changelog/tables-not-exposed-by-default

### 1.6 CLI v3 migration iş akışı

Supabase changelog, CLI v3'ün varsayılan olarak local hedefe yöneldiğini, hosted değişikliklerde onay istediğini ve bazı eski komutları kaldırdığını belirtiyor.

**ÇADIR OUTLET etkisi**
- İleride CLI kullanılacaksa önce kurulu sürüm `--version` ve komutlar `--help` ile doğrulanmalı.
- Yerel geliştirme ve hosted proje hedefleri açıkça ayrılmalı.
- Migration dosyası oluşturma ve migration uygulama adımları canlı projeye yanlışlıkla yönelmeyecek şekilde doğrulanmalı.
- Bu doküman kapsamında CLI komutu çalıştırılmadı.

Kaynak: https://supabase.com/changelog/supabase-cli-v3-local-by-default

## 2. Önceki teknik taslağa eklenen düzeltmeler

1. **RPC güvenlik niteliği:** RPC adları ve işlevleri taslak olarak kalır. SECURITY INVOKER/DEFINER kararı her fonksiyon için ayrı yapılacaktır.
2. **Fonksiyon şeması ve erişimi:** Private yardımcı fonksiyonların doğrudan istemci RPC'si olarak çağrılabileceği varsayılmayacak. Exposed API yüzeyi ve private yardımcı çağrı zinciri ayrı tasarlanacaktır.
3. **Storage upload:** Mevcut akışta upsert kapalı olduğundan yalnızca yükleme için SELECT/UPDATE izni gerekmiyor. İleride upsert açılırsa gereksinim yeniden değerlendirilecek.
4. **Storage metadata:** `storage.objects` tablosu salt okunur metadata kaynağı olarak ele alınacak; dosya işlemleri Storage API üzerinden yürütülecek.
5. **Data API exposure:** Yeni tablolar için otomatik API exposure varsayımı yapılmayacak; açık grant ve RLS tasarımı gerekecek.
6. **Anlık yetki iptali:** JWT claim'lerinin eskiliği nedeniyle personel izin/atama iptali her hassas RPC'de veritabanından kontrol edilecek.

## 3. Açık teknik riskler — henüz çözülmedi

- API'ye açık RPC ile private yardımcı fonksiyon arasındaki en güvenli çağrı/EXECUTE mimarisi.
- Mevcut tartım trigger'ının personel RPC'siyle uyumlu biçimde yeniden tasarlanması.
- Dosya yüklenip metadata kaydı başarısız olduğunda sahipsiz Storage dosyalarının telafi/temizlik süreci.
- Dekont yükleyen ve ödemeyi işaretleyen kullanıcıların ayrı ayrı kaydı ve idempotency.
- Mevcut `payment-receipts` müşteri okuma politikasının yeni kanıt metadata tablosuyla ilişkisi.
- Personel MFA/AAL gereksinimi.
- Projenin gerçek Data API exposed schema ve grant ayarlarının ayrıca okunarak doğrulanması.

## 4. Sonuç

Hedef modelin temel ilkeleri Supabase dokümantasyonuyla uyumludur: exposed tablolar için RLS, en az yetki, JWT kullanıcı metadata'sına güvenmeme, SECURITY DEFINER kullanımını daraltma ve Storage işlemlerini API üzerinden yapma.

Bununla birlikte, RPC fonksiyonlarının kesin güvenlik modeli henüz tamamlanmış değildir. Bu nedenle mevcut taslak doğrudan migration'a çevrilmeye hazır kabul edilmemelidir.

**Sonraki adım:** Projenin mevcut salt okunur şema/grant/RLS/Storage envanteriyle bu doğrulamayı eşleştirip tablo bazlı erişim matrisi ve RPC güvenlik sınıflandırması çıkarmak. Canlı değişiklik için ayrı açık onay gereklidir.
