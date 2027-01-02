# Teslim raporu – PDF talimatları (2 Ocak 2027, sürüm 1.26.0)

"Test" sütunu otomatik testtir. **Aşağıdaki yeni özelliklerin hiçbiri gerçek telefonda veya bilgisayarda denenmedi**; gerçek Gemini, DuckDuckGo ve GitHub yanıtlarıyla da denenmedi (testler taklit yanıt kullanır).

| Özellik | Durum | Kalan sınır |
|---|---|---|
| Ana ekran, Proje Merkezi, arama, bildirim | Yazıldı | Tasarım resmiyle piksel piksel aynı değil; "PREMIUM" etiketi bilerek yok |
| Gizlilik Kalkanı | Yazıldı | Ses kaydı ve ek dosyanın içi taranıp gizlenemez |
| Brain Map | Yazıldı | Anlam bağları istek üzerine ve oturumluk |
| Derin Araştırma | Yazıldı | PDF sayfaları okunmaz; arama sitesi engelleyebilir |
| Otomasyon / Yetenekler | Yazıldı | Kapalıyken yalnız bildirir; yetenekler kod çalıştırmaz |
| Görev Merkezi | Yazıldı | Dosyalara erişmez |
| Ekran Koçu | Yazıldı | Android'de galeriden seçilir; işaretler yaklaşık |
| Kod Atölyesi | Yazıldı | Tek dosya; testleri yalnız deponun GitHub Actions'ı çalıştırır |
| İçerik Stüdyosu | Yazıldı | Video kurgusu yok; 100 MB |
| E-posta taslağı | Yazıldı | Göndermez |
| Hız (eski bilgisayar), ekran okuyucu | **Ölçülmedi** | Gerçek cihazda denenmeli |
| Kameralar (dünya haritası) | Yazıldı | Windy API anahtarı gerekir; küçük mahallelerde kamera olmayabilir |

## Önceki özellikler
Sohbet, ses, komutlar, hafıza, PDF, eşleştirme, kamera, arama/SMS, hatırlatıcılar kodda duruyor ve eski otomatik testler geçiyor. Gerçek cihaz durumu için docs/DURUM.md.

## Linux ve Android
GitHub Actions'ta ikisi ayrı ayrı derlenir (Linux, Arch paketi, APK). Derleme başarısı, cihazda çalıştığını göstermez.

## Sonraki sürüm
Akıllı saat, Home Assistant, video kurgusu, Android'de canlı ekran yakalamalı koç.

## Denenmesi gerekenler
1. Sohbete "ali@ornek.com adresine ne yazayım" yazın: onay penceresi çıkmalı.
2. Araştırma: bir soru yazıp kaynakçada gerçek sayfalar var mı bakın.
3. Otomasyon: 2 dakika sonrasına "görevlerim" adımı kurun, onaylayın, bekleyin.
4. Ekran Koçu: bir görüntü inceleyin, işaretler doğru yerde mi?
5. İçerik Stüdyosu: kısa bir ses kaydı verin.
