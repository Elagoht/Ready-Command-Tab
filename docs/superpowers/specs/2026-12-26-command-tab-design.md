# CommandTab: tasarım

Durum: onaylandı (2026-12-26). **[Kullanıcı]** = kullanıcının kararı, **[Öneri]** = tasarımcının kararı, itiraza açık.

## Amaç ve neden

AltTab'ın yerine geçecek, kişisel kullanım için native bir macOS pencere değiştirici. AltTab arka planda ekran yakaladığı için performansı düşürüyor, kayıt göstergesini yakıyor ve bildirim ayarının beklendiği gibi çalışmasını engelliyor. Ayrıca Pro kısayolları tuşları ele geçirip popup açıyor.

## Hedefler
- Önizlemeli pencere geçişi. **[Kullanıcı: önizleme vazgeçilmez]**
- Panel kapalıyken hiç ekran yakalamamak.
- En düşük bellek, en hızlı çalışma. **[Kullanıcı]**
- Liquid Glass görünüm, mümkünse. **[Kullanıcı]**
- Ayarlar penceresi. **[Kullanıcı]**

Ölçülebilir sınırlar **[Öneri]**: panel, tuştan sonra 50 ms içinde görünür (p95). Boştayken CPU yaklaşık %0, düzenli zamanlayıcı yok. Ayarlar hiç açılmamış ve önizleme önbelleği boşken bellek (`footprint`) 50 MB altında, önbellek doluyken 70 MB altında.

## Kapsam dışı
Pro sürüm, popup, telemetri, otomatik güncelleme, App Store, dağıtım, büyük "seçili pencere" önizlemesi, panelden pencere kapatma, sekmeleri ayrı listeleme, izleme dörtgeni hareketleri.

## Başarısızlık sayılacaklar
- Panel kapalıyken yeni bir yakalama başlatılması. (Panel kapanmadan başlamış olan bitebilir, gösterge de birkaç saniye daha yanabilir.)
- Atanmamış bir kısayolun yutulması.
- Çökme sonrası sistemin kendi `Cmd+Tab`'ının bozuk kalması.

## Davranış

### Kısayollar **[Kullanıcı]**
| Varsayılan | Mod | İçerik |
|---|---|---|
| `Cmd+Tab` | Pencere | Tüm uygulamaların pencereleri, önizlemeli |
| `Cmd+"` (Esc'nin altındaki fiziksel tuş) | Aktif uygulama | Yalnızca öndeki uygulamanın pencereleri, önizlemeli |
| `Option+Tab` | Uygulama | Uygulama başına bir ikon, yakalama yok |

Üçü de ayarlardan değiştirilebilir ve kapatılabilir. Tuşlar karaktere göre değil fiziksel tuş koduna göre saklanır. Varsayılan `"` tuşu, klavye tipine göre (ISO/ANSI) Esc'nin altındaki tuşun kodudur. **[Öneri]**

### Panel **[Öneri]**
- Basınca açılır, seçim bir önceki öğededir. Değiştirici tuş basılıyken tekrar basmak ilerletir, bırakmak seçilene geçer. Çok hızlı basışta panel çizilmeden geçilir.
- `Shift` geri, `Esc` iptal, ok tuşları ve fareyle seçim, tıklayınca geçiş. Uçlarda başa sarar.
- Panel, farenin bulunduğu ekranda ortada açılır. Sığmazsa satırlara bölünür, yine sığmazsa kayar.
- Panel açıkken kapanan pencere listeden düşer, yeni açılan eklenmez.
- Liste boşsa panel açılmaz, kısayol yine yutulur.
- Öğe: önizleme (yoksa uygulama ikonu), küçük uygulama ikonu, tek satır başlık. Uygulama modunda ikon ve ad.

### Sıralama
Son kullanılan önce. **[Kullanıcı]** Pencere modlarında pencere odağına, uygulama modunda uygulamanın öne gelişine göre. Açılıştaki ilk sıra, ekrandaki ön-arka sıradan alınır. **[Öneri]**

### Penceresi olmayan uygulamalar **[Kullanıcı: en önemli konu]**
"Penceresiz", Dock'ta görünen, çalışan ama listelenebilecek hiçbir penceresi olmayan uygulamadır. Simge durumundaki pencere, pencere sayılır. Başka masaüstündeki pencere de, o an filtrelenmiş olsa bile, pencere sayılır. **[Öneri]**

Pencere ve Uygulama modunun her biri için ayrı seçenek:
| Seçenek | Anlamı |
|---|---|
| Gösterme | Listede yok. **Pencere modunun varsayılanı** |
| Son kullanım sırasıyla | Diğerleriyle karışık, yerini son öne geliş belirler. **Uygulama modunun varsayılanı** |
| Sonda göster | Pencereli öğelerden sonra, kendi içinde son kullanım sırasıyla |

Pencere modunda ikonla görünür. Seçilince Dock'tan tıklanmış gibi yeniden açma isteği gönderilir. Aktif uygulama modunda bu ayar yoktur.

### Uygulama modunda seçim **[Öneri]**
macOS'in kendi `Cmd+Tab`'ı gibi: uygulama tüm pencereleriyle öne gelir. Gizliyse görünür yapılır. Bütün pencereleri simge durumundaysa en son kullanılanı geri açılır. Bu modda uygulamalar her zaman son kullanım sırasıyla dizilir; simge durumu ve gizli pencere ayarları uygulanmaz, yalnızca penceresiz uygulama ayarı geçerlidir.

### Masaüstleri (Spaces)
Varsayılan: tüm masaüstleri, ayarlanabilir. **[Kullanıcı]** Seçilince o masaüstüne geçilir. Ayar tek ve pencere modları için ortaktır: tüm masaüstleri / yalnızca görünen masaüstü. Uygulama modu her zaman tüm uygulamaları gösterir. **[Öneri]** Gerekli belgelenmemiş çağrılar çalışmazsa liste görünen masaüstüne düşer, ayarlarda bunu söyleyen bir satır çıkar.

### Simge durumundaki ve gizli pencereler **[Öneri]**
İkisi için ayrı ayar: Gösterme / Son kullanım sırasıyla / Sonda göster. Varsayılan: sonda göster. Seçilince geri açılır. Önizleme olarak son görüntü, yoksa ikon kullanılır.

## Yakalama
- Yalnızca önizlemeli modlarda, panel 100 ms görünür kaldıktan sonra, `SCScreenshotManager` ile tek kare. Böylece hızlı bir `Cmd+Tab` hiç yakalama yapmaz ve göstergeyi yakmaz. **[Öneri]**
- Panel bellekteki son görüntülerle hemen açılır, yeni kareler geldikçe yerine konur. Yeni yakalama yalnızca panel yeniden açılınca olur.
- Görüntüler gösterileceği boyutta istenir, tam çözünürlük tutulmaz. Kapanan pencerenin görüntüsü silinir. Toplam önbellek 20 MB ile sınırlıdır, en eski atılır; diske yazılmaz. **[Öneri]**
- Seçili ve görünen öğeler önce, eşzamanlı en fazla 4 yakalama. Panel kapanınca bekleyenler iptal edilir.
- Ekran kaydı izni yoksa uygulama ikonlarla çalışmayı sürdürür.

### Test bulguları (macOS 27.0.1, 5 pencere, AltTab kapalı)
- Tek kare: yaklaşık 0,35 sn. Gösterge yaklaşık 4 sn yanıyor, hemen sonra gönderilen bildirim göründü.
- Sürekli kayıt: bildirim gizlendi.
- Belgelenmemiş `CGSHWCaptureWindowList`: gösterge ölçülen turda yaklaşık 11 sn yandı.
- Denenmedi: tam yakalama anına denk gelen bildirim, gerçek Teams paylaşımı.

## Bilinen sınır
macOS'in "paylaşırken bildirimleri gizle" ayarı büyük ihtimalle kullanıcının kendi ekran kaydında da bildirimleri gizler. Uygulama bunu değiştiremez.

## Ayarlar penceresi **[Öneri, içerik]**
- **Genel:** girişte başlat, menü çubuğu simgesi (varsayılan açık), izinlerin durumu ve sistem ayarına giden düğmeler.
- **Kısayollar:** üç kısayolu kaydet, sıfırla, kapat; çakışma uyarısı.
- **Pencereler:** masaüstü kapsamı, simge durumundakiler, gizliler, iki mod için penceresiz uygulamalar.
- **Görünüm:** önizleme boyutu (küçük, orta, büyük; varsayılan orta), cam matlığı (saydam–mat, varsayılan orta). **[Kullanıcı: biraz mat]**
- Sistem Ayarları gibi: solda renkli ikonlu kenar çubuğu. **[Kullanıcı]** Pencere açıkken uygulama Dock'ta ve kendi listesinde görünür, kapanınca ikisinden de çıkar.

Değişiklikler anında uygulanır, `UserDefaults`'ta saklanır. Menü çubuğu simgesi kapalıyken uygulamayı yeniden açmak ayarları açar. Arayüz dili Türkçe. Uygulama Dock'ta görünmez.

## Yaklaşımlar

### Önizleme (kullanıcı 1'i seçti, test onayladı)
1. **Panel açılınca resmî API ile tek kare: seçildi.** Gösterge kısa süre yanar.
2. Aynı akış, belgelenmemiş API: gösterge daha uzun yandı, macOS güncellemesine karşı kırılgan. Elendi.
3. AltTab'ın arka plan yakalamasını kapatmak: odak değişiminde yakalama ve Pro popup'ları kalır. Elendi.

### Dil (kullanıcı üç seçenek verdi, seçim tasarımcının)
1. **Swift + AppKit: seçildi.** Liquid Glass (`NSGlassEffectView`), ScreenCaptureKit ve Erişilebilirlik'e doğrudan erişir, çöp toplayıcı yok. Sürenin çoğu sistem çağrılarında geçtiği için dil değişikliği hissedilir hız getirmez.
2. Rust: aynı çerçevelere köprü katmanıyla erişir. Daha çok kod, belirgin kazanç yok.
3. Blood: Aralık 2026'da duyurulmuş ön-alfa, AppKit desteği doğrulanamadı.

## Teknik kararlar **[Öneri]**
- En düşük sistem macOS 26 (Liquid Glass bunu gerektiriyor). Üçüncü taraf bağımlılık yok.
- Panel AppKit, önceden oluşturulmuş bir `NSPanel`. **[Kullanıcı: buzlu değil, saydam Liquid Glass]** macOS camı yalnızca aktif pencerede saydam çizdiği için panel açıkken klavye penceresi olur; öndeki uygulama değişmez, kapanınca klavye aynı alana döner. Ayarlar SwiftUI, ilk açılışta yüklenir.
- Swift kodunda `Any` tipi yazılmaz.
- Kısayollar `CGEventTap` ile yakalanır: uygulama kapanınca ya da çökünce sistem davranışı kendiliğinden döner. Dinleyici yalnızca eşleşen tuşları yutar, ağır iş yapmaz, sistem devre dışı bırakırsa yeniden açılır.
- Pencere listesi olaylarla güncel tutulur (`NSWorkspace`, `AXObserver`), panel açılırken baştan taranmaz. AX çağrıları ana iş parçacığı dışında ve zaman aşımlıdır, donmuş uygulama paneli bekletmez.
- Belgelenmemiş çağrılar tek dosyada toplanır, her birinin yedek davranışı vardır.
- AltTab GPLv3'tür: kodu kopyalanmaz.
- Uygulama sabit bir geliştirici kimliğiyle imzalanır ki izinler her derlemede sıfırlanmasın. Sandbox kapalı.
- İzinler: Erişilebilirlik zorunlu, Ekran Kaydı önizleme için. AltTab açıkken başlarsa kısayol çakışması uyarısı ayarlarda gösterilir.

### Önce doğrulanacak riskler
1. `CGEventTap` macOS 27'de `Cmd+Tab`'ı sistemden önce yutabiliyor mu? Olmazsa sistem kısayolu geçici kapatılır ve küçük bir yardımcı süreç, uygulama çökse bile onu geri yükler.
2. Başka masaüstündeki pencere listelenip öne getirilebiliyor mu?
3. Liquid Glass, 50 ms ve 50 MB sınırlarına sığıyor mu? Sığmazsa hız önceliklidir, `NSVisualEffectView` kullanılır.
4. Tam yakalama anında gelen bildirim görünüyor mu? Görünmüyorsa geliştirme durur, sonuç kullanıcıya getirilir: seçenekler daha seyrek yakalama ya da bu kısa aralığı kabul etmektir.

Sonuçlar (2026-12-26, macOS 27.0.1, atılacak deneme koduyla):
1. Geçti. `CGEventTap` `Cmd+Tab`'ı yuttu, süreç `kill -9` ile ölünce sistem davranışı geri geldi. Yedeğe gerek yok.
2. Geçti. Başka masaüstündeki pencere listelendi, öne getirildi, geri dönüldü. AX'in normal listesi bu pencereleri vermiyor, uzak belirteç (remote token) gerekiyor.
3. Geçti. Deneme cam paneli: ilk açılış 45 ms, p95 15,8 ms, 17 MB. Gerçek panelde yeniden ölçülecek.
4. Geçti. Yakalama sürerken gönderilen 10 bildirimin 10'u göründü.

## Doğrulama
- Birim test: sıralama, filtreler, penceresiz uygulama seçenekleri, seçim hareketi, önbellek sınırı, kısayol eşleme.
- Bu Mac'te elle: üç kısayol, masaüstleri arası geçiş, simge durumu, bildirimin panel kullanımından sonra görünmesi, panel kapalıyken göstergenin hiç yanmaması, Teams paylaşımında bildirimin gizlenmesi.
- Ölçüm: panel gecikmesi, boşta CPU ve bellek.

## Uygulayıcıya bırakılanlar
Dosya düzeni, tam ölçüler, animasyonlar, menü çubuğu simgesi.
