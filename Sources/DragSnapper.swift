import AppKit

/// Watches mouse drags system-wide to provide edge snapping and linked resizing.
@MainActor
final class DragSnapper {
    static let shared = DragSnapper()

    private enum Mode { case undecided, moving, resizing, ignored }
    private enum Edge { case left, right, top, bottom }

    private struct Neighbor {
        let window: AXWindow
        let frame: CGRect
        let edge: Edge
        let gap: CGFloat
    }

    private var monitor: Any?
    private var tracking = false
    private var resolved = false
    private var mode: Mode = .ignored
    private var downPoint: CGPoint = .zero
    private var window: AXWindow?
    private var windowID: CGWindowID?
    private var startFrame: CGRect = .zero
    private var preDragFrame: CGRect?
    private var lastTick: TimeInterval = 0
    private var zone: (layout: Layout, screen: NSScreen)?
    private var neighbors: [Neighbor] = []
    private let preview = SnapPreview()

    var isRunning: Bool { monitor != nil }

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
            let type = event.type
            MainActor.assumeIsolated { self?.handle(type) }
        }
    }

    private func handle(_ type: NSEvent.EventType) {
        switch type {
        case .leftMouseDown:
            reset()
            tracking = true
            downPoint = Screens.flip(NSEvent.mouseLocation)
        case .leftMouseDragged:
            if tracking { dragged() }
        case .leftMouseUp:
            finish()
        default: break
        }
    }

    private func reset() {
        tracking = false; resolved = false; mode = .ignored
        window = nil; windowID = nil; zone = nil; neighbors = []; preDragFrame = nil
    }

    private func dragged() {
        if !resolved {
            resolved = true
            guard let w = AXWindow.at(downPoint), w.isStandard, let f = w.frame else { mode = .ignored; return }
            window = w; windowID = w.windowID; startFrame = f; mode = .undecided
            return
        }
        guard mode != .ignored, let w = window else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastTick > 1.0 / 90.0 else { return }
        lastTick = now
        guard let f = w.frame else { return }

        if mode == .undecided {
            let resized = abs(f.width - startFrame.width) > 1 || abs(f.height - startFrame.height) > 1
            let moved = abs(f.minX - startFrame.minX) > 1 || abs(f.minY - startFrame.minY) > 1
            let locked = LockManager.shared.isLocked(w)
            if resized {
                mode = locked ? .ignored : .resizing
                if mode == .resizing, Prefs.flag(Prefs.linkedResize) { neighbors = findNeighbors() }
            } else if moved {
                if locked { mode = .ignored; HUD.shared.show(symbol: "lock.fill", text: "This window is locked"); return }
                mode = .moving
                beginMove(w, frame: f)
            } else { return }
        }

        switch mode {
        case .moving: updateZone()
        case .resizing: updateNeighbors(with: f, live: true)
        default: break
        }
    }

    private func finish() {
        defer { preview.hide(); reset() }
        guard let w = window else { return }
        switch mode {
        case .moving:
            if let zone {
                WindowManager.shared.snap(w, to: zone.layout, on: zone.screen, preDragFrame: preDragFrame ?? startFrame)
            }
        case .resizing:
            if let f = w.frame { updateNeighbors(with: f, live: false) }
            if let id = windowID { WindowManager.shared.forget(id) }
        default: break
        }
    }

    // MARK: Moving

    private func beginMove(_ w: AXWindow, frame f: CGRect) {
        guard Prefs.flag(Prefs.unsnapOnDrag), let id = windowID,
              let size = WindowManager.shared.unsnapSize(for: id, currentFrame: f) else { return }
        let cursor = Screens.flip(NSEvent.mouseLocation)
        let ratio = max(0, min(1, (cursor.x - f.minX) / max(f.width, 1)))
        let origin = CGPoint(x: (cursor.x - ratio * size.width).rounded(), y: f.minY)
        w.setSize(size)
        w.setPosition(origin)
        preDragFrame = CGRect(origin: origin, size: size)
    }

    private func updateZone() {
        guard Prefs.flag(Prefs.dragToSnap) else { return }
        let newZone = Self.zone(at: NSEvent.mouseLocation)
        if newZone?.layout != zone?.layout || newZone?.screen != zone?.screen {
            zone = newZone
            if let z = newZone {
                preview.show(z.layout.rect(in: Screens.visible(z.screen), gap: Prefs.gapValue))
                if Prefs.flag(Prefs.haptics) { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
            } else {
                preview.hide()
            }
        }
    }

    private static func zone(at p: NSPoint) -> (layout: Layout, screen: NSScreen)? {
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(p, $0.frame, false) }) else { return nil }
        let f = screen.frame
        let edge: CGFloat = 4
        let corner = min(160, f.height / 5)
        let left = p.x <= f.minX + edge, right = p.x >= f.maxX - edge - 1
        let top = p.y >= f.maxY - edge - 1, bottom = p.y <= f.minY + edge
        let nearTop = p.y >= f.maxY - corner, nearBottom = p.y <= f.minY + corner
        let nearLeft = p.x <= f.minX + corner, nearRight = p.x >= f.maxX - corner

        if left { return (nearTop ? .topLeft : nearBottom ? .bottomLeft : .leftHalf, screen) }
        if right { return (nearTop ? .topRight : nearBottom ? .bottomRight : .rightHalf, screen) }
        if top { return (nearLeft ? .topLeft : nearRight ? .topRight : .maximize, screen) }
        if bottom, nearLeft { return (.bottomLeft, screen) }
        if bottom, nearRight { return (.bottomRight, screen) }
        return nil
    }

    // MARK: Linked resizing

    private func findNeighbors() -> [Neighbor] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return [] }
        let s = startFrame
        let tolerance = Prefs.gapValue + 10
        var result: [Neighbor] = []

        for info in list {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  let id = info[kCGWindowNumber as String] as? CGWindowID, id != windowID,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(),
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: bounds),
                  r.width > 100, r.height > 80 else { continue }

            let overlapY = min(r.maxY, s.maxY) - max(r.minY, s.minY)
            let overlapX = min(r.maxX, s.maxX) - max(r.minX, s.minX)
            let vertical = overlapY > min(r.height, s.height) * 0.5
            let horizontal = overlapX > min(r.width, s.width) * 0.5

            var match: (Edge, CGFloat)?
            if vertical, abs(r.minX - s.maxX) <= tolerance { match = (.right, r.minX - s.maxX) }
            else if vertical, abs(s.minX - r.maxX) <= tolerance { match = (.left, s.minX - r.maxX) }
            else if horizontal, abs(r.minY - s.maxY) <= tolerance { match = (.bottom, r.minY - s.maxY) }
            else if horizontal, abs(s.minY - r.maxY) <= tolerance { match = (.top, s.minY - r.maxY) }
            guard let (edge, gap) = match else { continue }

            // The list is front-to-back: windows hidden behind an existing neighbor stay put.
            guard !result.contains(where: { $0.edge == edge && $0.frame.intersects(r) }),
                  let w = AXWindow.find(pid: pid, id: id),
                  !LockManager.shared.isLocked(w) else { continue }
            result.append(Neighbor(window: w, frame: r, edge: edge, gap: gap))
        }
        return result
    }

    private func updateNeighbors(with f: CGRect, live: Bool) {
        for n in neighbors {
            var nf = n.frame
            switch n.edge {
            case .right:
                guard abs(f.maxX - startFrame.maxX) > 0.5 else { continue }
                nf.origin.x = f.maxX + n.gap
                nf.size.width = n.frame.maxX - nf.origin.x
            case .left:
                guard abs(f.minX - startFrame.minX) > 0.5 else { continue }
                nf.size.width = (f.minX - n.gap) - n.frame.minX
            case .bottom:
                guard abs(f.maxY - startFrame.maxY) > 0.5 else { continue }
                nf.origin.y = f.maxY + n.gap
                nf.size.height = n.frame.maxY - nf.origin.y
            case .top:
                guard abs(f.minY - startFrame.minY) > 0.5 else { continue }
                nf.size.height = (f.minY - n.gap) - n.frame.minY
            }
            guard nf.width >= 160, nf.height >= 100 else { continue }
            if live { n.window.setFrameLive(nf) } else { n.window.setFrame(nf) }
            if let id = n.window.windowID { WindowManager.shared.forget(id) }
        }
    }
}

/// The soft, translucent rectangle that shows where a window will land.
@MainActor
final class SnapPreview {
    private let panel: NSPanel
    private var visible = false

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]

        let radius: CGFloat = 14
        let blur = NSVisualEffectView()
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.maskImage = .roundedMask(radius: radius)
        blur.autoresizingMask = [.width, .height]

        let tint = NSView()
        tint.wantsLayer = true
        tint.layer?.cornerRadius = radius
        tint.layer?.cornerCurve = .continuous
        tint.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.16).cgColor
        tint.layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.65).cgColor
        tint.layer?.borderWidth = 2
        tint.autoresizingMask = [.width, .height]

        let container = NSView()
        container.addSubview(blur)
        container.addSubview(tint)
        panel.contentView = container
    }

    func show(_ axRect: CGRect) {
        let target = Screens.flip(axRect)
        if !visible {
            visible = true
            panel.setFrame(target.insetBy(dx: target.width * 0.03, dy: target.height * 0.03), display: false)
            panel.contentView?.subviews.forEach { $0.frame = panel.contentView!.bounds }
            panel.alphaValue = 0
            panel.orderFrontRegardless()
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(target, display: true)
            panel.animator().alphaValue = 1
        }
    }

    func hide() {
        guard visible else { return }
        visible = false
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.15
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.visible else { return }
                self.panel.orderOut(nil)
            }
        })
    }
}

extension NSImage {
    static func roundedMask(radius r: CGFloat) -> NSImage {
        let edge = 2 * r + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.set()
            NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
        image.resizingMode = .stretch
        return image
    }
}
