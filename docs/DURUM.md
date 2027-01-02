# Durum: ne test edildi, ne eksik

## 1.26.0 (2027-01-02): Kameralar (dünya haritası)
- Yeni "Kameralar" bölümü: dünya haritasında (OpenStreetMap), aranan şehir/ilçenin Windy.com'da kayıtlı, kamera sahibinin kendi paylaştığı halka açık kameraları. Sohbette "Esenyurt kameralarını göster" de aynı şekilde çalışır, bulunan kameraları bağlantı olarak ekler.
- Kasıtlı olarak YAPILMADI: rastgele/izinsiz IP kameralarını tarayan bir "mahalledeki her kamera" özelliği. Bu, kamera sahiplerinin haberi olmadan ev/sokak gözetlemeye yarayabileceği için eklenmedi; bunun yerine kamera sahibinin bilerek yayınladığı, Windy.com'a kayıtlı kameralar kullanılıyor.
- Gerekli: Ayarlar > Kameralar'dan ücretsiz bir Windy Webcams API anahtarı (api.windy.com/webcams). Anahtar yalnızca cihazda güvenli kasada tutulur.
- Sınır: bazı küçük mahallelerde Windy'de kayıtlı kamera olmayabilir; yer adı bulma (Open-Meteo) her mahalleyi tanımayabilir. Gerçek cihazda henüz denenmedi.

## 1.25.0 (2027-01-02): eksiklerin tamamlanması
- Proje Merkezi, e-posta taslağı (gönderme yok), ana ekranda arama (Ctrl+K), bildirim, hava, profil, Proje/Brain Map kartları, Komut Çalıştır.
- Kod Atölyesi: kullanıcının GitHub anahtarıyla yeni `mami/` dalı ve PR; PR test sonuçları.
- Günlük otomasyon: uygulama kapalıyken bildirim (Linux'ta systemd); 2 saat içinde açılırsa çalışır. Arka planda kendiliğinden çalıştırmaz.
- Brain Map: istenirse Gemini vektörleriyle anlam bağları (oturum boyunca).
- İçerik Stüdyosu: 100 MB'a kadar. Görev Merkezi araştırma görevleri kaynak özeti alır. Araçla okunan notlar da Kalkan'dan geçer.

## 1.24.0 (2027-01-02)
- Görev Merkezi: en çok 4 alt görev, sırayla, istek sayacı ve iptal. Alt görevlerin internet/dosya erişimi yok; yalnız Gemini.
- Ekran Koçu: görüntü + numaralı adımlar ve yaklaşık işaretler; tıklamaz; görüntü diske kaydedilmez.
- Kod Atölyesi: herkese açık depoyu okur, CI durumunu gösterir, tek dosya için fark önerir. Commit/push/PR ve test çalıştırma YOK.
- İçerik Stüdyosu: ses/video → SRT/VTT, başlık, açıklama, bölümler (en çok 14 MB). Video kurgusu yok.

## 1.23.0 (2027-01-02)
- Otomasyon (saat / açılış / elle, hafta içi koşulu) ve Yetenekler (kendi cümlenle adım listesi). Deneme + onay olmadan etkinleşmez; değişince onay düşer; etkili adımlar her çalışmada sorar; geçmiş, durdurma, eklenen kayıtları geri alma.
- Sınır: yalnız uygulama açıkken çalışır; saatten 10 dk geçmişse o gün atlanır; kod çalıştıran eklenti yoktur.

## 1.22.0 (2027-01-02)
- Gizlilik Kalkanı: hassas bilgi/dosya gönderiminden önce onay, gizleme, içeriksiz işlem geçmişi. Sınır: ses kaydı ve araçla okunan notlar taranmaz; adres yalnız "mahalle/sokak … no" biçiminde tanınır.
- Brain Map: kelime eşleşmeli grafik (anlamsal değil); bağ kaldırma/ekleme, gizleme, kaynağa gitme.
- Derin Araştırma: sayfaları açıp okur, kaynakçayı uygulama yazar. DuckDuckGo otomatik aramayı engellerse yalnız Vikipedi kaynakları kalır. Gerçek internetle henüz denenmedi.

## 1.21.0: yeni ana sayfa ve robot küre

- Onaylanan tasarıma göre Ana Sayfa, mobil alt gezinme ve robot yüzlü küre.
- Sistem durumu gerçek değerlerdir; Android CPU ve sıcaklık vermediği için gösterilmez.
- Ses seçimi (otomatik, erkek, kadın, cihaz) tema değişince korunur.
- Gerçek cihazda denenmedi.

## 1.20.0: yankı koruması, renkler, kadın sesi

- MAMI konuşurken ve hemen ardından mikrofon açılmaz; kendi cümlesine benzeyen duyum atılır.
- Ayarlar > Görünüm > Renk: mavi, kırmızı, siyah, pembe (koyu ve açık temada).
- Pembede kadın sesi: Supertonic 3 (Open RAIL-M lisansı), Ayarlar'dan yaklaşık 145 MB indirilir.
- Portre artık uygulamayla gelmez.
- Gerçek cihazda denenmedi.

## 1.19.0: güçlü çevrim dışı dinleme ve konumdan şehir

- Ayarlar > Sesli ayarlar > **Modeli indir** (yaklaşık 380 MB, bir kez). Sonrası internetsiz.
- Yapay Türkçe sesle 40 kısa komutta birebir doğru: temiz seste 18, komut düzeltmesiyle 23;
  gürültülü ve yankılı seste 12, düzeltmeyle 18. Uzun cümleler daha iyi anlaşılır.
  Gerçek insan sesiyle ve gerçek cihazda henüz ölçülmedi.
- "Hey MAMI" uyandırması hâlâ küçük Vosk modeliyle yapılır.
- Şehir: telefonda yaklaşık konum izniyle; bilgisayarda GPS olmadığından internet adresinden tahmin.

## Doğrulama (29 Aralık 2026, sürüm 1.18.0)

| Kontrol | Sonuç |
|---|---|
| Çekirdek testleri | **Geçti** |
| Statik analiz | Hata yok (yalnızca bilgi notları) |
| Arayüz testleri, APK, Linux ve Arch derlemesi | GitHub Actions'ta |
| Gerçek telefonda / bilgisayarda deneme | **Yapılmadı** |
| Arayüzün gözle kontrolü | **Yapılmadı** |
| Gerçek Gemini, Vikipedi, DuckDuckGo istekleri | **Yapılmadı** (testlerde sahte sunucu) |

APK derlemesinde Android lint, `image_picker_android` üzerinde kendi hatasıyla
çöktüğü için sürüm derlemesinde lint denetimi kapalıdır.

Ses: Android cihaz seslerinin cinsiyet bilgisi yoktur; erkek tonu ses
perdesi düşürülerek elde edilir, Ayarlar'dan başka ses seçilebilir.

"Testli" = çekirdek testiyle kanıtlı. "Denenmedi" = kod derleniyor,
ama cihazda hiç çalışmadı.

| Özellik | Android | Linux | Durum |
|---|---|---|---|
| Yazılı sohbet, geçmiş, durdurma | ✔ | ✔ | Mantık testli, arayüz denenmedi |
| Hafıza, notlar, görevler | ✔ | ✔ | Mantık testli |
| Çevrimdışı komutlar, hesap | ✔ | ✔ | Testli |
| Kota / anahtar uyarıları | ✔ | ✔ | Testli (sahte sunucu) |
| Anahtarın güvenli saklanması | Keystore | libsecret | Denenmedi |
| Sesli giriş | Kendi motoru (Vosk) veya Google | Kendi motoru (Vosk) veya Gemini | Cihazda denenmedi |
| Türkçe sesli yanıt | Kendi sesi (Piper) | Kendi sesi (Piper) | Ses üretimi derlemede sınanır; cihazda dinlenmedi |
| Araştırma | ✔ | ✔ | Mantık testli (sahte sunucu) |
| PDF / DOCX / metin analizi | ✔ | ✔ | DOCX çıkarımı testli; PDF denenmedi |
| Canlı kamera | Tam ekran | Küçük kare pencere (ffmpeg) | Kare ayırma testli, kamera denenmedi |
| El hareketi efektleri | Yok | Küçük kare pencere | Yapay el noktaları ve örnek videoyla denendi, gerçek kamerayla denenmedi |
| Sanal kitaplık (özet, not, öneri) | Yok | Küçük kare pencere | Arayüz testli; özet ve öneri API anahtarı ister |
| Röntgen efekti (eğlence) | Yok | Küçük kare pencere | Örnek videoyla denendi, gerçek kamerayla denenmedi |
| Uyandırma sözcüğü | Vosk, çevrimdışı | Vosk, uygulama açıkken | Sözcük süzme testli, mikrofon denenmedi |
| Telefon kamerasını bilgisayarda izleme | gönderir | gösterir | Kare aktarımı testli, kamera denenmedi |
| Telefondan sesli komut | gönderir | yürütür | Eşleştirme ve özel komut testli |
| Ortak API anahtarı | ✔ | ✔ | Testli |
| Ortak sohbet geçmişi | ✔ | ✔ | Testli (tek makinede) |
| Geçmişin şifreli saklanması (AES-256-GCM) | Keystore | libsecret | Şifreleme testli, kasa denenmedi |
| Açık / koyu tema | ✔ | ✔ | Arayüz testi; gözle kontrol edilmedi |
| İzin ekranı | Sistem izinleri | Uygulama içi anahtarlar | Denenmedi |
| Ekran görüntüsü analizi | Galeriden seçilir | Araçla alınır | Denenmedi |
| Hatırlatıcılar | Sistem bildirimi | Yalnızca uygulama açıkken | Mantık testli, bildirim denenmedi |
| Cihaz işlemleri (sohbetten) | uygulama, URL, ses, ayarlar, alarm, fener, pano | uygulama, URL, ses, ayarlar, pano | Onay akışı testli, işlemler denenmedi |

## Cihaz eşleştirme (telefon ↔ Linux)

QR kodla eşleşir. Görev, hatırlatıcı, not ve hafıza eşitlenir; metin ve dosya
gönderilir; telefondan bilgisayarda onaylı işlem istenebilir. Bağlantı ve
eşitleme mantığı tek bilgisayar üzerinde testli; **iki gerçek cihazla henüz
denenmedi**. Yalnızca aynı yerel ağda ve iki uygulama da açıkken çalışır.
API anahtarı ve sohbet geçmişi eşitlenir; silinen sohbet iki tarafta da silinir.
Sohbete eklenen dosyaların kendisi aktarılmaz, yalnızca adı görünür.
Bilgisayarın IP adresi değişirse telefon aynı ağda onu arayıp bulur. Connect uygulamasıyla uyumlu değildir.

## Yanıt hızı

Varsayılan model Gemini 3.5 Flash-Lite'tır (en az düşünme). Yanıtlar istenmedikçe kısadır. Yanıt cümle cümle
okunur. Sunucu yoğunsa (5xx) başka ücretsiz modelle kendiliğinden yeniden
denenir. Saat, tarih, görev, selamlaşma gibi komutlar internetsiz ve anında
yanıtlanır; Gemini yanıtının süresi internete ve Google'ın yoğunluğuna bağlıdır.

## Bilinen sınırlar

- "İnternet araştırması" Vikipedi, DuckDuckGo anlık yanıtları ve güncel
  sorularda Google Haberler **başlıklarıdır**; genel web araması değildir,
  haber metinleri okunmaz, hava durumu gibi anlık veriler gelmeyebilir.
  Bilgi sorularında sorunuz bu servislere gönderilir (Ayarlar'dan kapatılır).
- Kendi motoru kapatılırsa sesli giriş internet isteyebilir.
- İnternetsiz çalışanlar: komutlar, görevler, notlar, hafıza, hatırlatıcılar,
  geçmiş, yüklü sesle okuma. Serbest sohbet ve dosya analizi internet ister.
- Küre dinlerken gerçek ses düzeyiyle hareket eder; konuşurken Android'de
  kelime ritmiyle, Linux'ta benzetimle hareket eder.
- Cihaz kontrolünde dosya taşıma/silme yoktur.
- Kapalı uygulamanın "Hey MAMI" ile açılması, güçlü dinleme ve pencerenin öne
  gelmesi gerçek cihazda denenmedi; bazı telefonların pil tasarrufu dinlemeyi
  durdurabilir. Kilit ekranında uygulama açılmaz.
- Güçlü yanıt modelinin ücretsiz kotası azdır; dolunca hafif model yanıtlar.
- Konuşurken "dur" duyulması hoparlör sesine bağlıdır; yüksek seste
  duyulmayabilir. Gerçek cihazda denenmedi.
- Güvenli kasa yoksa (bazı Linux kurulumları) bilgiler ve görevler şifresiz
  kalır (eklenen dosyalar da).
- Bildirim okuma, telefonda dosya açma ve sabah özeti gerçek cihazda denenmedi.
  Android bazı bildirimlerin (ör. tek kullanımlık kodlar) içeriğini gizler.
- Sabah özeti için uygulama açık veya arka planda olmalıdır.
- Hava durumu Open-Meteo'dan alınır; şehir adı gönderilir.
- "Onaysız yap" açıkken yanlış duyulan bir komut da hemen uygulanır.
- Telefon işleri (arama, SMS, WhatsApp, müzik, yol tarifi, takvim,
  zamanlayıcı) ve bilgisayarda dosya açma gerçek cihazda denenmedi.
- Arama ve mesaj yalnızca hazırlanır; arama/gönder tuşuna siz basarsınız.
- Dosya açma yalnızca bilgisayarda çalışır ve yalnızca dosya adına bakar.
- Cümleler belirli kalıplarla tanınır; başka söylenişler modele gider.
- Referanstaki tema rengi seçeneği yoktur; koyu ve açık tema vardır.
- Yanıtlarda Markdown biçimlendirmesi çizilmez.
- Sohbet geçmişi şifrelidir; görevler, notlar, hafıza ve dosyalar değildir.
  Linux'ta güvenli kasa yoksa geçmiş diske kaydedilmez.
- Kendi dinleme motoru küçük bir çevrimdışı modeldir; serbest konuşmada Google
  veya Gemini'den daha çok hata yapar (Ayarlar'dan değiştirilebilir).
- Kendi sesi Piper "fahrettin" erkek sesidir (kaynak listelerde CC0 olarak
  geçer; resmî model kartı doğrulanamadı). Konuşma hızı ayarlanır, tonu sabittir.
- APK yalnızca 64 bit ARM telefonlar içindir.
- Canlı yayın saniyede en çok 10 kare, ses yoktur.
- Küçük Türkçe model her sözcüğü iyi tanımaz; yanlış veya kaçan algılama olabilir.
- Telefonda uygulama açık veya arka planda olmalıdır. Son kullanılanlardan
  kapatılırsa ya da telefon yeniden başlarsa uygulamayı bir kez açın.
- MAMI arkadayken ekran açan işler (arama, harita, takvim vb.) için Ayarlar'dan
  "Diğer uygulamaların üzerinde göster" izni gerekir. Uygulama/adres açma onayı
  arkadayken gösterilemez; bilgisayara gönderilen komutlar çalışır.
- Bilgisayarın yanıtı telefona birkaç saniye gecikmeyle gelir.
- Linux'ta yalnızca ilk kamera (`/dev/video0`) kullanılır.
- Bazı üreticilerin pil tasarrufu ayarları Android bildirimini geciktirebilir.
- Android ekran görüntüsünde canlı ekran yakalama yoktur.
- Flutter 3.50 `material.dart` içe aktarımını kullanımdan kaldırılmış sayıyor;
  şimdilik çalışır, ileride `material_ui` paketine geçilmeli.
