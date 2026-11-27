import SwiftUI
import ServiceManagement

private let settingsWidth: CGFloat = 520

struct GeneralSettings: View {
    @AppStorage(Prefs.showHUD) private var showHUD = true
    @AppStorage(Prefs.haptics) private var haptics = true
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @ObservedObject private var permissions = PermissionMonitor.shared

    var body: some View {
        Form {
            Section {
                Toggle("Open Clipper at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        do { try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() }
                        catch { launchAtLogin = SMAppService.mainApp.status == .enabled }
                    }
                Toggle(isOn: $showHUD) {
                    Text("Show confirmations")
                    Text("A small bubble when you lock, unlock or bump into a locked window.")
                }
                Toggle(isOn: $haptics) {
                    Text("Haptic feedback")
                    Text("A gentle tap on the trackpad when a window reaches a snap area.")
                }
            }

            Section("Permissions") {
                LabeledContent {
                    if permissions.trusted {
                        Label("Allowed", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        HStack {
                            Button("Reset") { Permissions.resetAndRequest() }
                            Button("Allow…") { Permissions.requestAndOpenSettings() }
                        }
                    }
                } label: {
                    Text("Accessibility")
                    Text("Lets Clipper move and resize windows of other apps.")
                }
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(width: settingsWidth, height: 290)
    }
}

struct SnappingSettings: View {
    @AppStorage(Prefs.dragToSnap) private var dragToSnap = true
    @AppStorage(Prefs.linkedResize) private var linkedResize = true
    @AppStorage(Prefs.unsnapOnDrag) private var unsnapOnDrag = true
    @AppStorage(Prefs.cycleSizes) private var cycleSizes = true
    @AppStorage(Prefs.gap) private var gap = 6.0

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $dragToSnap) {
                    Text("Drag windows to screen edges to snap")
                    Text("Left or right edge for halves, corners for quarters, top to fill the screen.")
                }
                Toggle(isOn: $unsnapOnDrag) {
                    Text("Restore size when dragging a snapped window away")
                }
                Toggle(isOn: $cycleSizes) {
                    Text("Repeat a shortcut to cycle sizes")
                    Text("Press ⌃⌥← again for two thirds, then one third.")
                }
            }

            Section {
                Toggle(isOn: $linkedResize) {
                    Text("Resize side‑by‑side windows together")
                    Text("Drag the edge between two windows and both follow, like a shared divider.")
                }
            }

            Section {
                LabeledContent("Space between windows") {
                    HStack {
                        Slider(value: $gap, in: 0...24, step: 2)
                            .frame(width: 180)
                        Text("\(Int(gap)) pt")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 40, alignment: .trailing)
                    }
                }
            }

            Section {
                LabeledContent {
                    Button("Open Desktop & Dock…") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                } label: {
                    Text("macOS window tiling")
                    Text("If you see two previews while dragging, turn off “Drag windows to screen edges to tile” in Desktop & Dock.")
                }
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(width: settingsWidth, height: 384)
    }
}

struct ShortcutSettings: View {
    @AppStorage(Prefs.shortcutsEnabled) private var enabled = true

    private let groups: [(String, [Layout])] = [
        ("Halves", [.leftHalf, .rightHalf, .topHalf, .bottomHalf]),
        ("Quarters", [.topLeft, .topRight, .bottomLeft, .bottomRight]),
        ("Thirds", [.leftThird, .centerThird, .rightThird, .leftTwoThirds, .rightTwoThirds]),
        ("Window", [.maximize, .center, .restore]),
    ]

    var body: some View {
        Form {
            Section {
                Toggle("Enable keyboard shortcuts", isOn: $enabled)
                    .onChange(of: enabled) { _, _ in Shortcuts.apply() }
            }
            ForEach(groups, id: \.0) { group in
                Section(group.0) {
                    ForEach(group.1) { layout in
                        row(layout.title, Shortcuts.shortcut(for: .layout(layout)))
                    }
                }
            }
            Section("More") {
                row("Lock / Unlock Window", Shortcuts.shortcut(for: .toggleLock))
                row("Lock & Keep on Top", Shortcuts.shortcut(for: .toggleOnTop))
                row("Next Display", Shortcuts.shortcut(for: .nextDisplay))
                row("Previous Display", Shortcuts.shortcut(for: .previousDisplay))
            }
        }
        .formStyle(.grouped)
        .disabled(!enabled)
        .frame(width: settingsWidth, height: 560)
    }

    private func row(_ title: String, _ shortcut: Shortcut?) -> some View {
        LabeledContent(title) {
            if let shortcut { Keycaps(text: shortcut.display) }
        }
    }
}

private struct Keycaps: View {
    let text: String
    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(text.enumerated()), id: \.offset) { _, ch in
                Text(String(ch))
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .frame(minWidth: 20, minHeight: 20)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(.quaternary))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(.separator, lineWidth: 0.5))
            }
        }
        .foregroundStyle(.secondary)
    }
}

struct LockedSettings: View {
    @ObservedObject private var locks = LockManager.shared

    var body: some View {
        Group {
            if locks.items.isEmpty {
                ContentUnavailableView {
                    Label("No Locked Windows", systemImage: "lock.open")
                } description: {
                    Text("Click a window, then press ⌃⌥L or choose **Lock Window in Place** from the Clipper menu. It will stay exactly where it is until you unlock it. Press ⌃⌥P to lock it **and keep it on top** of other windows.")
                }
                .padding(.horizontal, 30)
            } else {
                Form {
                    Section {
                        ForEach(locks.items) { item in
                            HStack(spacing: 10) {
                                if let icon = item.icon {
                                    Image(nsImage: icon).resizable().frame(width: 28, height: 28)
                                }
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.appName)
                                    Text(item.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Toggle("On top", isOn: Binding(get: { item.onTop }, set: { locks.setOnTop(item.id, $0) }))
                                    .toggleStyle(.checkbox)
                                    .help("Keep this window visible above other windows")
                                Button("Unlock") { locks.unlock(item.id) }
                            }
                        }
                    } footer: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Spacer()
                                Button("Unlock All") { locks.unlockAll() }
                            }
                            Text("**On top** keeps a locked window visible above everything else (⌃⌥P). Click it to use it as normal. macOS asks once for Screen Recording, which Clipper uses only to show that window; nothing is saved or sent.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .formStyle(.grouped)
            }
        }
        .frame(width: settingsWidth, height: 380)
    }
}
