# Teslim raporu – PDF talimatları (2 Ocak 2027, sürüm 1.24.0)

"Test" sütunu otomatik testtir. **Aşağıdaki yeni özelliklerin hiçbiri gerçek telefonda veya bilgisayarda denenmedi**; gerçek Gemini, DuckDuckGo ve GitHub yanıtlarıyla da denenmedi (testler taklit yanıt kullanır).

| Özellik | Kod | Durum | Eksik | Test |
|---|---|---|---|---|
| Yeni ana sayfa, robot küre, renkler | lib/screens/home.dart, widgets/orb.dart | Yazıldı | Proje Merkezi, ana sayfada Brain Map kartı, üstte arama/zil/hava kartı, profil kartı yok | arayüz testi |
| Ses tercihi (pembe → kadın) | lib/services/settings.dart | Yazıldı | – | CI ses denemesi (yapay) |
| Gizlilik Kalkanı | core/privacy.dart | Yazıldı | Ses kaydı ve araçla okunan notlar taranmaz; adres tanıma sınırlı | privacy122 |
| Brain Map | core/brain.dart | Basit sürüm | Anlamsal bağ yok, kelime eşleşmesi | privacy122 |
| Derin Araştırma | core/deep_research.dart | Yazıldı | Arama sitesi engellerse yalnız Vikipedi; PDF sayfaları okunmaz | privacy122 |
| Trigger Lab (Otomasyon) | core/routines.dart, screens/routines.dart | Yazıldı | Uygulama kapalıyken çalışmaz; tek koşul hafta içi | routines123 |
| Skill Factory (Yetenekler) | aynı | Basit sürüm | Yalnız asistan komutları; kod/eklenti yok | routines123 |
| Mission Control | core/studio.dart, screens/studio.dart | Yazıldı | Alt görevlerin internet/dosya erişimi yok; yalnız Gemini | studio124 |
| Ekran Koçu | screens/studio.dart | Yazıldı | Android'de galeriden seçilir; işaretler yaklaşık | yalnız ayrıştırıcı ve ekran açılışı |
| Kod Atölyesi | core/studio.dart | Kısmi | Dal/PR açma ve test çalıştırma yok; yalnız açık depo, tek dosya | yalnız fark ve ayrıştırma |
| İçerik Stüdyosu | core/studio.dart | Yazıldı | 14 MB sınırı; video kurgusu yok | yalnız altyazı üretimi |
| E-posta hazırlama | – | **Yok** | Yalnızca okunmamış mail okuma var | – |
| Erişilebilirlik, 8 GB'lık eski bilgisayarda hız | – | **Ölçülmedi** | Ekran okuyucu ve performans denemesi gerekiyor | – |

## Önceki özellikler
Sohbet, ses, komutlar, hafıza, PDF, eşleştirme, kamera, arama/SMS, hatırlatıcılar kodda duruyor ve eski otomatik testler geçiyor. Gerçek cihaz durumu için docs/DURUM.md.

## Linux ve Android
GitHub Actions'ta ikisi ayrı ayrı derlenir (Linux, Arch paketi, APK). Derleme başarısı, cihazda çalıştığını göstermez.

## Sonraki sürüm
Akıllı saat, Home Assistant, Proje Merkezi, e-posta taslağı, GitHub'da dal/PR (ayrı yetki anahtarı ve onayla).

## Denenmesi gerekenler
1. Sohbete "ali@ornek.com adresine ne yazayım" yazın: onay penceresi çıkmalı.
2. Araştırma: bir soru yazıp kaynakçada gerçek sayfalar var mı bakın.
3. Otomasyon: 2 dakika sonrasına "görevlerim" adımı kurun, onaylayın, bekleyin.
4. Ekran Koçu: bir görüntü inceleyin, işaretler doğru yerde mi?
5. İçerik Stüdyosu: kısa bir ses kaydı verin.
