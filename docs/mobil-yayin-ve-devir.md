# Mobil derleme ve kaynak kod devri

## Temiz derleme

Node.js 24 ve `npm ci` kullanın. Android ve iOS projeleri Capacitor şablonundan üretilir. Uygulama kimliği `com.cadiroutlet.app`. Mağaza hesaplarındaki uygulama kimliğini ve daha önce yüklenmiş sürümlerin derleme numaralarını paketlemeden önce kontrol edin. Üretilen projelerdeki varsayılan derleme numarası 1.

Android için JDK 21, Android SDK Platform 36 ve Build Tools 35.0.0 ve 36.0.0 gerekir. Gradle eklentisi 35.0.0 sürümünü de ister.

```bash
npm ci
npm test
npm run android:prepare
npx cap add android
node scripts/configure-android-camera-permission.mjs
node scripts/configure-android-deeplinks.mjs
node scripts/configure-android-assets.mjs
npx cap sync android
cd android
./gradlew assembleDebug bundleRelease
```

APK yolu `android/app/build/outputs/apk/debug/app-debug.apk`. İmzasız AAB yolu `android/app/build/outputs/bundle/release/app-release.aab`. Play Console’a müşterinin yükleme anahtarıyla imzalanmış AAB yüklenir.

macOS üzerinde iOS 26 SDK içeren Xcode ile derleyin.

```bash
npm ci
npm run ios:prepare
npx cap add ios
node scripts/configure-ios.mjs
npx cap sync ios
xcodebuild -project ios/App/App.xcodeproj -scheme App -configuration Debug \
  -sdk iphonesimulator -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
xcodebuild -project ios/App/App.xcodeproj -scheme App -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
```

Simülatör yolu `build/Build/Products/Debug-iphonesimulator/App.app`. TestFlight için Apple Developer ekibi, App Store dağıtım sertifikası ve ilgili provisioning profili gerekir. İmzalı archive ve IPA dışa aktarma `.github/workflows/ios-build.yml` içindeki isteğe bağlı işte tanımlı. App Store Connect erişimi ayrıca gerekir. Uygulama içi fotoğraf ve barkod için kamera açıklaması ve seçilen fotoğraflar için kitaplık açıklaması üretilir. Xcode Organizer’da son paketin privacy raporunu ve SDK manifestlerini kontrol edin.

## Mağaza beyanlarının hazırlanması

Aşağıdaki envanteri imzalanacak yapının ve Supabase projesinin gerçek davranışıyla eşleştirip Google Play Data Safety ve Apple App Privacy formlarına aktarın. Şirket kimliği, işletme adresi, destek kanalı, veri saklama süreleri ve hukuki dayanaklar işletme tarafından doldurulur. Uygulamadaki üyelik, gizlilik ve gönderim metinlerini mağazaya başvurmadan önce yayımlayın. [Google Play Data Safety](https://support.google.com/googleplay/android-developer/answer/10787469) · [Apple App Privacy](https://developer.apple.com/app-store/app-privacy-details/)

| Veri | Kaynaktaki kullanım |
| --- | --- |
| Ad, e-posta, telefon ve gönderi adresi | Hesap, operasyon, destek ve gönderi |
| Hesap ve gönderi kimlikleri | Kimlik doğrulama, gönderi durumu ve işlem kaydı |
| IBAN ve ödeme alıcısı bilgileri | Kıyafet alım bedelini ödeme |
| Kıyafet fotoğrafı, dekont ve bildirim eki | Gönderi incelemesi, ödeme kanıtı ve destek |
| Kullanıcı isteği ve bildirim mesajı | Müşteri desteği |
| Supabase altyapısı log ve kimlik doğrulama verileri | Son beyan için proje ayarları ve saklama süreleri işletme tarafından doğrulanır |

Play Console için uygulama dışında çalışan, uygulamayı ve işletmeyi tanımlayan doğrudan hesap silme talep bağlantısını doğrulayın. Sitedeki talebin işletme tarafından alındığını ve kayıtlı adres, finans, arşiv veya Storage nedeniyle otomatik silme durduğunda takip edilebildiğini test edin. Uygulama içindeki **Hesabımı sil** akışıyla tutarlı saklama ve silme açıklaması yayımlayın. [Google Play hesap silme](https://support.google.com/googleplay/android-developer/answer/13327111) · [Apple hesap silme](https://developer.apple.com/support/offering-account-deletion-in-your-app/)

Başvuru gününde Play hedef API, 16 KB sayfa boyutu ve cihaz gerekliliklerini, App Store SDK/Xcode koşullarını ve mağaza ekran görüntülerini doğrulayın. Apple inceleme hesabını sentetik kayıtlarla hazırlayın. iPhone, iPad ve Android’de mevcut marka varlıklarının kesilmediğini ve açılış ekranını kontrol edin. [Google Play hedef API](https://support.google.com/googleplay/android-developer/answer/11926878) · [Android 16 KB](https://developer.android.com/guide/practices/page-sizes) · [Apple güncel gereklilikleri](https://developer.apple.com/news/upcoming-requirements/)

## Devir, yedekleme ve geri dönüş

1. Müşterinin kontrol edeceği GitHub, Supabase, web alanı, e-posta gönderimi ve mağaza hesaplarını belirleyin. GitHub kaynağı, Supabase Auth yönlendirme listesi ve e-posta şablonları, Storage ve RLS, Edge Function ortam değişkenleri, fotoğraf saklama zamanlaması, dağıtım ve mağaza imzalama haklarını envantere alın.
2. Yetkili proje sahibi veritabanı şemasının, gerekli verinin ve rollerin yedeğini erişim kontrollü depoya alır. Storage nesnelerini ayrıca kopyalayın. SQL yedeği dosya içeriklerini taşımaz. Auth, MFA, saklama işi, API ayarları, Edge Function ve proje anahtarları için proje taşıma talimatını ayrıca doğrulayın. Müşteri verileri veya anahtarları Git’e eklenmez.
3. Tam şema ve migration geçmişini ayrı staging projesinde doğrulayın. `supabase/schema_baseline.sql` bir envanterdir ve tüm FK/identity ayrıntılarını kapsamayabilir. `supabase/staging/prod_policies.sql` kaynak geçmişiyle canlı ortam arasındaki farkları belgeleyen referanstır. Bu iki dosyayla oluşturulan şema devir yedeği sayılmaz. Sentetik kullanıcılarla MFA, hesap silme, fotoğraf/dekont erişimi ve geri yükleme testi yapılır. [Supabase yedekleme](https://supabase.com/docs/guides/platform/backups) · [Supabase Storage taşıma](https://supabase.com/docs/guides/platform/migrating-within-supabase)
4. Web geri dönüşünde son doğrulanmış commit’ten `www/` çıktısını tekrar üretip önceki onaylı yapıyı kullanın. Veritabanı değişikliğinde yeni verileri korumak için staging’de doğrulanmış ileri düzeltmeyi değerlendirin. Tam geri yükleme için hedef zaman, kaybedilebilecek yazmalar ve Storage eşleşmesi işletme tarafından onaylanır. Mağazada önceki davranışa dönmek için ilgili kaynak yeniden paketlenir ve mağazadaki son derlemeden yüksek numarayla gönderilir.
5. Yetki aktarımından sonra imza dosyalarını ve sunucu sırlarını güvenli kanaldan teslim edin. Müşterinin temiz bir checkout’tan imzalı paket alabildiğini ve yedeği izole ortama geri yükleyebildiğini doğrulayın.
