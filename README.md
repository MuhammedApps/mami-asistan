# MAMI Asistan

Android 15+ ve Linux (Arch, Mint) için Türkçe yapay zekâ asistanı. Flutter.

- Yeni modüller, eksikler ve denenecekler: [docs/TESLIM_RAPORU.md](docs/TESLIM_RAPORU.md)
- Kurulum ve derleme: [docs/KURULUM.md](docs/KURULUM.md)
- Özelliklerin durumu, sınırlar ve testler: [docs/DURUM.md](docs/DURUM.md)

```
lib/                 Flutter arayüzü ve platform servisleri
packages/mami_core/  Gemini, hafıza, görevler, komutlar (saf Dart, testli)
android/ linux/      Platform projeleri
packaging/           Linux kurulum betiği ve Arch PKGBUILD
.github/workflows/   Test, APK, Linux ve Arch paketi derlemesi
```

API anahtarı kaynak kodunda veya depoda yoktur; uygulamanın Ayarlar ekranından girilir.
