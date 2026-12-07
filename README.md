# CADIR-OUTLET

Statik PWA müşteri uygulaması ve yönetim paneli. Veriler Supabase üzerinden okunur ve yazılır.

## Dosyalar

- `index.html`: müşteri uygulaması
- `admin.html`: MFA korumalı yönetim paneli
- `scripts/customer-disposition.js`, `scripts/admin-disposition.js` ve `scripts/admin-staff.js`: Müşteri iade tercihleri, yönetici kuyruğu ve personel erişim yönetimi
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

> **Yayın engeli (7 Aralık 2026):** Canlı CADIR-OUTLET Supabase projesinin migration geçmişi, depodaki migration dosyalarıyla uyuşmuyor; ayrıca bazı migration nesneleri veritabanında zaten mevcut. Bu nedenle aşağıdaki eski SQL Editor talimatlarını sırayla çalıştırmayın; `supabase db push`, migration tekrar çalıştırma veya `migration repair` işlemi yapmayın. Önce canlı şema, policy/RPC tanımları ve `supabase_migrations.schema_migrations` kayıtları salt okunur olarak karşılaştırılmalı; her migration için uygulanmış/uygulanmamış durumu kanıtlanmalı. Güvenli test ortamı ve açık onay olmadan canlı veritabanına DDL uygulanmayacak. AAL2 hassas SELECT düzeltmesi `20261207100000_require_aal2_for_sensitive_admin_reads.sql` şu an yalnızca PR dalındadır.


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

### MIGRATION REPLAY BLOCKED — migration envanteri (çalıştırma talimatı değildir)

Aşağıdaki dosyalar depodaki geçmiş geliştirme adımlarını açıklar. **Canlı CADIR-OUTLET projesinde bu dosyaları SQL Editor'de sırayla çalıştırmayın.** Canlı şema ile migration geçmişi arasında drift tespit edilmiştir; dosya adının migration geçmişinde görünmemesi, SQL'in canlıda uygulanmadığı anlamına gelmez.

| Migration | Kaynakta amaçlanan değişiklik |
| --- | --- |
| `20261206090000_shipment_rejected_dispositions.sql` | Onaylanmayan ürün tercih tablosu, müşteri tercih RPC'si ve RLS |
| `20261206092500_add_return_scope.sql` | İade kapsamı ve üç parametreli RPC |
| `20261206094000_require_payment_proof_for_paid_shipments.sql` | Ödeme kanıtı zorunluluğu trigger'ı |
| `20261206100000_allow_admin_payment_receipts.sql` | Yönetici dekont Storage policy'leri |
| `20261206102000_business_staff_permissions.sql` | Personel tablosu, yetki listesi, RLS ve RPC'ler |
| `20261206105000_staff_usernames_and_passwords.sql` | Personel kullanıcı adı ve yetki RPC güncellemesi |
| `20261206110000_staff_customer_name_only.sql` | Müşteri profili erişimini sınırlama ve ad-soyad RPC'si |
| `20261206111000_fix_staff_permission_update_rpc.sql` | Personel yetki güncelleme RPC düzeltmesi |
| `20261206112000_staff_without_mfa.sql` | Personel oturum modelini ve yönetici AAL2 ayrımını düzenleme |
| `20261206113000_staff_shipment_controls.sql` | Personel gönderi/ödeme kısıtları ve trigger |
| `20261206114000_hide_terminal_shipments_from_staff.sql` | Personelin tamamlanmış/iptal gönderileri görmesini engelleme |
| `20261206120000_delete_own_account.sql` | Müşterinin kendi hesabını silme RPC'si |
| `20261207100000_require_aal2_for_sensitive_admin_reads.sql` | Hassas yönetici SELECT policy'lerinde ve dekont Storage policy'lerinde AAL2 |\n| `20261207110000_enforce_admin_aal2_in_staff_permission_helper.sql` | Yönetici/personel yetki kontrolünde AAL2 ve personel MFA ayrımını kesinleştirme |

#### Güvenli uzlaştırma sırası

1. `supabase/audits/20261207_readonly_migration_reconciliation.sql` dosyasındaki salt okunur sorgularla migration geçmişini ve canlı nesneleri envanterleyin.
2. Her migration için tablo, kolon, constraint, index, trigger, policy, RPC tanımı ve yetki/grant durumunu kaynak SQL ile karşılaştırın.
3. Sonuçları `uygulandı ve eşdeğer`, `kısmen uygulandı`, `uygulanmadı` veya `kanıt yetersiz` olarak sınıflandırın.
4. Eksik migration geçmişi kaydını, yalnızca canlı nesnelerin migration sonucuyla birebir eşdeğer olduğu kanıtlandıktan sonra ayrı bir onayla ele alın. DDL'yi tekrar oynatmayın.
5. Eksik veya farklı nesneler için mevcut migration'ı yeniden çalıştırmak yerine, test edilmiş ileri yönlü düzeltme migration'ı hazırlayın.

Bu envanter dosyası yalnızca SELECT sorguları içerir; hiçbir şema/veri değişikliği, migration repair veya deploy yapmaz. Canlı DDL, migration repair, PR merge ve yayın için ayrıca açık onay gerekir. Supabase development branch oluşturulmayacaktır.

#### Auth parola güvenliği

Supabase güvenlik denetimi 7 Aralık 2026 tarihinde **Leaked Password Protection** ayarını kapalı bildirdi. Supabase dokümantasyonuna göre bu özellik Authentication > Providers > Email / Auth settings bölümündeki parola güvenliği ayarlarından yönetilir ve Pro plan veya üzerini gerektirir. Ayar şu an değiştirilmemiştir; proje planı ve oturum açma/kayıt etkisi doğrulanarak proje sahibi tarafından etkinleştirilmelidir. [Supabase parola güvenliği dokümantasyonu](https://supabase.com/docs/guides/auth/password-security).

Yasal metin taslakları `yasal-metinler.md` dosyasındadır; işletme bilgileri tamamlanıp yönetim paneline aktarılmalıdır.
