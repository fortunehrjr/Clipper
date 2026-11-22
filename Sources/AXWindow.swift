import AppKit
import ApplicationServices

// Private but long-stable API used by most window managers to map an AX window to its CGWindowID.
@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError

/// A thin, friendly wrapper around another app's window, driven through the Accessibility API.
struct AXWindow {
    let element: AXUIElement
    let pid: pid_t

    // MARK: Finding windows

    static func focused() -> AXWindow? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != getpid() else { return nil }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(axApp, 0.5)
        if let win: AXUIElement = copy(axApp, kAXFocusedWindowAttribute) {
            return AXWindow(element: win, pid: app.processIdentifier)
        }
        if let win: AXUIElement = copy(axApp, kAXMainWindowAttribute) {
            return AXWindow(element: win, pid: app.processIdentifier)
        }
        return nil
    }

    /// The window under a point in global (top-left origin) coordinates.
    static func at(_ point: CGPoint) -> AXWindow? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.25)
        var hit: AXUIElement?
        if AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success, let hit {
            var pid: pid_t = 0
            AXUIElementGetPid(hit, &pid)
            if pid != getpid() {
                if role(of: hit) == kAXWindowRole as String { return AXWindow(element: hit, pid: pid) }
                if let win: AXUIElement = copy(hit, kAXWindowAttribute) { return AXWindow(element: win, pid: pid) }
            }
        }
        // Fallback: ask the window server who is on top at this point.
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        for info in list {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(),
                  let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds),
                  rect.contains(point) else { continue }
            return find(pid: pid, id: id)
        }
        return nil
    }

    static func find(pid: pid_t, id: CGWindowID) -> AXWindow? {
        let axApp = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(axApp, 0.25)
        guard let windows: [AXUIElement] = copy(axApp, kAXWindowsAttribute) else { return nil }
        for w in windows {
            let candidate = AXWindow(element: w, pid: pid)
            if candidate.windowID == id { return candidate }
        }
        return nil
    }

    // MARK: Properties

    var windowID: CGWindowID? {
        var id: CGWindowID = 0
        return _AXUIElementGetWindow(element, &id) == .success && id != 0 ? id : nil
    }

    var title: String { (AXWindow.copy(element, kAXTitleAttribute) as String?) ?? "" }
    var appName: String { NSRunningApplication(processIdentifier: pid)?.localizedName ?? "App" }
    var appIcon: NSImage? { NSRunningApplication(processIdentifier: pid)?.icon }

    var isFullScreen: Bool { (AXWindow.copy(element, "AXFullScreen") as Bool?) ?? false }

    var isStandard: Bool {
        guard AXWindow.role(of: element) == kAXWindowRole as String else { return false }
        let sub: String? = AXWindow.copy(element, kAXSubroleAttribute)
        return sub == nil || sub == kAXStandardWindowSubrole as String || sub == kAXDialogSubrole as String
    }

    var position: CGPoint? {
        guard let v: AXValue = AXWindow.copy(element, kAXPositionAttribute) else { return nil }
        var p = CGPoint.zero
        return AXValueGetValue(v, .cgPoint, &p) ? p : nil
    }

    var size: CGSize? {
        guard let v: AXValue = AXWindow.copy(element, kAXSizeAttribute) else { return nil }
        var s = CGSize.zero
        return AXValueGetValue(v, .cgSize, &s) ? s : nil
    }

    var frame: CGRect? {
        guard let p = position, let s = size else { return nil }
        return CGRect(origin: p, size: s)
    }

    // MARK: Moving

    func setPosition(_ p: CGPoint) {
        var p = p
        if let v = AXValueCreate(.cgPoint, &p) { AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, v) }
    }

    func setSize(_ s: CGSize) {
        var s = s
        if let v = AXValueCreate(.cgSize, &s) { AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, v) }
    }

    /// Size → position → size, so the window isn't clamped by the screen edge mid-move.
    func setFrame(_ r: CGRect) {
        let app = AXUIElementCreateApplication(pid)
        let enhanced = "AXEnhancedUserInterface" as CFString
        let wasEnhanced = (AXWindow.copy(app, enhanced as String) as Bool?) ?? false
        if wasEnhanced { AXUIElementSetAttributeValue(app, enhanced, kCFBooleanFalse) }
        setSize(r.size)
        setPosition(r.origin)
        setSize(r.size)
        if wasEnhanced { AXUIElementSetAttributeValue(app, enhanced, kCFBooleanTrue) }
    }

    /// Lightweight version for live updates while the mouse is down.
    func setFrameLive(_ r: CGRect) {
        setPosition(r.origin)
        setSize(r.size)
    }

    // MARK: Helpers

    static func copy<T>(_ element: AXUIElement, _ attribute: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? T
    }

    static func role(of element: AXUIElement) -> String? { copy(element, kAXRoleAttribute) }
}

extension CGRect {
    func isClose(to other: CGRect, tolerance t: CGFloat = 12) -> Bool {
        abs(minX - other.minX) <= t && abs(minY - other.minY) <= t &&
        abs(width - other.width) <= t && abs(height - other.height) <= t
    }
}

/// Converts between AppKit (bottom-left origin) and Accessibility / CoreGraphics (top-left origin) space.
enum Screens {
    static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    static func flip(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }

    static func flip(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: primaryHeight - p.y) }

    static func visible(_ screen: NSScreen) -> CGRect { flip(screen.visibleFrame) }

    static func screen(containing axRect: CGRect) -> NSScreen {
        var best: NSScreen = NSScreen.main ?? NSScreen.screens[0]
        var bestArea: CGFloat = -1
        for s in NSScreen.screens {
            let i = flip(s.frame).intersection(axRect)
            let area = i.isNull ? 0 : i.width * i.height
            if area > bestArea { bestArea = area; best = s }
        }
        return best
    }

    static var underMouse: NSScreen {
        let p = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens[0]
    }
}
