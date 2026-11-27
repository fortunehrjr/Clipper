import AppKit
import ApplicationServices

struct LockedWindowInfo: Identifiable {
    let id: CGWindowID
    let appName: String
    let title: String
    let icon: NSImage?
    var onTop = false
}

/// Pins windows in place. If anything moves or resizes a locked window, it glides back.
@MainActor
final class LockManager: ObservableObject {
    static let shared = LockManager()

    private struct Entry {
        let window: AXWindow
        var frame: CGRect
        var info: LockedWindowInfo
        var mirror: FloatMirror?
    }

    @Published private(set) var items: [LockedWindowInfo] = []
    private var entries: [CGWindowID: Entry] = [:] { didSet { items = entries.values.map(\.info).sorted { $0.appName < $1.appName } } }
    private var observers: [pid_t: AXObserver] = [:]
    private var pending = Set<CGWindowID>()
    private var pollTimer: Timer?
    private var lastWarning: TimeInterval = 0
    private var focusWatched = Set<pid_t>()
    private var workspaceObservers: [NSObjectProtocol] = []

    func isLocked(_ w: AXWindow) -> Bool {
        guard let id = w.windowID else { return false }
        return entries[id] != nil
    }

    func isFocusedLocked() -> Bool {
        guard Permissions.isTrusted, let w = AXWindow.focused() else { return false }
        return isLocked(w)
    }

    func toggleFocused() {
        guard Permissions.isTrusted else { WindowCoordinator.shared.showOnboarding(); return }
        guard let w = AXWindow.focused(), let id = w.windowID else { NSSound.beep(); return }
        if entries[id] != nil {
            unlock(id)
            HUD.shared.show(symbol: "lock.open.fill", text: "Unlocked")
        } else {
            lock(w, id: id)
            HUD.shared.show(symbol: "lock.fill", text: "Locked in place")
        }
    }

    private func lock(_ w: AXWindow, id: CGWindowID) {
        guard let frame = w.frame else { return }
        let title = w.title
        entries[id] = Entry(window: w, frame: frame,
                            info: LockedWindowInfo(id: id, appName: w.appName, title: title.isEmpty ? "Untitled Window" : title, icon: w.appIcon))
        guard let observer = observer(for: w.pid) else { return }
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        for n in [kAXMovedNotification, kAXResizedNotification, kAXUIElementDestroyedNotification,
                  kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification] {
            AXObserverAddNotification(observer, w.element, n as CFString, refcon)
        }
    }

    // MARK: Keep on top

    func isOnTop(_ id: CGWindowID) -> Bool { entries[id]?.info.onTop ?? false }

    func isFocusedOnTop() -> Bool {
        guard Permissions.isTrusted, let w = AXWindow.focused(), let id = w.windowID else { return false }
        return isOnTop(id)
    }

    /// ⌃⌥P: lock the focused window and keep it above other windows, or stop keeping it on top.
    func toggleOnTopFocused() {
        guard Permissions.isTrusted else { WindowCoordinator.shared.showOnboarding(); return }
        guard let w = AXWindow.focused(), let id = w.windowID else { NSSound.beep(); return }
        if isOnTop(id) {
            setOnTop(id, false)
            HUD.shared.show(symbol: "pin.slash.fill", text: "No longer on top")
            return
        }
        guard ScreenAccess.granted else {
            ScreenAccess.request()
            HUD.shared.show(symbol: "rectangle.dashed.badge.record", text: "Allow Screen Recording, then try again")
            return
        }
        if entries[id] == nil { lock(w, id: id) }
        setOnTop(id, true)
        HUD.shared.show(symbol: "pin.fill", text: "Locked and kept on top")
    }

    func setOnTop(_ id: CGWindowID, _ on: Bool) {
        guard var e = entries[id], e.info.onTop != on else { return }
        if on && !ScreenAccess.granted { ScreenAccess.request(); return }
        e.info.onTop = on
        if on {
            e.mirror = FloatMirror(window: e.window, id: id, frame: e.frame)
            watchFocus(e.window.pid)
        } else {
            e.mirror?.close()
            e.mirror = nil
        }
        entries[id] = e
        if !on { unwatchFocusIfUnused(e.window.pid) }
        installWorkspaceObservers()
        refreshMirrors()
    }

    /// Re-checks which mirrors should show. Cheap: a couple of window-server queries per pinned window.
    func refreshMirrors() {
        for e in entries.values { e.mirror?.update() }
    }

    private func refreshSoon() {
        refreshMirrors()
        // Focus can settle a moment after an app activates.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in self?.refreshMirrors() }
    }

    private func watchFocus(_ pid: pid_t) {
        guard !focusWatched.contains(pid), let observer = observer(for: pid) else { return }
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        AXObserverAddNotification(observer, AXUIElementCreateApplication(pid), kAXFocusedWindowChangedNotification as CFString, refcon)
        focusWatched.insert(pid)
    }

    private func unwatchFocusIfUnused(_ pid: pid_t) {
        guard focusWatched.contains(pid), !entries.values.contains(where: { $0.window.pid == pid && $0.info.onTop }) else { return }
        if let observer = observers[pid] {
            AXObserverRemoveNotification(observer, AXUIElementCreateApplication(pid), kAXFocusedWindowChangedNotification as CFString)
        }
        focusWatched.remove(pid)
    }

    /// App switches, Space changes and wake-ups decide when mirrors show. Only active while something is on top.
    private func installWorkspaceObservers() {
        let anyOnTop = entries.values.contains { $0.info.onTop }
        if anyOnTop, workspaceObservers.isEmpty {
            let nc = NSWorkspace.shared.notificationCenter
            for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification,
                         NSWorkspace.didHideApplicationNotification, NSWorkspace.didUnhideApplicationNotification,
                         NSWorkspace.didWakeNotification] {
                workspaceObservers.append(nc.addObserver(forName: name, object: nil, queue: .main) { _ in
                    MainActor.assumeIsolated { LockManager.shared.refreshSoon() }
                })
            }
        } else if !anyOnTop, !workspaceObservers.isEmpty {
            workspaceObservers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
            workspaceObservers.removeAll()
        }
    }

    func unlock(_ id: CGWindowID) {
        if entries[id]?.info.onTop == true { setOnTop(id, false) }
        guard let e = entries.removeValue(forKey: id) else { return }
        if let observer = observers[e.window.pid] {
            for n in [kAXMovedNotification, kAXResizedNotification, kAXUIElementDestroyedNotification,
                      kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification] {
                AXObserverRemoveNotification(observer, e.window.element, n as CFString)
            }
        }
        dropObserverIfUnused(e.window.pid)
    }

    func unlockAll() { entries.keys.forEach(unlock) }

    func appTerminated(_ pid: pid_t) {
        entries.values.filter { $0.window.pid == pid }.forEach { $0.mirror?.close() }
        entries = entries.filter { $0.value.window.pid != pid }
        focusWatched.remove(pid)
        dropObserverIfUnused(pid)
        installWorkspaceObservers()
    }

    private func dropObserverIfUnused(_ pid: pid_t) {
        guard !entries.values.contains(where: { $0.window.pid == pid }), let o = observers.removeValue(forKey: pid) else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(o), .defaultMode)
    }

    private func observer(for pid: pid_t) -> AXObserver? {
        if let o = observers[pid] { return o }
        var o: AXObserver?
        let callback: AXObserverCallback = { _, element, notification, refcon in
            guard let refcon else { return }
            let manager = Unmanaged<LockManager>.fromOpaque(refcon).takeUnretainedValue()
            let name = notification as String
            MainActor.assumeIsolated { manager.handle(element: element, notification: name) }
        }
        guard AXObserverCreate(pid, callback, &o) == .success, let o else { return nil }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(o), .defaultMode)
        observers[pid] = o
        return o
    }

    private func handle(element: AXUIElement, notification: String) {
        if notification == kAXFocusedWindowChangedNotification as String { refreshSoon(); return }
        guard let (id, _) = entries.first(where: { CFEqual($0.value.window.element, element) }) else { return }
        if notification == kAXUIElementDestroyedNotification as String { unlock(id); return }
        if notification == kAXWindowMiniaturizedNotification as String || notification == kAXWindowDeminiaturizedNotification as String {
            refreshSoon(); return
        }
        pending.insert(id)
        if NSEvent.pressedMouseButtons & 1 == 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.flush() }
        } else if pollTimer == nil {
            // Wait until the user lets go, then put it back.
            pollTimer = Timer.scheduledTimer(withTimeInterval: 0.06, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, NSEvent.pressedMouseButtons & 1 == 0 else { return }
                    self.pollTimer?.invalidate(); self.pollTimer = nil
                    self.flush()
                }
            }
        }
    }

    private func flush() {
        let ids = pending
        pending.removeAll()
        var reverted = false
        for id in ids {
            guard let e = entries[id], let f = e.window.frame, !f.isClose(to: e.frame, tolerance: 1) else { continue }
            e.window.setFrame(e.frame)
            reverted = true
        }
        let now = ProcessInfo.processInfo.systemUptime
        if reverted, now - lastWarning > 2 {
            lastWarning = now
            HUD.shared.show(symbol: "lock.fill", text: "This window is locked")
        }
    }
}
