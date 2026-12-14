# Supabase entegrasyon doğrulaması

Testler yalnızca loopback adresindeki yerel Supabase’e bağlanır. Boş ve ayrı bir proje kullanın. Testler sentetik hesaplar, finans kayıtları, gönderiler ve fotoğraflar oluşturur. Kullanıcı verilerini veya canlı anahtarları aktarmayın.

## Çalıştırma

Docker, Node.js 24 ve Chromium gerekir. Entegrasyon iş akışı ücretsiz GitHub Actions çalıştırıcısında gerçek Auth, REST, Storage ve Mailpit servislerini başlatır. Yerelde aynı komutları çalıştırabilirsiniz.

```bash
npm ci
umask 077
cadir_local_config="$(mktemp)"
npx --yes supabase@2.122.1 start -x realtime,imgproxy,postgres-meta,studio,edge-runtime,logflare,vector,supavisor
npx --yes supabase@2.122.1 status -o json > "$cadir_local_config"
node tests/supabase-integration.mjs "$cadir_local_config"
npx --yes supabase@2.122.1 db advisors --local --type security --level info --fail-on none -o json
npm run web:prepare
npx playwright install chromium
node tests/supabase-endurance.mjs "$cadir_local_config"
npm test
npm run test:release
npx --yes supabase@2.122.1 stop --no-backup
rm -f "$cadir_local_config"
```

GitHub Actions testleri AAL1 ve TOTP ile oluşturulan AAL2 oturumlarını ayrı ayrı kullanır. Yetkisiz rol kontrolleri, gerçek Storage yükleme ve indirme, hesap silme, çıkış, parola kurtarma e-postası ve eşzamanlı gönderi ile ödeme istekleri kapsamdadır. Yönetim formunda kaybolan yanıt ve çift gönderim ayrıca Chromium’da sentetik yanıtlarla doğrulanır.

Tarayıcı dayanıklılık testi, 24 sentetik gönderisi olan müşteri hesabında yaklaşık üç dakika boyunca gönderi listesi, gönderi ayrıntısı ve profil arasında dolaşır. Gerçek yerel API ile tur gecikmesinin p95 değeri ölçülür. Chromium’un çöp toplaması sonrasında JS heap, DOM düğümü, doküman ve dinleyici sayıları kaydedilir. Bu değerler bir QA iş yükünü temsil eder. Uzun süreli fiziksel cihaz ve canlı kapasite ölçümleri ayrı çalışmadır.

## Advisor ve yayın kapsamı

Proje düzeyindeki sızmış parola koruması ve `pg_net` kurulum şeması bu uygulama migration’ıyla değiştirilmez. Bazı RLS tabloları uygulama rolüne doğrudan erişim vermeden RPC veya bakım işlerine hizmet eder. Raporlanan `SECURITY DEFINER` işlevlerinin çağrılabilirliği ile işlev içindeki sahiplik ve MFA koşulları ayrı denetlenir.

Oturum sonlandırma düzeltmesi PostgREST ön-istek kontrolü ve uygulamaya ait üç Storage bucket’ı için kısıtlayıcı RLS politikası ekler. Sunucu tarafı session kaydını kontrol eder. Bu migration farklı bir ortamda uygulanmadan önce varsa mevcut PostgREST ön-istek işleviyle birlikte değerlendirilir. ÇADIR-OUTLET Production kataloğunda önceki bir ön-istek işlevi tespit edilmedi.

[Entegrasyon iş akışı](../.github/workflows/supabase-integration.yml) · [Supabase oturumları](https://supabase.com/docs/guides/auth/sessions)
