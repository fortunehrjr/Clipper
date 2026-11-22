import AppKit

@MainActor
final class WindowManager {
    static let shared = WindowManager()

    /// Where a window was before Clipper first snapped it.
    private(set) var restoreFrames: [CGWindowID: CGRect] = [:]
    /// The frame Clipper last put a window in.
    private(set) var snappedFrames: [CGWindowID: CGRect] = [:]

    func perform(_ layout: Layout) {
        guard Permissions.isTrusted else { WindowCoordinator.shared.showOnboarding(); return }
        guard let w = AXWindow.focused() else { NSSound.beep(); return }
        snap(w, to: layout)
    }

    func snap(_ w: AXWindow, to layout: Layout, on chosenScreen: NSScreen? = nil, preDragFrame: CGRect? = nil) {
        guard let frame = w.frame, !w.isFullScreen else { return }
        if LockManager.shared.isLocked(w) {
            HUD.shared.show(symbol: "lock.fill", text: "This window is locked")
            return
        }
        let id = w.windowID
        let screen = chosenScreen ?? Screens.screen(containing: frame)
        let visible = Screens.visible(screen)
        let gap = Prefs.gapValue
        var target: CGRect

        switch layout {
        case .restore:
            guard let id, let original = restoreFrames[id] else { NSSound.beep(); return }
            restoreFrames[id] = nil
            snappedFrames[id] = nil
            w.setFrame(original)
            return
        case .center:
            let size = CGSize(width: min(frame.width, visible.width - 2 * gap),
                              height: min(frame.height, visible.height - 2 * gap))
            target = CGRect(x: (visible.midX - size.width / 2).rounded(),
                            y: (visible.midY - size.height / 2).rounded(),
                            width: size.width, height: size.height)
        default:
            var chosen = layout
            if chosenScreen == nil, Prefs.flag(Prefs.cycleSizes), let cycle = layout.cycle,
               let i = cycle.firstIndex(where: { $0.rect(in: visible, gap: gap).isClose(to: frame) }) {
                chosen = cycle[(i + 1) % cycle.count]
            }
            target = chosen.rect(in: visible, gap: gap)
        }

        if let id {
            let base = preDragFrame ?? frame
            let isAlreadySnapped = snappedFrames[id].map { $0.isClose(to: base) } ?? false
            if !isAlreadySnapped { restoreFrames[id] = base }
        }
        w.setFrame(target)
        if let id { snappedFrames[id] = w.frame ?? target }
    }

    func moveToDisplay(offset: Int) {
        guard Permissions.isTrusted else { WindowCoordinator.shared.showOnboarding(); return }
        guard NSScreen.screens.count > 1, let w = AXWindow.focused(), let f = w.frame else { NSSound.beep(); return }
        if LockManager.shared.isLocked(w) { HUD.shared.show(symbol: "lock.fill", text: "This window is locked"); return }
        let screens = NSScreen.screens.sorted { $0.frame.minX < $1.frame.minX }
        let current = Screens.screen(containing: f)
        let index = screens.firstIndex(of: current) ?? 0
        let dest = screens[(index + offset + screens.count) % screens.count]
        let a = Screens.visible(current), b = Screens.visible(dest)
        let sx = b.width / a.width, sy = b.height / a.height
        let target = CGRect(x: b.minX + (f.minX - a.minX) * sx, y: b.minY + (f.minY - a.minY) * sy,
                            width: min(f.width * sx, b.width), height: min(f.height * sy, b.height))
        w.setFrame(target.integral)
        if let id = w.windowID { snappedFrames[id] = nil }
    }

    /// Called when the user starts dragging a snapped window away: give it back its old size.
    func unsnapSize(for id: CGWindowID, currentFrame: CGRect) -> CGSize? {
        guard let snapped = snappedFrames[id], let original = restoreFrames[id],
              abs(snapped.width - currentFrame.width) < 4, abs(snapped.height - currentFrame.height) < 4 else { return nil }
        snappedFrames[id] = nil
        return original.size
    }

    func forget(_ id: CGWindowID) { snappedFrames[id] = nil }
}
