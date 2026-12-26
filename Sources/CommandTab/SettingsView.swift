import CommandTabCore
import SwiftUI

struct SettingsView: View {
    @Bindable var store: SettingsStore
    let status: SystemStatus
    let tap: EventTap
    @AppStorage(StatusItem.visibleKey) private var showsMenuIcon = true
    @State private var recording: Mode?

    var body: some View {
        TabView {
            Tab("Genel", systemImage: "gearshape") { general }
            Tab("Kısayollar", systemImage: "keyboard") { shortcuts }
            Tab("Pencereler", systemImage: "macwindow.on.rectangle") { windows }
            Tab("Görünüm", systemImage: "photo") { appearance }
        }
        .formStyle(.grouped)
        .padding(.top, 12)
        .frame(width: 540, height: 440)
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

    private func stopRecording() {
        tap.record(nil)
        recording = nil
    }

    private var general: some View {
        Form {
            if status.altTabIsRunning {
                Label("AltTab açık. İkisi aynı kısayolları kullanır, AltTab'dan çık.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
            Section {
                Toggle("Girişte başlat", isOn: Binding(get: { status.opensAtLogin }, set: { status.setOpensAtLogin($0) }))
                if status.loginNeedsApproval {
                    Text("Sistem Ayarları > Genel > Giriş Öğeleri bölümünden onayla.").font(.callout).foregroundStyle(.secondary)
                }
                Toggle(isOn: $showsMenuIcon) {
                    Text("Menü çubuğunda göster")
                    Text("Kapalıyken ayarlar için uygulamayı yeniden aç.")
                }
            }
            Section("İzinler") {
                permission("Erişilebilirlik", "Pencereleri görmek ve kısayollar için gerekli.", status.accessibility, status.requestAccessibility)
                permission("Ekran Kaydı", "Yalnızca önizlemeler için. Panel kapalıyken kullanılmaz. İzin verdikten sonra uygulamayı yeniden aç.",
                           status.screenRecording, status.requestScreenRecording)
            }
        }
    }

    private func permission(_ name: String, _ detail: String, _ isGranted: Bool, _ request: @escaping () -> Void) -> some View {
        LabeledContent {
            if isGranted {
                Label("Verildi", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Button("İzin ver…", action: request)
            }
        } label: {
            Text(name)
            Text(detail)
        }
    }

    private var shortcuts: some View {
        let conflicts = store.settings.conflicts(isISO: tap.isISO)
        return Form {
            Section {
                ForEach(Mode.allCases, id: \.self) { mode in
                    LabeledContent {
                        ShortcutRecorder(mode: mode, store: store, tap: tap, recording: $recording)
                    } label: {
                        Text(mode.name)
                        if conflicts.contains(mode) {
                            Text("Bu kısayol başka bir satırla çakışıyor.").foregroundStyle(.orange)
                        } else {
                            Text(mode.detail)
                        }
                    }
                }
            } footer: {
                Text("Panel açıkken Shift geri gider, Esc iptal eder. Kısayolda ⌘, ⌥ ya da ⌃ olmalı.")
            }
        }
        .onDisappear(perform: stopRecording)
    }

    private var windows: some View {
        Form {
            Section {
                placement("Pencere modunda", $store.settings.windowlessInWindowMode)
                placement("Uygulama modunda", $store.settings.windowlessInAppMode)
            } header: {
                Text("Penceresi olmayan uygulamalar")
            }
            Section("Pencere modları") {
                placement("Simge durumundaki pencereler", $store.settings.minimized)
                placement("Gizli uygulamaların pencereleri", $store.settings.hidden)
                Picker("Masaüstleri", selection: $store.settings.spaces) {
                    Text("Tümü").tag(SpaceScope.all)
                    Text("Yalnızca görünen").tag(SpaceScope.visible)
                }
                .disabled(!PrivateAPI.spacesAvailable)
                if !PrivateAPI.spacesAvailable {
                    Text("Bu macOS sürümünde diğer masaüstlerindeki pencereler listelenemiyor.").font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func placement(_ title: String, _ value: Binding<Placement>) -> some View {
        Picker(title, selection: value) {
            Text("Gösterme").tag(Placement.hide)
            Text("Son kullanım sırasıyla").tag(Placement.recent)
            Text("Sonda göster").tag(Placement.end)
        }
    }

    private var appearance: some View {
        Form {
            Picker("Önizleme boyutu", selection: $store.settings.previewSize) {
                Text("Küçük").tag(PreviewSize.small)
                Text("Orta").tag(PreviewSize.medium)
                Text("Büyük").tag(PreviewSize.large)
            }
            .pickerStyle(.segmented)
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
}
