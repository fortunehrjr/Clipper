import AppKit
import SwiftUI

/// A small, quiet confirmation bubble near the bottom of the screen.
@MainActor
final class HUD {
    static let shared = HUD()

    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?

    func show(symbol: String, text: String) {
        guard Prefs.flag(Prefs.showHUD) else { return }
        let panel = self.panel ?? makePanel()
        self.panel = panel

        let host = NSHostingView(rootView: HUDContent(symbol: symbol, text: text))
        let size = host.fittingSize
        let blur = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.maskImage = .roundedMask(radius: size.height / 2)
        host.frame = blur.bounds
        blur.addSubview(host)
        panel.contentView = blur

        let screen = Screens.underMouse.visibleFrame
        let origin = NSPoint(x: screen.midX - size.width / 2, y: screen.minY + 72)
        let wasVisible = panel.isVisible && panel.alphaValue > 0.5
        panel.setFrame(NSRect(origin: NSPoint(x: origin.x, y: origin.y - (wasVisible ? 0 : 10)), size: size), display: true)
        if !wasVisible { panel.alphaValue = 0 }
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
            panel.animator().setFrame(NSRect(origin: origin, size: size), display: true)
        }

        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.35
                self?.panel?.animator().alphaValue = 0
            }, completionHandler: {
                MainActor.assumeIsolated {
                    if let p = self?.panel, p.alphaValue < 0.01 { p.orderOut(nil) }
                }
            })
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3, execute: work)
    }

    private func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .statusBar
        p.ignoresMouseEvents = true
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
        return p
    }
}

private struct HUDContent: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .symbolRenderingMode(.hierarchical)
            Text(text)
                .font(.system(size: 14, weight: .medium))
        }
        .padding(.horizontal, 20)
        .frame(height: 44)
        .fixedSize()
    }
}
