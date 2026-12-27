# CommandTab

macOS için hafif, önizlemeli pencere değiştirici. Panel kapalıyken ekranı hiç yakalamaz.

| Kısayol | Ne yapar |
|---|---|
| `⌘⇥` | Tüm pencereler, önizlemeli |
| `⌘"` (Esc'nin altındaki tuş) | Öndeki uygulamanın pencereleri |
| `⌥⇥` | Uygulamalar, yalnızca ikon |

Panel açıkken `⇧` geri gider, `Esc` iptal eder, ok tuşları ve fare de çalışır. Hepsi ayarlardan değişir.

## Kurulum

macOS 26 ve Xcode gerekir.

```bash
Scripts/build-app.sh
cp -R build/CommandTab.app /Applications/
open /Applications/CommandTab.app
```

İlk açılışta iki izin istenir:
- **Erişilebilirlik:** zorunlu. macOS 27.0–27.2'de adı "Aygıt Denetimi ve Veri Erişimi", 27.3'ten itibaren "System & App Protection Override". 27.3'te CommandTab'ı + ile kendin ekle ve tüm uygulamalara izin ver.
- **Ekran Kaydı:** yalnızca önizlemeler için. Verilmezse ikonlar gösterilir. İzinden sonra uygulamayı yeniden aç.

Betik, varsa "Apple Development" kimliğiyle imzalar. Kimlik değişirse macOS izinleri yeniden ister. Başka kimlik için `SIGN_ID` kullan.

## Bilinen sınırlar

- Panel 100 ms'den uzun açık kalınca macOS kayıt göstergesi birkaç saniye yanar.
- macOS'in "paylaşırken bildirimleri gizle" ayarı büyük ihtimalle kendi ekran kaydında da bildirimleri gizler.
- Diğer masaüstlerindeki pencereler belgelenmemiş macOS çağrılarıyla bulunur, bir güncelleme bunu bozabilir. O zaman yalnızca görünen masaüstü listelenir.

## Geliştirme

```bash
swift test
```

Saf mantık `Sources/CommandTabCore` içinde ve testlidir. macOS ile konuşan kod `Sources/CommandTab` içindedir, belgelenmemiş çağrıların hepsi `PrivateAPI.swift` dosyasındadır.

## Lisans

Copyright (C) 2026 Furkan Baytekin

[GPL-3.0](LICENSE): kullanabilir, değiştirebilir ve dağıtabilirsin. Dağıttığın sürümün kodunu da aynı lisansla açman gerekir.
