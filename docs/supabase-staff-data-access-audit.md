# Supabase Personel Veri Erişimi — Salt Okunur Şema ve RLS Denetimi

> İnceleme türü: Salt okunur SQL metadata sorguları. Herhangi bir DDL/DML, policy değişikliği, Storage değişikliği veya migration uygulanmadı. Production/canlı proje verisine yazma yapılmadı.

## 1. Doğrulanan mevcut şema

### `public.profiles`

Mevcut kolonlar:
- `user_id uuid NOT NULL`
- `full_name text NOT NULL`
- `phone text NULL`

Şemada ayrı `first_name` ve `last_name` kolonları görünmüyor. Bu nedenle tam ad metnini boşluklardan otomatik bölerek ad/soyad üretmek güvenilir kabul edilmemeli; çok parçalı ad/soyadlarda yanlış ayrım riski var. Şimdilik personel DTO'sunda tek bir `full_name` gösterim alanı kullanılabilir; ayrı ad/soyad alanı gerekecekse veri modeli ve mevcut profil kayıtları ayrıca tasarlanmalı.

### `public.addresses`

Mevcut kolonlar:
- `id`, `user_id`, `label`, `city`, `district`, `address`

Mevcut `own_address` policy'si yalnızca `auth.uid() = user_id` olan kullanıcının kendi adresine erişmesine izin veriyor. Personel için müşteri adresi okuma policy'si bulunmuyor.

### İlgili diğer tablolar

- `shipments` müşteri `user_id` ve `address_id` ilişkilerini içeriyor.
- `shipment_operations` finansal alanlar dahil operasyon ve ödeme alanlarını içeriyor.
- `business_admins` mevcut Yönetici kimliğini tutuyor.
- Şu an personel üyeliği/ataması/özel izin tabloları bulunmuyor.

## 2. Mevcut RLS ve GRANT bulguları

### Profiles

Mevcut SELECT policy `profiles_combined_read`:
- Kullanıcı kendi profilini okuyabiliyor.
- AAL2 + `business_admins` üyeliği olan Yönetici profilleri okuyabiliyor.
- Personel için ayrı okuma policy'si bulunmuyor.

Ancak `authenticated` rolünde `profiles` tablosuna tablo düzeyinde SELECT grant'i var. Postgres RLS satırları sınırlar; aynı tablo grant'i, satır erişimi verildiğinde kolonları personel bazında ayırmaz. Dolayısıyla yalnızca profiles RLS'ye personel SELECT kolu eklemek güvenli değildir: bu satırları açınca `phone` alanı da aynı SELECT yüzeyinde bulunur.

### Addresses

- `authenticated` SELECT grant'i mevcut.
- RLS yalnızca kendi adres satırını açıyor.
- Yöneticiye özel adres SELECT policy'si mevcut policy listesinde görünmedi; Yönetici uygulamasının adresi nasıl aldığı ayrı kaynak/işlev üzerinden teyit edilmeli.
- Personel adreslerini açan policy yok ve bu kural korunmalı.

### Shipments ve shipment_operations

- Her iki tabloda authenticated SELECT grant'i mevcut.
- `shipments_combined_read` ve `shipment_operations_combined_read` müşteri sahipliği veya AAL2 + Yönetici kontrolüyle satır görünürlüğü sağlıyor.
- Personel policy'si yok.
- `shipment_operations` için authenticated INSERT/UPDATE grant'leri de mevcut. Personel doğrudan tablo yazarı yapılmamalı; güvenli ve dar RPC kullanılmalı.
- Mevcut müşteri sahipliği politikası, personelin ileride eklenmesi sırasında finansal alanları da açabilecek geniş bir doğrudan sorgu modeli olarak kullanılmamalı.

## 3. Personel için önerilen güvenli veri mimarisi

1. Personel arayüzü `profiles`, `addresses`, `shipments` ve `shipment_operations` tablolarını geniş nested SELECT ile doğrudan sorgulamamalı.
2. Personel için ayrı bir dar veri DTO'su sunulmalı.
3. DTO, yalnızca görev için gerekli gönderi alanlarını ve müşterinin tek ad gösterim alanını (`full_name`) döndürmeli.
4. `phone`, e-posta, `addresses.address`, şehir/ilçe/adres detayları, banka bilgileri, ödeme referans/notları ve genel audit alanları personel yanıtına hiç dahil edilmemeli.
5. Personel görev kapsamı/ataması ve aktif üyelik her çağrıda sunucu tarafında doğrulanmalı.
6. Personel müşteri satırını görme izni, doğrudan `profiles` SELECT policy'si eklenerek verilmemeli. Mevcut tablo düzeyindeki SELECT grant'i nedeniyle bu yaklaşım kolon gizliliğini sağlamaz.
7. Güvenli seçenek, özel şemada sıkı biçimde doğrulanan dar bir yardımcı fonksiyon ve sadece izinli alanları döndüren kontrollü RPC/DTO modelidir. SECURITY DEFINER gerekirse private/exposed olmayan şemada tutulmalı; fonksiyon içinde `auth.uid()`, aktif personel üyeliği, atama/izin ve hedef kayıt kapsamı kontrol edilmeli. EXECUTE yetkileri açıkça sınırlandırılmalı.
8. Alternatif bir tasarım seçilirse (ör. ayrıştırılmış personel dizin tablosu), bu tablo yalnızca personel için gerekli ad gösterim verisini taşımalı; telefon/e-posta/adres verisini kopyalamamalı.
9. Yönetici kişisel veri erişimi mevcut AAL2 + `business_admins` kontrolünde kalmalı.
10. Ödeme yetkisi müşteri kişisel veri kapsamını genişletmemeli.

## 4. Kritik uygulama tuzakları

- Sadece HTML'de telefon alanını gizlemek güvenlik değildir.
- Sadece RLS'ye personel satır erişimi eklemek, tablo düzeyinde SELECT grant'i varken telefon kolonunu gizlemez.
- Personel için `profiles(*)`, `addresses(*)`, `shipments(*)`, `shipment_operations(*)` gibi geniş select kullanımı yasaklanmalı.
- View kullanılacaksa PostgreSQL sürümüne göre RLS davranışı doğrulanmalı; PostgreSQL 15+ üzerinde `security_invoker=true` varsayılan olmayan davranışlar için ayrıca değerlendirilmelidir. Güvenlik invoker olmayan view'lar RLS'yi aşabilir.
- JWT `user_metadata` değerleri rol/izin kararı için kullanılmamalı; kullanıcı tarafından düzenlenebilir.
- Personel rolü `business_admins` tablosuna eklenmemeli.
- `service_role` anahtarı tarayıcıya verilmemeli.
- Her yeni RPC için anon, normal authenticated, normal personel, ödeme yetkili personel, Yönetici AAL1 ve Yönetici AAL2 negatif/pozitif testleri yapılmalı.

## 5. Doğrulanmış test gereksinimleri

1. Normal personel gönderi listesini açtığında müşteri `full_name` alanı dışında telefon/e-posta/adres verisi payload içinde bulunmamalı.
2. Ödeme yetkili personel de aynı kişisel veri kısıtına tabi olmalı.
3. Personel doğrudan `profiles` sorgusuyla başka müşterinin telefonunu alamamalı.
4. Personel doğrudan `addresses` sorgusuyla müşterinin adresini alamamalı.
5. Personel atanmadığı gönderinin özetini veya müşteri kimlik bilgisini alamamalı.
6. Personel `shipment_operations` üzerinden finansal alanları okuyamamalı veya doğrudan güncelleyememeli.
7. Yönetici AAL1 ile kişisel veri RPC'sine erişememeli; AAL2 ile yetkili erişim mümkün olmalı.
8. İstemci payload'ına `role=admin` veya `payments.record` eklemek yetki sağlamamalı.
9. Personel üyeliği pasifleştirilince yeni çağrılar reddedilmeli.
10. API yanıtı, hata mesajı, arama, export ve log payload'larında yasaklı kişisel alanlar sızmamalı.

## 6. Açık teknik karar

Müşteri profili şu anda tek `full_name` alanında saklanıyor. Kullanıcının talebi personelin yalnızca ad ve soyad görmesi yönünde. Bu nedenle:
- İlk sürümde tek `full_name` gösterimi kullanılabilir; telefon ve adres alanları tamamen hariç tutulur.
- Arayüzde ad ve soyad ayrı alanlar halinde zorunlu olacaksa, güvenilir kaynak verisi/kolonları eklenmeli ve mevcut `full_name` değerlerini otomatik bölme işlemi yapılmamalı.
- E-posta `profiles` tablosunda kolon olarak bulunmuyor; auth kaynağından personele e-posta döndüren herhangi bir join/DTO eklenmemeli.

Bu doküman yalnızca mevcut metadata ve güvenli tasarım önerilerini kaydeder; canlı erişim davranışını değiştirmez.
