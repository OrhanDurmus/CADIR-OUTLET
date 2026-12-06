# CADIR-OUTLET

Statik PWA müşteri uygulaması ve yönetim paneli. Veriler Supabase üzerinden okunur ve yazılır.

## Dosyalar

- `index.html`: müşteri uygulaması
- `admin.html`: MFA korumalı yönetim paneli
- `scripts/customer-disposition.js` ve `scripts/admin-disposition.js`: Onaylanmayan gönderiler için müşteri tercihi ve yönetici kuyruğu
- `manifest.webmanifest`: PWA manifest
- `sw.js`: çevrimdışı önbellek
- `logo.png`: uygulama logosu

## Çalıştırma

```bash
python3 -m http.server 4173
```

- Müşteri: `http://127.0.0.1:4173/`
- Yönetim: `http://127.0.0.1:4173/admin.html`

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

Uygulama aşağıdaki tabloları/RPC işlevlerini bekler:

- `business_settings`
- `payment_methods`
- `clothing_categories`
- `app_content`
- `profiles`
- `addresses`
- `bank_recipients`
- `shipments`
- `shipment_items`
- `shipment_operations`
- `shipment_archive`
- `star_memberships`
- `business_admins`
- `submit_photo_shipment` RPC
- `admin_photo_storage_usage` RPC

Tablo, RPC, Storage bucket ve RLS tanımları bu statik depo içinde bulunmuyorsa üretim ortamında ayrı migration dosyalarıyla sürümlendirilmelidir.

### Onaylanmayan ürün tercihi kurulumu

İade talebi/feragat özelliğinin veritabanı tarafı için `supabase/migrations/20261206090000_shipment_rejected_dispositions.sql` dosyasını Supabase SQL Editor'de çalıştırın. Bu migration, müşterinin yalnızca kendi tartımı tamamlanmış gönderisi için tek bir karar kaydetmesini sağlar; yönetici panelinde kayıtlı tercihler listelenir. İade seçeneği otomatik kargo/geri ödeme başlatmaz, işletmenin işleme alacağı bir iade talebi oluşturur. Migration daha önce çalıştırıldıysa ve REST API tabloyu bulamıyorsa SQL Editor'de `NOTIFY pgrst, 'reload schema';` komutunu çalıştırarak API şemasını yenileyin.

İade kapsamını (yalnızca onaylanmayanlar / tüm gönderi) kaydetmek için ilk migration'dan sonra `supabase/migrations/20261206092500_add_return_scope.sql` dosyasını da aynı Supabase projesinde çalıştırın.