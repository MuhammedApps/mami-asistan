# Durum: ne test edildi, ne eksik

## Doğrulama (26 Aralık 2026, GitHub Actions)

| Kontrol | Sonuç |
|---|---|
| Çekirdek testleri (30) | **Geçti** |
| Arayüz testleri (9; 4 ekran genişliğinde taşma dahil) | **Geçti** |
| Statik analiz | Geçti (yalnızca bilgi notları) |
| APK derlemesi | **Derlendi** |
| Linux ve Arch paketi derlemesi | **Derlendi** |
| Gerçek telefonda / bilgisayarda deneme | **Yapılmadı** |
| Arayüzün gözle kontrolü | **Yapılmadı** |
| Gerçek Gemini, Vikipedi, DuckDuckGo istekleri | **Yapılmadı** (testlerde sahte sunucu) |

APK derlemesinde Android lint, `image_picker_android` üzerinde kendi hatasıyla
çöktüğü için sürüm derlemesinde lint denetimi kapalıdır.

"Testli" = çekirdek testiyle kanıtlı. "Denenmedi" = kod derleniyor,
ama cihazda hiç çalışmadı.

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
