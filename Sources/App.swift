import AppKit
import SwiftUI
import ApplicationServices

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    private var menu: MenuController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Prefs.register()
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
            Snapshot.run(to: CommandLine.arguments[i + 1])
            return
        }
        menu = MenuController()
        Shortcuts.apply()

        PermissionMonitor.shared.onGranted = { DragSnapper.shared.start() }
        PermissionMonitor.shared.start()
        if Permissions.isTrusted {
            DragSnapper.shared.start()
            if !Prefs.flag(Prefs.tutorialSeen) { WindowCoordinator.shared.showTutorial() }
        } else {
            WindowCoordinator.shared.showOnboarding()
        }

        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            let pid = app.processIdentifier
            MainActor.assumeIsolated { LockManager.shared.appTerminated(pid) }
        }
    }

    /// Opening Clipper again from Finder or Spotlight shows Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        WindowCoordinator.shared.showSettings()
        return false
    }
}

enum Permissions {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    static func requestAndOpenSettings() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// A stale entry from an older build of Clipper can look "on" but not apply to this one.
    /// Clear only Clipper's entry, then ask again so the current build is the one listed.
    static func resetAndRequest() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        task.arguments = ["reset", "Accessibility", Bundle.main.bundleIdentifier ?? "app.clipper.Clipper"]
        try? task.run()
        task.waitUntilExit()
        requestAndOpenSettings()
    }
}

@MainActor
final class PermissionMonitor: ObservableObject {
    static let shared = PermissionMonitor()
    @Published private(set) var trusted = Permissions.isTrusted
    var onGranted: (() -> Void)?
    private var timer: Timer?

    /// Polls only while Accessibility access is missing; once granted, the timer stops
    /// so Clipper sits at zero wake-ups when idle.
    func start() {
        guard !Permissions.isTrusted, timer == nil else { return }
        let t = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func check() {
        let now = Permissions.isTrusted
        if now { timer?.invalidate(); timer = nil }
        guard now != trusted else { return }
        trusted = now
        if now { onGranted?() }
    }
}

@MainActor
final class WindowCoordinator: NSObject, NSWindowDelegate {
    static let shared = WindowCoordinator()

    private var settingsWindow: NSWindow?
    private var tabs: NSTabViewController?
    private var onboardingWindow: NSWindow?

    func showSettings(tab: Int = 0) {
        if settingsWindow == nil {
            let tabs = NSTabViewController()
            tabs.tabStyle = .toolbar
            func add<V: View>(_ view: V, _ label: String, _ symbol: String) {
                let host = NSHostingController(rootView: view)
                host.sizingOptions = .preferredContentSize
                let item = NSTabViewItem(viewController: host)
                item.label = label
                item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
                tabs.addTabViewItem(item)
            }
            add(GeneralSettings(), "General", "gearshape")
            add(SnappingSettings(), "Snapping", "rectangle.split.2x1")
            add(ShortcutSettings(), "Shortcuts", "command")
            add(LockedSettings(), "Locked", "lock")

            let window = NSWindow(contentViewController: tabs)
            window.styleMask = [.titled, .closable]
            window.toolbarStyle = .preference
            window.isReleasedWhenClosed = false
            window.center()
            window.setFrameAutosaveName("ClipperSettings")
            self.tabs = tabs
            settingsWindow = window
        }
        tabs?.selectedTabViewItemIndex = tab
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func showOnboarding() {
        if onboardingWindow == nil {
            let host = NSHostingController(rootView: OnboardingView { [weak self] in
                UserDefaults.standard.set(true, forKey: Prefs.onboarded)
                self?.onboardingWindow?.close()
                self?.showTutorial()
            })
            host.sizingOptions = .preferredContentSize
            let window = NSWindow(contentViewController: host)
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.title = "Welcome to Clipper"
            window.center()
            onboardingWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        onboardingWindow?.makeKeyAndOrderFront(nil)
    }

    private var tutorialWindow: NSWindow?

    func showTutorial() {
        tutorialWindow?.close()
        let host = NSHostingController(rootView: TutorialView { [weak self] in
            UserDefaults.standard.set(true, forKey: Prefs.tutorialSeen)
            self?.tutorialWindow?.close()
        })
        host.sizingOptions = .preferredContentSize
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.title = "Clipper Tour"
        window.center()
        tutorialWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        let credits = NSAttributedString(
            string: "Snap, resize and lock your windows.\nInspired by the humble clothes peg on the line.",
            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor,
                         .paragraphStyle: { let p = NSMutableParagraphStyle(); p.alignment = .center; return p }()])
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }
}
