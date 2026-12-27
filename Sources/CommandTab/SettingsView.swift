import CommandTabCore
import SwiftUI

struct SettingsView: View {
    private enum Page: CaseIterable {
        case general, shortcuts, windows, appearance

        var title: String {
            switch self {
            case .general: L("General")
            case .shortcuts: L("Shortcuts")
            case .windows: L("Windows")
            case .appearance: L("Appearance")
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
                    Text(L("Switch windows fast")).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            if status.altTabIsRunning {
                Section {
                    IconRow(symbol: "exclamationmark.triangle.fill", color: .orange, title: L("AltTab is running"),
                            detail: L("Both use the same shortcuts. Quit AltTab.")) { EmptyView() }
                }
            }
            Section {
                IconRow(symbol: "power", color: .green, title: L("Open at login"),
                        detail: status.loginNeedsApproval ? L("Approve it in System Settings > General > Login Items.") : nil) {
                    Toggle(L("Open at login"), isOn: Binding(get: { status.opensAtLogin }, set: { status.setOpensAtLogin($0) })).labelsHidden()
                }
                IconRow(symbol: "menubar.rectangle", color: .blue, title: L("Show in menu bar"),
                        detail: L("When off, open the app again to see settings.")) {
                    Toggle(L("Show in menu bar"), isOn: $showsMenuIcon).labelsHidden()
                }
                IconRow(symbol: "globe", color: .indigo, title: L("Language")) {
                    Picker(L("Language"), selection: Binding(get: { Localizer.shared.choice }, set: Localizer.shared.choose)) {
                        Text(L("System default")).tag(String?.none)
                        Divider()
                        ForEach(Localizer.shared.languages, id: \.code) { Text($0.name).tag(String?.some($0.code)) }
                    }
                    .labelsHidden()
                }
            }
            Section(L("Permissions")) {
                permission("accessibility", .blue, SystemStatus.accessibilityName, SystemStatus.accessibilityHelp,
                           status.accessibility, status.requestAccessibility)
                permission("record.circle", .red, L("Screen & System Audio Recording"),
                           status.screenRecording ? L("Only for previews, and only while the switcher is open.")
                               : L("Only for previews. Reopen the app after allowing it."),
                           status.screenRecording, status.requestScreenRecording)
            }
        }
    }

    private func permission(_ symbol: String, _ color: Color, _ name: String, _ detail: String, _ isGranted: Bool, _ request: @escaping () -> Void) -> some View {
        IconRow(symbol: symbol, color: color, title: name, detail: detail) {
            if isGranted {
                Label(L("Allowed"), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Button(L("Allow…"), action: request)
            }
        }
    }

    private var shortcuts: some View {
        let conflicts = store.settings.conflicts(isISO: tap.isISO)
        return Form {
            Section {
                ForEach(Mode.allCases, id: \.self) { mode in
                    IconRow(symbol: mode.symbol, color: mode.color, title: mode.name,
                            detail: conflicts.contains(mode) ? L("This shortcut conflicts with another one.") : mode.detail,
                            detailStyle: conflicts.contains(mode) ? .orange : .secondary) {
                        ShortcutRecorder(mode: mode, store: store, tap: tap, recording: $recording)
                    }
                }
            } footer: {
                VStack(alignment: .leading, spacing: 10) {
                    Text(L("Click a shortcut to change it. While the switcher is open, ⇧ goes back and Esc cancels. A shortcut needs ⌘, ⌥ or ⌃."))
                        .foregroundStyle(.secondary)
                    if !store.settings.shortcutChoices.isEmpty {
                        Button(L("Restore Defaults")) {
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
            Section(L("Apps without windows")) {
                placement("macwindow.on.rectangle", .blue, L("In window mode"), $store.settings.windowlessInWindowMode)
                placement("square.grid.2x2.fill", .orange, L("In app mode"), $store.settings.windowlessInAppMode)
            }
            Section(L("Window modes")) {
                placement("minus.rectangle.fill", .yellow, L("Minimized windows"), $store.settings.minimized)
                placement("eye.slash.fill", .gray, L("Windows of hidden apps"), $store.settings.hidden)
                IconRow(symbol: "rectangle.split.3x1.fill", color: .purple, title: L("Spaces"),
                        detail: PrivateAPI.spacesAvailable ? nil : L("Windows on other Spaces cannot be listed on this version of macOS.")) {
                    Picker(L("Spaces"), selection: $store.settings.spaces) {
                        Text(L("All")).tag(SpaceScope.all)
                        Text(L("Visible only")).tag(SpaceScope.visible)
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
                Text(L("Don't show")).tag(Placement.hide)
                Text(L("By recent use")).tag(Placement.recent)
                Text(L("At the end")).tag(Placement.end)
            }
            .labelsHidden()
        }
    }

    private var appearance: some View {
        Form {
            Section(L("Preview size")) {
                PreviewSizePicker(selection: $store.settings.previewSize)
            }
            Section(L("Glass")) {
                HStack(spacing: 10) {
                    IconTile(symbol: "drop.fill", color: .cyan, side: 26)
                    Text(L("Frost"))
                    Slider(value: $store.settings.glassFrost, in: 0...1) {
                        Text(L("Frost"))
                    } minimumValueLabel: {
                        Text(L("Clear")).foregroundStyle(.secondary)
                    } maximumValueLabel: {
                        Text(L("Frosted")).foregroundStyle(.secondary)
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
        case .windows: L("Windows")
        case .activeApp: L("Windows of the active app")
        case .apps: L("Apps")
        }
    }

    var detail: String {
        switch self {
        case .windows: L("Windows of all apps, with previews")
        case .activeApp: L("Only the front app, with previews")
        case .apps: L("One icon per app")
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
