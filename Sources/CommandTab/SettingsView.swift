import CommandTabCore
import SwiftUI

struct SettingsView: View {
    private enum Page: CaseIterable {
        case general, shortcuts, windows, appearance

        var title: String {
            switch self {
            case .general: "Genel"
            case .shortcuts: "Kısayollar"
            case .windows: "Pencereler"
            case .appearance: "Görünüm"
            }
        }

        var symbol: String {
            switch self {
            case .general: "gearshape.fill"
            case .shortcuts: "command"
            case .windows: "macwindow.on.rectangle"
            case .appearance: "paintbrush.fill"
            }
        }

        var color: Color {
            switch self {
            case .general: .gray
            case .shortcuts: .indigo
            case .windows: .blue
            case .appearance: .pink
            }
        }
    }

    @Bindable var store: SettingsStore
    let status: SystemStatus
    let tap: EventTap
    @AppStorage(StatusItem.visibleKey) private var showsMenuIcon = true
    @State private var recording: Mode?
    @State private var page = Page.general

    var body: some View {
        NavigationSplitView {
            List(Page.allCases, id: \.self, selection: Binding(get: { page }, set: { page = $0 ?? page })) { page in
                Label {
                    Text(page.title)
                } icon: {
                    IconTile(symbol: page.symbol, color: page.color)
                }
                .padding(.vertical, 2)
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 205, max: 240)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            content
                .formStyle(.grouped)
                .navigationTitle(page.title)
        }
        .frame(minWidth: 660, minHeight: 420)
        .onChange(of: page) { stopRecording() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in status.refresh() }
        // Recording swallows the keyboard, so it must never outlive this window's focus.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in stopRecording() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stopRecording() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if app?.processIdentifier != getpid() { stopRecording() }
        }
        .task(id: recording) {
            guard recording != nil, (try? await Task.sleep(for: .seconds(10))) != nil else { return }
            stopRecording()
        }
        .onDisappear(perform: stopRecording)
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .general: general
        case .shortcuts: shortcuts
        case .windows: windows
        case .appearance: appearance
        }
    }

    private func stopRecording() {
        tap.record(nil)
        recording = nil
    }

    // MARK: - Pages

    private var general: some View {
        Form {
            Section {
                VStack(spacing: 6) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 84, height: 84)
                        .accessibilityHidden(true)
                    Text("CommandTab").font(.title2.bold())
                    Text("Pencereler arasında hızlı geçiş").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            if status.altTabIsRunning {
                Section {
                    IconRow(symbol: "exclamationmark.triangle.fill", color: .orange, title: "AltTab açık",
                            detail: "İkisi aynı kısayolları kullanır, AltTab'dan çık.") { EmptyView() }
                }
            }
            Section {
                IconRow(symbol: "power", color: .green, title: "Girişte başlat",
                        detail: status.loginNeedsApproval ? "Sistem Ayarları > Genel > Giriş Öğeleri bölümünden onayla." : nil) {
                    Toggle("Girişte başlat", isOn: Binding(get: { status.opensAtLogin }, set: { status.setOpensAtLogin($0) })).labelsHidden()
                }
                IconRow(symbol: "menubar.rectangle", color: .blue, title: "Menü çubuğunda göster",
                        detail: "Kapalıyken ayarlar için uygulamayı yeniden aç.") {
                    Toggle("Menü çubuğunda göster", isOn: $showsMenuIcon).labelsHidden()
                }
            }
            Section("İzinler") {
                permission("accessibility", .blue, "Erişilebilirlik", "Pencereleri görmek ve kısayollar için gerekli.",
                           status.accessibility, status.requestAccessibility)
                permission("record.circle", .red, "Ekran Kaydı",
                           status.screenRecording ? "Yalnızca önizlemeler için, yalnızca panel açıkken kullanılır."
                               : "Yalnızca önizlemeler için. İzinden sonra uygulamayı yeniden aç.",
                           status.screenRecording, status.requestScreenRecording)
            }
        }
    }

    private func permission(_ symbol: String, _ color: Color, _ name: String, _ detail: String, _ isGranted: Bool, _ request: @escaping () -> Void) -> some View {
        IconRow(symbol: symbol, color: color, title: name, detail: detail) {
            if isGranted {
                Label("Verildi", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Button("İzin ver…", action: request)
            }
        }
    }

    private var shortcuts: some View {
        let conflicts = store.settings.conflicts(isISO: tap.isISO)
        return Form {
            Section {
                ForEach(Mode.allCases, id: \.self) { mode in
                    IconRow(symbol: mode.symbol, color: mode.color, title: mode.name,
                            detail: conflicts.contains(mode) ? "Bu kısayol başka bir satırla çakışıyor." : mode.detail,
                            detailStyle: conflicts.contains(mode) ? .orange : .secondary) {
                        ShortcutRecorder(mode: mode, store: store, tap: tap, recording: $recording)
                    }
                }
            } footer: {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Değiştirmek için kısayola tıkla. Panel açıkken ⇧ geri gider, Esc iptal eder. Kısayolda ⌘, ⌥ ya da ⌃ olmalı.")
                        .foregroundStyle(.secondary)
                    if !store.settings.shortcutChoices.isEmpty {
                        Button("Varsayılanlara dön") {
                            stopRecording()
                            store.settings.shortcutChoices = [:]
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var windows: some View {
        Form {
            Section("Penceresi olmayan uygulamalar") {
                placement("macwindow.on.rectangle", .blue, "Pencere modunda", $store.settings.windowlessInWindowMode)
                placement("square.grid.2x2.fill", .orange, "Uygulama modunda", $store.settings.windowlessInAppMode)
            }
            Section("Pencere modları") {
                placement("minus.rectangle.fill", .yellow, "Simge durumundaki pencereler", $store.settings.minimized)
                placement("eye.slash.fill", .gray, "Gizli uygulamaların pencereleri", $store.settings.hidden)
                IconRow(symbol: "rectangle.split.3x1.fill", color: .purple, title: "Masaüstleri",
                        detail: PrivateAPI.spacesAvailable ? nil : "Bu macOS sürümünde diğer masaüstlerindeki pencereler listelenemiyor.") {
                    Picker("Masaüstleri", selection: $store.settings.spaces) {
                        Text("Tümü").tag(SpaceScope.all)
                        Text("Yalnızca görünen").tag(SpaceScope.visible)
                    }
                    .labelsHidden()
                    .disabled(!PrivateAPI.spacesAvailable)
                }
            }
        }
    }

    private func placement(_ symbol: String, _ color: Color, _ title: String, _ value: Binding<Placement>) -> some View {
        IconRow(symbol: symbol, color: color, title: title) {
            Picker(title, selection: value) {
                Text("Gösterme").tag(Placement.hide)
                Text("Son kullanım sırasıyla").tag(Placement.recent)
                Text("Sonda göster").tag(Placement.end)
            }
            .labelsHidden()
        }
    }

    private var appearance: some View {
        Form {
            Section("Önizleme boyutu") {
                PreviewSizePicker(selection: $store.settings.previewSize)
            }
            Section("Cam") {
                HStack(spacing: 10) {
                    IconTile(symbol: "drop.fill", color: .cyan, side: 26)
                    Text("Matlık")
                    Slider(value: $store.settings.glassFrost, in: 0...1) {
                        Text("Matlık")
                    } minimumValueLabel: {
                        Text("Saydam").foregroundStyle(.secondary)
                    } maximumValueLabel: {
                        Text("Mat").foregroundStyle(.secondary)
                    }
                    .labelsHidden()
                    .padding(.leading, 12)
                }
                .padding(.vertical, 2)
            }
        }
    }
}

private extension Mode {
    var name: String {
        switch self {
        case .windows: "Pencereler"
        case .activeApp: "Aktif uygulamanın pencereleri"
        case .apps: "Uygulamalar"
        }
    }

    var detail: String {
        switch self {
        case .windows: "Tüm uygulamaların pencereleri, önizlemeli"
        case .activeApp: "Yalnızca öndeki uygulama, önizlemeli"
        case .apps: "Uygulama başına bir ikon"
        }
    }

    var symbol: String {
        switch self {
        case .windows: "macwindow.on.rectangle"
        case .activeApp: "macwindow"
        case .apps: "square.grid.2x2.fill"
        }
    }

    var color: Color {
        switch self {
        case .windows: .blue
        case .activeApp: .teal
        case .apps: .orange
        }
    }
}
