# Kurulum Rehberi

## 1. APK ve Linux paketini GitHub'da derletme (en kolay yol)

1. GitHub'da boş bir depo açın (ör. `mami-asistan`).
2. Projeyi yükleyin:
   ```bash
   cd mami_asistan
   git init && git add . && git commit -m "MAMI Asistan"
   git branch -M main
   git remote add origin https://github.com/KULLANICI/mami-asistan.git
   git push -u origin main
   ```
   `.github` klasörünün de yüklendiğinden emin olun (gizli klasördür).
3. Deponun **Actions** sekmesinde "Test et ve derle" çalışır.
4. İş bitince sayfanın altındaki **Artifacts** bölümünden indirin:
   `mami-asistan-apk`, `mami-asistan-linux`, `mami-asistan-arch`,
   `ekran-goruntuleri`.

Bir adım kırmızı olursa günlüğü paylaşın.

## 2. Kendi bilgisayarınızda derleme

Flutter 3.50.4 gerekir (https://docs.flutter.dev/install).

```bash
flutter pub get
(cd packages/mami_core && dart pub get && dart test)
flutter test
# Dinleme modeli ve MAMI sesi (yoksa uygulama sistem sesine döner, dinleme çalışmaz):
tools/fetch_models.sh android/app/src/main/assets
flutter build apk --release      # Android SDK ve JDK 17 gerekir
flutter build linux --release
```

Arch derleme bağımlılıkları:
```bash
sudo pacman -S --needed base-devel clang cmake ninja pkgconf gtk3 libsecret jsoncpp
```

### İmza (isteğe bağlı, Connect ile aynı yöntem)
Depo ayarlarında `SIGNING_KEYSTORE_BASE64` ve `SIGNING_PASSWORD` gizli
değişkenlerini tanımlarsanız APK bu anahtarla imzalanır (anahtar takma adı
`connect`). GitHub gizli değişkenleri depoya özeldir; Connect'tekileri yeni
depoya ayrıca eklemeniz gerekir. Tanımlamazsanız debug anahtarı kullanılır.

## 3. Android'e kurulum (Android 15+)

APK'yı telefona kopyalayıp açın; "bilinmeyen kaynak" iznini onaylayın.

- Sesli sohbet için cihazda bir konuşma tanıma hizmeti (ör. Google) gerekir.
- Sesli yanıt için: Ayarlar > Metin okuma > Türkçe ses verisini indirin.
- APK, derleyen makinenin debug anahtarıyla imzalanır. GitHub her derlemede
  yeni anahtar üretebilir; güncellerken eski sürümü kaldırmanız gerekebilir
  (**veriler silinir**). Kalıcı çözüm için kendi keystore'unuzu tanımlayın:
  https://docs.flutter.dev/deployment/android#sign-the-app

## 4. Linux'a kurulum

### Arch Linux
```bash
sudo pacman -U mami-asistan-1.19.0-1-x86_64.pkg.tar.zst
sudo pacman -S --needed gnome-keyring alsa-utils pipewire-alsa espeak-ng ffmpeg libnotify playerctl
# Ekran görüntüsü: grim slurp (Wayland), maim (X11) veya spectacle
# Ekran listesi (KDE/GNOME/X11): sudo pacman -S --needed xorg-xrandr
```

### Mint ve diğerleri
```bash
tar xzf mami-asistan-linux-x64.tar.gz && cd mami-asistan-linux-x64
./install.sh
sudo apt install libsecret-1-0 gnome-keyring alsa-utils espeak-ng ffmpeg libnotify-bin maim playerctl
```

| Araç | Ne için | Yoksa |
|---|---|---|
| gnome-keyring / KWallet | Anahtarı saklama | Anahtar her açılışta yeniden girilir |
| alsa-utils | Mikrofon | Sesli giriş çalışmaz |
| espeak-ng | Sesli yanıt | Yalnızca yazılı yanıt |
| ffmpeg | Kamera (`/dev/video0`) | Kamera çalışmaz |
| libnotify | Sistem bildirimi | Uyarı yalnızca uygulama içinde |

### Eski bilgisayarlar
- Ayarlar > Animasyonlar > **Az** veya **Kapalı**.
- Ekran boş kalırsa veya OpenGL hatası alırsanız:
  `LIBGL_ALWAYS_SOFTWARE=1 mami-asistan`

## 5. Gemini API anahtarı

1. https://aistudio.google.com/apikey adresinden anahtar oluşturun.
2. Ücretsiz kalmak için projede **faturalandırmayı açmayın**.
3. Uygulamada Ayarlar > API anahtarı > Kaydet > Bağlantıyı dene.

Model listesi ve ücretsiz limitler Google tarafından değiştirilebilir. "Model
bulunamadı" uyarısında Ayarlar'dan başka bir model seçin.

## Telefon ve bilgisayarı eşleştirme

1. İlk eşleştirmede iki cihazı aynı ağa bağlayın (farklı ağ için aşağıya bakın).
2. Bilgisayarda: **Cihaz Eşleştirme > Eşleştirmeyi aç** (QR çıkar).
3. Telefonda: menü > **Cihaz Eşleştirme > QR kodu tara**.
4. Bağlanmazsa güvenlik duvarında 47821/TCP'ye izin verin:
   `sudo ufw allow 47821/tcp`

Eşleşme bir kez yapılır; **Eşleşmeyi iptal et** (bilgisayar) veya
**Eşleşmeyi kaldır** (telefon) diyene kadar sürer. Kalıcı olması için
bilgisayarda gnome-keyring veya KWallet gerekir.

API anahtarını iki cihazdan birine bir kez girmeniz yeterlidir; eşleşince
diğerine de geçer. Sonradan değiştirmek veya silmek de ikisine yansır.
**QR kodunu ve eşleştirme kodunu kimseyle paylaşmayın: anahtarınıza da erişir.**

### Farklı ağlardan bağlanma (Tailscale)

1. Bilgisayarda: `sudo pacman -S tailscale`, `sudo systemctl enable --now tailscaled`,
   `sudo tailscale up`.
2. Telefona Tailscale uygulamasını kurup aynı hesapla giriş yapın.
3. MAMI'de eşleşmeyi kaldırıp QR kodu yeniden tarayın.

Tailscale ayrı bir hizmettir; iki cihazda da açık olmalıdır.

### "Bilgisayarı aç" (Wake-on-LAN)

- Bilgisayarın BIOS ayarında Wake-on-LAN açık olmalı.
- Kablolu ağ (Ethernet) gerekir: `sudo ethtool -s <arayüz> wol g`
  (yeniden başlatınca sıfırlanabilir).
- Telefon bilgisayarla aynı yerel ağda olmalıdır; Tailscale üzerinden çalışmaz.
- QR kodu bu sürümle yeniden taranmalıdır.
- Her donanım desteklemez, özellikle Wi-Fi'da ve tamamen kapalı dizüstülerde.

### Fare modu, küçük pencere, mail, yazıcı

- `fare modunu aç`: el ile imleç (yalnız bilgisayar). Kurulumdan sonra bir kez
  yeniden başlatın. Paket, oturumdaki kullanıcıya `/dev/uinput` erişimi verir.
  Sesle: `tıkla`, `sağ tıkla`, `çift tıkla`, `aşağı kaydır`.
- Efekt kipinde **Hareketle komut** açılınca müzik ve ekran görüntüsü.
- Kitap kipinde PDF kitap (poppler) ve **Klasikleri ekle**.
- Ayarlar > Mail: `maillerimi oku` (yalnız gönderen ve konu).
- `yazdır`: bilgisayarda CUPS (`sudo pacman -S cups avahi`,
  `sudo systemctl enable --now cups avahi-daemon`, yazıcıyı sistem
  ayarlarından ekleyin); telefonda Android yazdırma ekranı.
- Ayarlar > Diğer AI servisi: Groq ya da Grok (ücretli).

### Özet, bildirim ve yan tuş

- `özet geç`: saat, hava, hatırlatıcılar, görevler, bildirimler (telefon) ve
  Google Haberler başlıkları.
- Saatin yanındaki şehir, kayıtlı şehrinizdir; kayıtlı değilse internet
  bağlantınızdan tahmin edilir (IP adresi ipwho.is hizmetine gider).
- Bildirim gelince MAMI haber verir; `oku` deyince okur.
- Yan tuş: Ayarlar > **MAMI'yi varsayılan asistan yap**.

### Parmak iziyle kilit açma

1. Bilgisayarda Cihaz Eşleştirme > **Telefondan kilit açma**'yı açın.
2. Telefonda `bilgisayarı aç` veya `kilidi aç` deyip parmak izinizi okutun.
   `bilgisayarı kilitle` ekranı kilitler.
3. Bilgisayar uyumamalı ve MAMI açık olmalı (KDE: Güç Yönetimi'nde
   otomatik uykuyu kapatın). İlk giriş ekranında çalışmaz.

Parmak izi denetimi telefondaki uygulamadadır; eşleştirme anahtarını ele
geçiren biri bunu atlayabilir. QR kodunu paylaşmayın.

### Canlı sohbet, görüntü ve portre

- **Canlı sohbet** siz kapatana kadar dinler. **Görüntülü** kamerayı,
  **Ekranım** (yalnız bilgisayar) ekranı her soruyla birlikte modele gönderir;
  kareler Google'a gider ve saklanmaz.
- **Yazma** kipinde yanıtlar okunur.
- Portre uygulamayla gelir; Ayarlar > Portre'den değiştirilir ya da kapatılır.
- "Hey Mami" algılanmıyorsa Ayarlar > **Sesimle öğret**.
- Bilgisayarda `telefonda whatsapp aç` ya da `annemi ara` telefona gider
  (telefonda MAMI açık olmalı).

### Sesle bilgisayarı yönetme
1. Bilgisayarda Cihaz Eşleştirme > **Komut ekle**: cümle `müziği durdur`,
   komut `playerctl pause`.
2. Telefonda `hey mami` deyin, ardından `müziği durdur`.
3. `hey mami, bilgisayarda youtube.com aç` da olur. Verdiğiniz görevler onay
   sorulmadan yapılır (Ayarlar > Görevler'den kapatılabilir).

Uyandırma sözcüğü algılanmazsa Ayarlar > Uyandırma sözcüğü alanına
`asistan` veya `bilgisayar` yazın.

## Telefon işleri ve dosya açma

| Söyleyin | Telefonda | Bilgisayarda ("bilgisayarda …") |
|---|---|---|
| `annemi ara` | Arama ekranı açılır, ara tuşuna siz basarsınız | Yok |
| `anneme sms gönder: geliyorum` | SMS hazırlanır, siz gönderirsiniz | Yok |
| `anneme whatsapptan geliyorum yaz` | WhatsApp mesajı hazırlanır, siz gönderirsiniz | WhatsApp Web açılır, kişiyi siz seçersiniz |
| `müziği durdur`, `müziğe devam et`, `sonraki şarkı` | Çalan uygulama | `playerctl` gerekir |
| `Taksim'e yol tarifi` | Haritalar | Tarayıcıda Google Haritalar |
| `takvime cuma saat üçte dişçi ekle` | Takvim dolu açılır, siz kaydedersiniz | Google Takvim |
| `5 dakika say` | Saat uygulamasının zamanlayıcısı | MAMI hatırlatıcısı |
| `rapor dosyasını aç` | Yok | Dosya açılır |

Telefondayken bilgisayarda dosya açmak için: `bilgisayarda rapor dosyasını aç`.
Dosya; Masaüstü, Belgeler, İndirilenler, Resimler, Müzik ve Videolar
klasörlerinde adına göre aranır. Yalnızca belge, resim, ses ve video açılır;
program ve betik açılmaz. Birden çok benzer dosya varsa en yenisi açılır.

Cihaz kontrolü ve internet araştırması için ayrı ekran yoktur; hepsi sohbetten
yazılarak veya söylenerek yapılır (örnek: `saat 7'ye alarm kur`,
`yapay zekayı araştır`).

## Sürekli dinleme ve Beni Tanı

- Uygulama açıldığında "Hey MAMI" dinlemesi başlar. Telefonda uygulamayı
  kapatsanız da sürer ve duyunca uygulamayı açar; bunun için Ayarlar >
  İzinler'den **Diğer uygulamaların üzerinde göster** iznini verin. Telefon
  yeniden başlarsa uygulamayı bir kez açın. Kilit ekranında açılmaz.
- **Güçlü dinleme** ve **Güçlü yanıt** internet kullanır; Ayarlar'dan kapatılır.
- **Beni Tanı** bölümüne (veya `benim adım …`, `bunu unutma: …` diyerek)
  yazdıklarınız kalıcıdır. Uygulamayı kaldırırsanız silinir.

## Sohbet, hava durumu ve yedek

- Sesli yanıttan sonra MAMI yeniden dinler; susunca veya `bu kadar` deyince biter.
- Konuşurken `dur`, `sus` ya da `hey mami dur` deyin.
- `Ankara'da hava nasıl`; bir kez `şehrim Ankara` derseniz `hava nasıl` yeter.
- Ayarlar > Yedek: parola korumalı dosya alın ve geri yükleyin.

## Bildirimler, telefon dosyaları ve sabah özeti

- Ayarlar > İzinler > **Bildirim erişimi**'ni açın, sonra `bildirimlerimi oku`
  veya `mesajlarımı oku` deyin. Android "kısıtlanmış ayar" derse: Telefon
  ayarları > Uygulamalar > MAMI Asistan > sağ üst menü > **Kısıtlanmış
  ayarlara izin ver**.
- Ayarlar > İzinler > **Dosya klasörü**'nden bir klasör seçin (Android,
  İndirilenler ana klasörünü seçtirmez), sonra `rapor dosyasını aç` deyin.
- `günlük özet` deyin ya da Ayarlar > Sabah özeti'ni açın.

## Kamera ve röntgen efekti (yalnız bilgisayar)

- **Kamera** düğmesi ekranın küçük bir karesinde pencere açar; başlığından
  sürükleyebilirsiniz. **Çek** görüntüyü sohbete ekler.
- **Normal / Röntgen** ile kip değiştirilir. Röntgen ilk açılışta birkaç
  saniye hazırlanır.
- Kutuyu fareyle sürükleyin ya da baş ve işaret parmağınızı birleştirerek
  taşıyın. İki elle sıkıştırınca boyutu değişir. İki kutu da açılabilir.
- Görüntü bilgisayarınızdan çıkmaz. Bu bir eğlence efektidir; kemikler çizimdir,
  gerçek röntgen değildir.
- Röntgen için MediaPipe (Apache 2.0) ve OpenCV pakete dahildir.

Pencerenin başlığındaki düğmelerle **tam ekrana** geçebilir ve özellik
düğmelerini gizleyebilirsiniz. Efektleri tek tek kapatıp açabilirsiniz.

Kitap kapakları Google Books ve Open Library'den alınır; bunun için kitap adı
ve yazarı bu hizmetlere gönderilir. Kapak bulunamazsa düz renkli kapak görünür.
Öneriler, Kitap kipi açılınca önceden istenir (ücretsiz kotadan bir istek).

Pencere köşesindeki düğmeyi sürükleyerek boyutu ayarlayın. **?** kullanım
rehberini açar. Telefon simgesi eşleşmiş telefonun kamerasına geçer: görüntü
yerel ağdan bilgisayara gelir ve aynı kipler orada uygulanır. Telefonda MAMI
açık olmalıdır; arka kamerada görüntü ters görünürse **Aynala**'yı kullanın.

Sesle: "kamerayı aç/kapat", "röntgen aç", "efekt modu", "kitap modu",
"tam ekran", "telefon kamerasına geç", "bilgisayar kamerasına geç".

### Efekt kipi

| Hareket | Sonuç |
|---|---|
| Açık avuç | Ateş |
| İki açık avuç | Mühür çemberi |
| Başparmak + işaret birleşik (tek/iki el) | Küre / büyütülebilir küre |
| Yumruktan açık avuca | Patlama |
| İki işaret parmağı | Şimşek |
| Tek işaret parmağı | Havada iz |
| Yumruğu tutmak | Asistanı susturur |

**21 noktayı göster** el iskeletini açar.

### Kitap kipi

Parmak birleştirerek kitap seçin, açık eli hızlıca yana kaydırarak sayfa
(özet/notlar) ya da raf değiştirin, başparmağı kaldırınca özet okunur, yumruk
kitabı rafa koyar. Her şey fareyle de yapılır. Özet ve öneri yapay zekâdan
gelir, hata içerebilir. Kitaplar cihazda şifreli saklanır ve yedeğe girer.

## Telefon kamerasını bilgisayarda izleme

- Telefonda: Cihaz Eşleştirme > **Kameramı bilgisayara canlı aktar**.
- Bilgisayardan istemek için: **Telefon kamerasını canlı izle**, sonra telefonda
  **Aktar** (telefonda MAMI ekranda açık olmalı).
- Yayın ekranı kapanınca veya uygulama arka plana geçince durur.

## 6. Örnek komutlar (internetsiz çalışır)

`saat kaç` · `görev ekle: rapor yaz` · `görevlerim` · `not al: süt al` ·
`bunu hatırla: kahveyi sade içerim` · `10 dakika sonra çayı hatırlat` ·
`yarın 09:00 rapor gönder hatırlat` · `12*(3+4) kaç` · `sesi %40 yap` ·
`youtube.com aç` · `feneri aç` (Android)

Kısayollar (Linux): `Esc` durdur, `Ctrl+N` yeni sohbet.
