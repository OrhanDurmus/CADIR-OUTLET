# CADIR-OUTLET

Statik PWA müşteri uygulaması ve yönetim paneli. Veriler Supabase üzerinden okunur ve yazılır.

## Dosyalar

- `index.html`: müşteri uygulaması
- `admin.html`: MFA korumalı yönetim paneli
- `scripts/customer-disposition-v2.js`, `scripts/admin-disposition.js` ve `scripts/admin-staff.js`: Müşteri iade tercihleri, yönetici kuyruğu ve personel erişim yönetimi
- `manifest.webmanifest`: PWA manifest
- `sw.js`: çevrimdışı önbellek
- `logo.png`: uygulama logosu

## Kurulum ve test

Node.js 24, npm ve Python 3 gerekir. Uygulama dosyaları `www/` altında hazırlanır.

```bash
npm ci
npm test
npx playwright install chromium webkit
npm run test:barcode
npm run test:release
npm start
```

- Müşteri uygulaması `http://127.0.0.1:4173/`
- Yönetim paneli `http://127.0.0.1:4173/admin.html`
- Yalnızca statik derleme için `npm run web:prepare` kullanın. Web sunucusunun kökü `www/` olmalıdır.
- Varsayılan yapı mevcut Supabase projesine bağlanır. İzole staging için derlemeden önce `.env.example` içindeki iki değişkeni shell üzerinden dışa aktarın. Yapıya yalnızca Supabase publishable anahtarı girer.
- [Mobil derleme, mağaza teslimatı ve geri dönüş](docs/mobil-yayin-ve-devir.md)

## Yönetimden doldurulacak bilgiler

Yönetim > Marka ve uygulama yönetimi bölümünden girilebilir:

- İletişim e-postası
- İletişim telefonu
- KVKK metni
- Gizlilik politikası
- Kullanım koşulları
- Gönderim koşulları
- Logo, marka renkleri ve duyurular
- Bakım modu ve bakım mesajı

Bu alanlar doldurulmadan çalışma akışında ister yasal metin olarak göstermeyin; boş placeholder metinler kullanıcı arayüzünde gösterilmez.

## PTT ve ödeme

PTT entegrasyonu bilinçli olarak pasif ve otomatik kargo kodu devre dışıdır. Kurumsal API bilgileri, sözleşme ve sunucu tarafı servisi hazır olmadan canlı entegrasyon açılmamalıdır.

Mevcut ödeme akışı gerçek para transferi yapmaz. Ödeme onayı, dekont ve raporlama yönetim ve Supabase RPC/RLS süreçleriyle işletme tarafından doğrulanır.

## Supabase

Yeni ve boş yerel Supabase projesi için [şemayı yeniden kurma ve doğrulama kılavuzunu](docs/supabase-yeniden-kurulum.md) kullanın. Aktif başlangıç migration’ı uygulama tablolarını, RPC’leri, yetkileri ve özel Storage bucket’larını kurar. Tarihsel SQL dosyaları `supabase/history/` altında korunur.

### İade, personel ve hesap silme

- İade ve feragat akışı, müşterinin yalnızca kendi tartımı tamamlanmış gönderisi için tek karar kaydetmesini sağlar. İade talebi otomatik kargo veya geri ödeme başlatmaz.
- Tam yetkili yönetici, **Personel ve yetkiler** bölümünden personel hesaplarını ve modül izinlerini yönetir. Yönetici erişimi MFA/AAL2 gerektirir. Personel veritabanında yetkisine göre işlem yapar. Ödeme itirazı gibi ayrıca AAL2 şartı olan işlemler kendi politikalarıyla korunur.
- Gönderi yetkili personel tamamlanan, reddedilen ve iptal edilen gönderileri görmez. Personel ekranı müşterinin adını gösterir. Yönetici ekranında telefon da gösterilebilir.
- Müşteri profilindeki **Hesabımı sil** düğmesi kendi hesabına ait RPC’yi çağırır. Yönetici ve personel hesapları bu yolla silinemez. İlişkili yasal kayıtlar veya Storage nesneleri bulunan hesaplar destek incelemesi gerektirebilir.
- Personel hesabı yönetimi için kullanılan `supabase/functions/admin-create-staff/index.ts` Edge Function’ı, Supabase’in sunucu ortam değişkenlerini kullanır. Staging’de bu işlev için ayrı kurulum gerekir. Service-role anahtarı tarayıcıya eklenmez.
- Yasal metin taslakları `yasal-metinler.md` dosyasında yer alır. İşletme bilgileriyle tamamlanan metinler yönetim paneline girilir.

## Yönetim paneli: Barkod ve QR tarama

Gönderi yönetimi ekranında kamera ile QR/1D barkod tarama ve USB/Bluetooth klavye tipi okuyucu desteği aktiftir. Okutulan gönderi kodu, takip numarası, müşteri telefonu veya kayıt metni mevcut gönderilerde aranır; eşleşen gönderi açılır. Manuel arama korunur ve kısa aralıkta aynı kodun tekrar okutulması engellenir.

EAN/UPC ürün barkodları kod türü olarak tanınır. Ancak mevcut veri modelinde ürün stok/SKU/barkod eşleştirme tablosu bulunmadığı için ürün barkodundan ürün kartı getirme henüz desteklenmez; bunun için ürün barkodu alanı ve ürün kayıt ekranı gerekir. Kamera kullanımı HTTPS ve tarayıcı kamera izni gerektirir.
