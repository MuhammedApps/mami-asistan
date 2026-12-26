# Durum: ne test edildi, ne eksik

## Doğrulama (26 Aralık 2026)

| Kontrol | Sonuç |
|---|---|
| Çekirdek testleri (`packages/mami_core`, 30 test) | **Çalıştırıldı, 30/30 geçti** (Dart 3.14.5) |
| Flutter uygulaması ve testlerinin statik analizi | **Hata yok** (yalnızca `material.dart` kullanımdan kaldırma bilgileri) |
| Flutter arayüz testleri (`test/`) | Yazıldı, **henüz çalıştırılmadı** |
| APK derlemesi | **Yapılmadı** |
| Linux / Arch paketi derlemesi | **Yapılmadı** |
| Gerçek cihazda deneme, görsel kontrol | **Yapılmadı** |
| Gerçek Gemini, Vikipedi, DuckDuckGo istekleri | **Yapılmadı** (testlerde sahte sunucu) |

Neden: geliştirme ortamı Flutter motoru, Android SDK, Maven ve Gemini
sunucularına erişemiyordu. Analiz, GitHub'daki paket kaynaklarıyla yapıldı;
yayımlanmış sürümlerle küçük farklar ilk derlemede ortaya çıkabilir.

"Testli" = çekirdek testiyle kanıtlı. "Denenmedi" = kod yazılı ve analizden
geçti, ama cihazda hiç çalışmadı.

| Özellik | Android | Linux | Durum |
|---|---|---|---|
| Yazılı sohbet, geçmiş, durdurma | ✔ | ✔ | Mantık testli, arayüz denenmedi |
| Hafıza, notlar, görevler | ✔ | ✔ | Mantık testli |
| Çevrimdışı komutlar, hesap | ✔ | ✔ | Testli |
| Kota / anahtar uyarıları | ✔ | ✔ | Testli (sahte sunucu) |
| Anahtarın güvenli saklanması | Keystore | libsecret | Denenmedi |
| Sesli giriş | Sistem tanıyıcı | arecord + Gemini | Denenmedi |
| Türkçe sesli yanıt | Sistem TTS | espeak-ng | Denenmedi |
| Araştırma | ✔ | ✔ | Mantık testli (sahte sunucu) |
| PDF / DOCX / metin analizi | ✔ | ✔ | DOCX çıkarımı testli; PDF denenmedi |
| Kamera | Sistem kamerası | ffmpeg | Denenmedi |
| Ekran görüntüsü analizi | Galeriden seçilir | Araçla alınır | Denenmedi |
| Hatırlatıcılar | Sistem bildirimi | Yalnızca uygulama açıkken | Mantık testli, bildirim denenmedi |
| Cihaz işlemleri (onaylı) | uygulama, URL, ses, ayarlar, alarm, fener, pano | uygulama, URL, ses, ayarlar, pano | Onay akışı testli, işlemler denenmedi |

## Bilinen sınırlar

- "İnternet araştırması" yalnızca Vikipedi ve DuckDuckGo anlık yanıtlarıdır;
  genel web araması değildir.
- Linux'ta sesli giriş internet ve API anahtarı ister. Android tanıyıcısı da
  cihaza göre internet kullanabilir.
- İnternetsiz çalışanlar: komutlar, görevler, notlar, hafıza, hatırlatıcılar,
  geçmiş, yüklü sesle okuma. Serbest sohbet ve dosya analizi internet ister.
- Küre dinlerken gerçek ses düzeyiyle hareket eder; konuşurken Android'de
  kelime ritmiyle, Linux'ta benzetimle hareket eder.
- Cihaz kontrolünde dosya taşıma/silme yoktur.
- Referanstaki tema rengi ve "MAMI Sesi" seçenekleri yoktur (sahte ayar
  konmadı). Yalnızca koyu tema ve sistem sesleri vardır.
- Yanıtlarda Markdown biçimlendirmesi çizilmez.
- Sohbet ve dosyalar cihazda şifrelenmeden tutulur.
- "Hey MAMI" gibi uyandırma sözcüğü ve arka planda dinleme yoktur.
- Bazı üreticilerin pil tasarrufu ayarları Android bildirimini geciktirebilir.
- Android ekran görüntüsünde canlı ekran yakalama yoktur.
- Flutter 3.50 `material.dart` içe aktarımını kullanımdan kaldırılmış sayıyor;
  şimdilik çalışır, ileride `material_ui` paketine geçilmeli.
