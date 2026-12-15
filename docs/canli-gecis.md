# ÇADIR-OUTLET kontrollü canlı geçiş ve geri dönüş

Bu belge bir operatör prosedürüdür. QA dalındaki iş akışları üretim bağlantısı kurmaz, Edge Function dağıtmaz veya mağazaya paket yüklemez.

## Geçişten önce

1. GitHub’da onaylanacak commit’i ve mevcut canlı web commit’ini kaydedin. Veritabanının ve özel Storage bucket’larının geri yüklenebilir yedeğini hazırlayın. Auth yönlendirme listesi, SMTP/e-posta şablonları ve fotoğraf temizleme zamanlayıcı ayarlarını ayrı envantere alın. Edge Function’ların canlı sürümünü ve gateway JWT doğrulama ayarını desteklenen yönetim kanalıyla yedekleyin. Gizli değerleri Git’e veya iş günlüğüne koymayın.
2. QA ve canlı yapılandırmalarını ayrı tutun. Özel finans bildirimleri, satır verisi içermeyen \`cadir:finance\` bildirimleridir. Yetkili AAL2 yönetici bildirimi aldıktan sonra geçerli veriyi REST’ten okur. Var olan bir PostgREST ön istek işlevi veya farklı migration geçmişi varsa geçiş paketi durur ve yeni inceleme gerekir.
3. Oturum gerektirmeyen `/hesap-silme.html` sayfasını doğrulayın. Bir alt dizinde yayın yapılıyorsa bağlantıya o dizini de ekleyin. Tam yetkili yönetici AAL2 doğrulamasından sonra **Marka ve içerik → İletişim e-postası** alanında onaylanan adresi kaydeder. Sayfa güncel adresi veritabanından okuduğu için daha sonraki adres değişiklikleri derleme gerektirmez.
4. Apple ve Google başvurusundan önce giriş yapamayan ve otomatik silmesi engellenen birer sentetik müşteri için talebin gerçekten alındığını ve tamamlanabildiğini doğrulayın. Kişiyi kayıtlı e-posta veya mevcut güvenli doğrulama kanalı üzerinden doğrulayın. Parola, doğrulama kodu, IBAN fotoğrafı veya dekont istemeyin. Engelleyici kayıtların hangilerinin silinebileceğini ve hangilerinin saklanması gerektiğini işletmenin onaylı saklama kurallarına göre inceleyin. Saklama gerekmeyen ilişkileri ve dosyaları yetkili yönetim sürecinde kaldırın. Saklanacak kayıtları ve gerekçelerini belgeleyip kullanıcıya sonucu iletin. Test kaydı üzerinde Auth ve Storage sonucunu doğrulayın.
5. Yetkili QA projesinde Auth SMTP sağlayıcısını, gönderen adresini ve sağlayıcı günlüklerine erişimi doğrulayın. QA web kökünü Auth yönlendirme izin listesine ekleyin. Onaylanan alıcı adresiyle yalnızca QA’da test hesabı oluşturun. Gönderim onaylandığında QA web uygulamasında **Şifremi unuttum** işlemini bir kez başlatın. UTC saati, sağlayıcı mesaj kimliği, posta kutusuna teslim ve bağlantının QA parola yenileme ekranını açtığı kaydedilir. Bağlantının tamamını, token’ı, parolayı veya SMTP sırlarını rapora eklemeyin.

[Google Play hesap silme](https://support.google.com/googleplay/android-developer/answer/13327111) · [Apple hesap silme](https://developer.apple.com/support/offering-account-deletion-in-your-app/) · [Supabase özel SMTP](https://supabase.com/docs/guides/auth/auth-smtp)

## Onaylı uygulama sırası

1. CI’daki \`cadir-production-review-sql\` paketini indirin veya aynı commit’ten üretin.

   ```bash
   python3 supabase/release/package.py review
   ```

2. Yalnızca \`upgrade.sql\` dosyasını onaylı veritabanı bağlantısında, \`psql -X -v ON_ERROR_STOP=1\` ile uygulayın. Paket tek transaction kullanır. Ön kontrol tam 114 migration kimliğinin parmak izini, mevcut PostgREST ayarını ve Realtime işlevlerinin varlığını doğrular. Paket etkin oturum ve ödeme denetimini, özel Realtime bildirimlerini ve iletişim alanlarını etkin AAL2 oturumlu tam yöneticiyle sınırlayan migration’ı sırasıyla uygular. Başarılı uygulamada migration sayısı 117 olur. Boş ortam bootstrap dosyası uygulama tablosu veya migration geçmişi bulunan veritabanında başlamadan hata verir. Üretim için tüm migration dizinine \`db push\` çalıştırmayın.
3. Veritabanı testi geçerse, önce \`admin-create-staff\` ve \`photo-cleanup\` kodunu onaylı fonksiyon sürümlerine dağıtın. İki önizleme işlevinin kaynakları da arşivlenip test edildi. Bunları değiştirmek ayrı operatör kararıdır. Personel işlevi oturum ve AAL2 yetkisini kendi içinde doğrular. Temizleme işlevi POST ve mevcut \`CLEANUP_SECRET\` değerini gerektirir. Bu sırrın canlı değerini ve cron isteğini birbirinden ayırmayın. Bu süreç mevcut zamanlayıcıyı veya Vault sırlarını değiştirmez.
4. Sentetik AAL1/AAL2 ve müşteri kontrolleri geçtikten sonra web paketini dağıtın. Mağaza paketlerini ayrıca inceleyip onaylayın. Yayın sonrası Auth, Storage, Edge Function ve Realtime hatalarını ve destek kanalına ulaşılabildiğini izleyin.

## Geri dönüş

1. Kullanıcılara önce son doğrulanmış web paketini geri verin. Sürümlü statik dosyalar ile servis çalışanı aynı paketten gelmelidir.
2. Değiştirilen Edge Function’ları geçişten önce kaydedilen canlı sürümlerine ve gateway ayarlarına geri alın. Temizleme görevi çalışıyor ise araya yarım dağıtım sokmayın. Cron ve Vault değerlerini eski fonksiyonla uyumlu tutun.
3. Veritabanı geri dönüşü gerekiyorsa, yalnızca onaylı \`rollback.sql\` dosyasını aynı \`ON_ERROR_STOP\` ayarıyla çalıştırın. Üç yeni migration kaydını, destek iletişimi yetki kontrolünü ve Realtime nesnelerini kaldırır, eski ödeme denetimi işlevini ve gözlemlenen eski PostgREST durumunu geri getirir. Uygulama satırlarını silmez. Bu geri dönüş, eski oturum davranışını da geri getirdiğinden güvenlik etkisini değerlendirin. Ön koşul değiştiyse geçişi durdurun.
4. Paket geri dönüşü için eski davranışın kaynak commit’inden mağazanın kabul edeceği daha yüksek derleme numarasıyla imzalı yapı üretin. QA APK’sını veya imzasız iOS cihaz çıktısını mağazaya yüklemeyin.

## Fiziksel cihaz paketleri

QA iş akışları \`CADIR_QA_SUPABASE_URL\` ve \`CADIR_QA_SUPABASE_PUBLISHABLE_KEY\` depo değişkenlerini kullanabilir. İkisini de yalnızca izole staging için tanımlayın. Değerler bulunmazsa paket çevrimdışı QA adresiyle üretilir. Bilinen Production adresi QA paketinde reddedilir.

- Android debug APK fiziksel cihaza kurulabilir. Çevrimdışı yapı için gerçek hesap, fotoğraf yükleme ve rol akışları staging bağlantısı gerektirir.
- iOS simülatör ve imzasız cihaz çıktıları ayrı arşivlerdir. Fiziksel iPhone için onaylı imzalama sertifikası, ekip ve cihazı kapsayan Ad Hoc profil gerekir. iOS iş akışını elle başlatırken Ad Hoc profil için \`release-testing\`, mağaza dağıtım profili için \`app-store-connect\` seçin. İş akışı paket üretir ve TestFlight’a yükleme yapmaz.

## Açık Advisor bulguları

Production’daki \`pg_net\` genişletmesi \`public\` şemasında ve katalogda taşınabilir olarak işaretli değil. Fotoğraf temizleme zamanlayıcısı çalıştığı için bu geçişte genişletme kaldırılmaz veya yeniden kurulmaz. Ayrı bakım gerekirse yönetilen desteklenen bir genişletme geçişiyle ve zamanlayıcı/Vault doğrulamasıyla ele alınır. Sızmış parola koruması barındırılan Auth proje ayarıdır. Kullanılabilirliğini ve plan etkisini proje sahibi doğrular. Bu paket Auth ayarını değiştirmez.
