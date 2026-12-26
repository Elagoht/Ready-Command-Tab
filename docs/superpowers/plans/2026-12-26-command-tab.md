# CommandTab Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:subagent-driven-development veya superpowers:executing-plans ile görev görev uygula.

**Hedef:** Panel kapalıyken ekran yakalamayan, önizlemeli, hızlı ve hafif native pencere değiştirici.

**Mimari:** Saf mantık `CommandTabCore` kütüphanesinde ve birim testli. macOS ile konuşan her şey `CommandTab` uygulamasında. Pencere listesi olaylarla güncel kalır, panel hazır listeyi çizer.

**Teknoloji:** Swift 6, AppKit, SwiftUI (yalnızca ayarlar), ScreenCaptureKit, Swift Package Manager, Swift Testing.

**Tasarım:** `docs/superpowers/specs/2026-12-26-command-tab-design.md`

## Genel kurallar
- macOS 26+, üçüncü taraf bağımlılık yok, sandbox kapalı, arayüz Türkçe.
- Kodda `Any` tipi yazılmaz. AltTab kodu (GPLv3) kopyalanmaz.
- Panel p95 50 ms. Boşta CPU yaklaşık %0. Bellek 50 MB altı, önbellek doluyken 70 MB altı.
- Yakalama yalnızca panel 100 ms görünür kaldıktan sonra başlar, en fazla 4 eşzamanlı, önbellek 20 MB.
- Mantık görevlerinde önce başarısız test, sonra kod. Her görev `swift test` geçince ayrı commit ile biter.

## Özellikle test edilecek durumlar
- Panel açıkken seçili pencere kapanırsa seçim geçerli bir komşuya kayar (Görev 2).
- Tuş, panel çizilmeden bırakılırsa yine önceki pencereye geçilir (Görev 3).
- Donmuş bir uygulama paneli bekletmez, son bilinen bilgisi gösterilir (Görev 4).
- Ekran Kaydı izni sonradan kaldırılırsa ikonlarla devam edilir (Görev 6).
- Klavye ISO/ANSI arasında değişirse varsayılan `"` kısayolu Esc'nin altındaki tuşta kalır (Görev 3).

## Görev 1: Riskleri dene (atılacak kod, scratchpad'de)
- [ ] `CGEventTap` ile `Cmd+Tab`'ı yut. Beklenen: sistem paneli açılmaz, süreç `kill -9` ile ölünce geri gelir.
- [ ] Başka masaüstündeki bir pencereyi listele ve öne getir. Beklenen: o masaüstüne geçilir.
- [ ] Tam yakalama anında 10 bildirim gönder. Beklenen: 10'u da görünür.
- [ ] Liquid Glass panelin açılış süresini ve belleğini ölç. Beklenen: 50 ms ve 50 MB altı.
- [ ] Sonuçları tasarıma yaz. **Bildirim testi başarısızsa dur ve kullanıcıya sor.** Diğerlerinde tasarımdaki yedeğe geç.

## Görev 2: Liste mantığı
Dosyalar: `Package.swift`, `Sources/CommandTabCore/{Models,Settings,SwitcherList,Selection}.swift`, `Tests/CommandTabCoreTests/`
- [ ] Tipler: `WindowInfo(id: UInt32, pid: Int32, title: String, isMinimized: Bool, isOnVisibleSpace: Bool, lastFocus: UInt64)`, `AppInfo(pid: Int32, name: String, isHidden: Bool, lastActive: UInt64)`.
- [ ] Tipler: `Mode { windows, activeApp, apps }`, `Placement { hide, recent, end }`, `SpaceScope { all, visible }`, `Item { window(WindowInfo), app(AppInfo) }`.
- [ ] `Settings: Codable, Equatable`. Varsayılanlar: penceresiz (pencere modu) `.hide`, penceresiz (uygulama modu) `.recent`, simge durumu `.end`, gizli `.end`, kapsam `.all`, boyut `.medium`.
- [ ] `buildList(mode: Mode, windows: [WindowInfo], apps: [AppInfo], frontmost: Int32?, settings: Settings) -> [Item]`.
- [ ] Testler: son kullanım sırası; üç yerleşimin iki moddaki sonucu; filtrelenmiş masaüstündeki pencere uygulamayı penceresiz yapmaz; uygulama modu simge ve gizli ayarını yok sayar.
- [ ] `Selection(count: Int)`, `next()`, `previous()`, `remove(at: Int)`. Testler: ikinci öğeden başlar, uçta sarar, tek öğe ve boş liste, seçilinin silinmesi.

## Görev 3: Kısayollar
Dosyalar: `Sources/CommandTabCore/{Shortcut,SwitcherState}.swift`, `Sources/CommandTab/EventTap.swift`
- [ ] `Shortcut(keyCode: UInt16, modifiers: Modifiers)` ve `defaultShortcuts(isISO: Bool) -> [Mode: Shortcut]`.
- [ ] `SwitcherState.handle(_ event: KeyEvent) -> (action: SwitcherAction?, swallow: Bool)`. Eylemler: `open(Mode)`, `next`, `previous`, `confirm`, `cancel`.
- [ ] Testler: atanmamış ya da kapatılmış kısayol yutulmaz; `Shift` geri gider; `Esc` iptal eder; hızlı bırakma `confirm` verir; ISO ve ANSI varsayılanları.
- [ ] `EventTap` sistem devre dışı bırakırsa kendini yeniden açar. `Scripts/build-app.sh` imzalı `build/CommandTab.app` üretir.

## Görev 4: Pencereleri izleme ve öne getirme
Dosyalar: `Sources/CommandTab/{PrivateAPI,WindowTracker,Activator}.swift`
- [ ] `WindowTracker`, `NSWorkspace` ve `AXObserver` olaylarıyla `windows` ve `apps` listesini tutar. AX çağrıları arka planda, 250 ms zaman aşımlı.
- [ ] `Activator.activate(_ item: Item, mode: Mode)`: pencereyi öne al, simgeden çıkar, penceresizse yeniden aç, uygulama modunda tüm pencereleri getir.
- [ ] Belgelenmemiş çağrı bulunamazsa kapsam görünen masaüstüne düşer ve `spacesAvailable = false` olur.
- [ ] Bu Mac'te dene: başka masaüstü, simge durumu, gizli uygulama, `kill -STOP` ile dondurulmuş uygulama.

## Görev 5: Panel
Dosyalar: `Sources/CommandTab/{SwitcherPanel,ItemView,SwitcherController}.swift`, `Sources/CommandTabCore/GridLayout.swift`
- [ ] `gridLayout(sizes: [CGSize], maxWidth: CGFloat, spacing: CGFloat) -> [CGRect]`. Testler: tek satır, satıra bölünme, çok geniş öğe.
- [ ] Odağı çalmayan, önceden oluşturulmuş `NSPanel` ve `NSGlassEffectView`, farenin olduğu ekranda ortada. Fare ve ok tuşları çalışır.
- [ ] Üç kısayolu ikonlarla uçtan uca dene, 50 açılışta gecikmeyi `OSSignposter` ile ölç.

## Görev 6: Önizleme
Dosyalar: `Sources/CommandTabCore/ThumbnailCache.swift`, `Sources/CommandTab/WindowCapture.swift`
- [ ] `ThumbnailCache<Image>(byteLimit: Int)`. Testler: sınır aşılınca en eski atılır, kapanan pencere silinir.
- [ ] `WindowCapture.start(ids: [UInt32], selected: UInt32?, size: CGSize)` ve `cancel()`. Seçili öğe önce, izin yoksa sessizce ikon.
- [ ] Bu Mac'te dene: hızlı `Cmd+Tab` ve `Option+Tab` göstergeyi yakmaz, 5 dakika boşta gösterge hiç yanmaz, panelden sonra bildirim görünür.

## Görev 7: Ayarlar ve menü çubuğu
Dosyalar: `Sources/CommandTab/{SettingsStore,SettingsView,ShortcutRecorder,StatusItem,Permissions}.swift`
- [ ] Dört bölüm: Genel, Kısayollar, Pencereler, Görünüm. Değişiklik anında uygulanır ve `UserDefaults`'ta saklanır.
- [ ] Testler: kaydet ve geri oku, bozuk kayıtta varsayılana dön, çakışan kısayolu bul.
- [ ] Girişte başlatma, izin durumu ve düğmeleri, AltTab açık uyarısı, masaüstü desteği yok satırı.

## Görev 8: Son doğrulama
- [ ] `swift test`, Release derleme, gecikme, boşta CPU ve bellek ölçümü. Sonuçları `README.md`'ye yaz.
- [ ] Kullanıcıyla: gerçek Teams paylaşımında bildirim gizleniyor mu? İki izni kullanıcı verir.
- [ ] Onay verirse `build/CommandTab.app`'i `/Applications`'a kopyala. AltTab'ı kaldırmak kullanıcıya kalır.

## Yürütme
- Önerim **bu oturumda yapmam**: görevler birbirinin arayüzüne sıkı bağlı ve çoğu bu Mac'te canlı deneme istiyor. Sonunda bağımsız bir inceleme yapılır.
- Diğer yol her göreve ayrı ajan ve ayrı inceleme: daha titiz, daha pahalı.
