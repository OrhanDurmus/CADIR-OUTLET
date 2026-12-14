# Supabase uygulama şemasını yeniden kurma

Bu kurulum boş, izole Supabase PostgreSQL 17 ortamı içindir. Mevcut production ve staging migration geçmişi kendi ortamlarında korunur. Başlangıç migration’ını mevcut projeye push etmeyin veya mevcut projenin migration geçmişine kaydetmeyin.

## Kaynak dosyalar

- `supabase/migrations/` boş ortamı kuran aktif SQL setidir. Production katalog tanımlarındaki uygulama şemasını ve üç özel Storage bucket’ının yapılandırmasını içerir.
- `supabase/history/production/` salt okunur olarak kurtarılan 114 orijinal SQL kaydını içerir. `supabase/history/repository/` önceki 64 depo dosyasını özgün byte içeriğiyle korur.
- `supabase/history/reconciliation.json` 114 kaydın canlı dizi MD5 değerlerini, dışa aktarılan SQL’in SHA-256 değerlerini ve 64 eski dosyayla karşılaştırmayı içerir. 1 sürüm kimliği ve 19 dosya çifti eşleşti. SQL karşılaştırması, yorumları ve konum bilgisini yok sayan bütün dosya PostgreSQL ayrıştırma ağaçlarını kullanır.
- `supabase/verification/` kaynak katalog sorgusunu, beklenen parmak izlerini ve iki doğrulama betiğini içerir. `supabase/schema_baseline.sql` ve `supabase/staging/prod_policies.sql` tarihsel referanslardır.

Arşiv SQL’leri otomatik olarak çalıştırılmaz. Bazı kayıtlar önceki şema durumuna bağlı dönüşümler veya zamanlanmış işler içerir. Aktif migration doğrudan son uygulama şemasını kurar.

## Temiz kurulum

Docker Engine, Node.js 24 ve Python 3 ile yeni bir yerel checkout’ta çalıştırın. Docker daemon’u kullanıcı hesabınızdan erişilebilir olmalıdır. Port 54322’yi bu yerel proje kullanır.

```bash
python3 supabase/verification/verify-history.py
npx --yes supabase@2.122.1 db start
npx --yes supabase@2.122.1 db reset --local --no-seed --version 20261214112826
python3 supabase/verification/verify.py supabase_db_cadir-migration-check --assert-empty
```

Doğrulayıcı Docker Unix soketini kullanır. Şema karşılaştırması farklı bir sonuç bulursa hatayla çıkar. Beklenen değerler PostgreSQL katalog sorgusunun salt okunur sonucundan hesaplanır. Tablo ve sütun tanımları, kısıtlar, diziler, indeksler, fonksiyon gövde ve ayarları, tetikleyiciler, RLS, tablo ve sütun izinleri, fonksiyon çalıştırma izinleri, Storage politikaları ve bucket yapılandırması karşılaştırılır. Boşluk kontrolü uygulama tabloları, Auth kullanıcıları ve Storage nesnelerini de denetler. Bu karşılaştırma yakalanmış Production şema sürümüne kadar çalışır. Sonraki QA migration’larını uçtan uca doğrulayan ayrı [entegrasyon iş akışı](../.github/workflows/supabase-integration.yml) bulunur.

Kurulum Auth kullanıcılarını, iş verilerini, Storage dosyalarını, Edge Function sırlarını, e-posta ayarlarını veya zamanlanmış işleri taşımaz. Platforma ait Auth ve Storage temel şemasını Supabase’in kendi imajı hazırlar. Uygulamayı uçtan uca denemek için yerel projeye yalnızca sentetik hesaplar ve test ayarları ekleyin. Gelecekteki migration’ları `supabase migration new` ile aktif dizine ekleyin ve katalog farklarını doğrulayın.

[Supabase yerel geliştirme](https://supabase.com/docs/guides/local-development) · [Yerel veritabanını sıfırlama](https://supabase.com/docs/reference/cli/supabase-db-reset)
