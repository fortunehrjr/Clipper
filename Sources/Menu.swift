import AppKit

@MainActor
final class MenuController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()

    override init() {
        super.init()
        if let button = statusItem.button {
            button.image = Glyphs.peg()
            button.toolTip = "Clipper"
            button.setAccessibilityLabel("Clipper")
        }
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if !Permissions.isTrusted {
            let warn = NSMenuItem(title: "Allow Accessibility Access…", action: #selector(openOnboarding), keyEquivalent: "")
            warn.target = self
            warn.image = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(paletteColors: [.white, .systemOrange]))
            menu.addItem(warn)
            menu.addItem(.separator())
        }

        section("Halves", [.leftHalf, .rightHalf, .topHalf, .bottomHalf])
        section("Quarters", [.topLeft, .topRight, .bottomLeft, .bottomRight])
        section("Thirds", [.leftThird, .centerThird, .rightThird, .leftTwoThirds, .rightTwoThirds])
        section("Window", [.maximize, .center, .restore])

        if NSScreen.screens.count > 1 {
            add(title: "Move to Next Display", symbol: "arrow.right.to.line", command: .nextDisplay)
            add(title: "Move to Previous Display", symbol: "arrow.left.to.line", command: .previousDisplay)
        }

        menu.addItem(.separator())
        let locked = LockManager.shared.isFocusedLocked()
        add(title: locked ? "Unlock Window" : "Lock Window in Place",
            symbol: locked ? "lock.open" : "lock", command: .toggleLock)
        let onTop = LockManager.shared.isFocusedOnTop()
        add(title: onTop ? "Stop Keeping on Top" : "Lock & Keep on Top",
            symbol: onTop ? "pin.slash" : "pin", command: .toggleOnTop)

        let lockedItems = LockManager.shared.items
        if !lockedItems.isEmpty {
            let sub = NSMenu()
            for info in lockedItems {
                let item = NSMenuItem(title: "\(info.appName) — \(info.title)" + (info.onTop ? "  · on top" : ""), action: #selector(unlockOne(_:)), keyEquivalent: "")
                item.target = self
                item.tag = Int(info.id)
                item.image = info.icon.map { icon in
                    let i = icon.copy() as! NSImage
                    i.size = NSSize(width: 16, height: 16)
                    return i
                }
                item.toolTip = "Click to unlock"
                sub.addItem(item)
            }
            sub.addItem(.separator())
            let all = NSMenuItem(title: "Unlock All", action: #selector(unlockAll), keyEquivalent: "")
            all.target = self
            sub.addItem(all)
            let parent = NSMenuItem(title: "Locked Windows (\(lockedItems.count))", action: nil, keyEquivalent: "")
            parent.image = NSImage(systemSymbolName: "lock.rectangle.stack", accessibilityDescription: nil)
            parent.submenu = sub
            menu.addItem(parent)
        }

        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        let tour = NSMenuItem(title: "Quick Tour…", action: #selector(openTour), keyEquivalent: "")
        tour.target = self
        menu.addItem(tour)
        let about = NSMenuItem(title: "About Clipper", action: #selector(openAbout), keyEquivalent: "")
        about.target = self
        menu.addItem(about)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Clipper", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    private func section(_ title: String, _ layouts: [Layout]) {
        menu.addItem(.sectionHeader(title: title))
        for l in layouts {
            let item = add(title: l.title, symbol: nil, command: .layout(l))
            item.image = Glyphs.layout(l)
        }
    }

    @discardableResult
    private func add(title: String, symbol: String?, command: Command) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(run(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = CommandBox(command)
        if let symbol { item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        if Prefs.flag(Prefs.shortcutsEnabled), let s = Shortcuts.shortcut(for: command) {
            item.keyEquivalent = s.keyEquivalent
            item.keyEquivalentModifierMask = s.modifierFlags
        }
        menu.addItem(item)
        return item
    }

    @objc private func run(_ sender: NSMenuItem) {
        guard let box = sender.representedObject as? CommandBox else { return }
        // Let the menu close first so focus returns to the target window.
        DispatchQueue.main.async { box.command.perform() }
    }

    @objc private func unlockOne(_ sender: NSMenuItem) {
        LockManager.shared.unlock(CGWindowID(sender.tag))
        HUD.shared.show(symbol: "lock.open.fill", text: "Unlocked")
    }

    @objc private func unlockAll() { LockManager.shared.unlockAll() }
    @objc private func openSettings() { WindowCoordinator.shared.showSettings() }
    @objc private func openTour() { WindowCoordinator.shared.showTutorial() }
    @objc private func openAbout() { WindowCoordinator.shared.showAbout() }
    @objc private func openOnboarding() { WindowCoordinator.shared.showOnboarding() }
}

private final class CommandBox: NSObject {
    let command: Command
    init(_ command: Command) { self.command = command }
}

enum Glyphs {
    /// Small template drawings of each layout, like the ones in macOS's own Window menu.
    static func layout(_ layout: Layout) -> NSImage {
        if layout == .restore {
            return NSImage(systemSymbolName: "arrow.uturn.backward", accessibilityDescription: nil) ?? NSImage()
        }
        let image = NSImage(size: NSSize(width: 20, height: 15), flipped: true) { _ in
            let outer = NSRect(x: 1, y: 1.5, width: 18, height: 12)
            let frame = NSBezierPath(roundedRect: outer.insetBy(dx: 0.6, dy: 0.6), xRadius: 2.6, yRadius: 2.6)
            frame.lineWidth = 1.2
            NSColor.black.setStroke()
            frame.stroke()
            let inner = outer.insetBy(dx: 2.4, dy: 2.4)
            let r: NSRect
            if let u = layout.unit {
                r = NSRect(x: inner.minX + u.minX * inner.width, y: inner.minY + u.minY * inner.height,
                           width: u.width * inner.width, height: u.height * inner.height).insetBy(dx: 0.35, dy: 0.35)
            } else {
                r = NSRect(x: inner.midX - 3.5, y: inner.midY - 2.2, width: 7, height: 4.4)
            }
            NSColor.black.setFill()
            NSBezierPath(roundedRect: r, xRadius: 1.1, yRadius: 1.1).fill()
            return true
        }
        image.isTemplate = true
        return image
    }

    /// Menu bar glyph: a clothes peg clipped onto a line.
    static func peg() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            NSColor.black.setFill()
            NSColor.black.setStroke()

            // The line.
            let line = NSBezierPath()
            line.move(to: NSPoint(x: 0.5, y: 12.2)); line.line(to: NSPoint(x: 5.2, y: 12.2))
            line.move(to: NSPoint(x: 12.8, y: 12.2)); line.line(to: NSPoint(x: 17.5, y: 12.2))
            line.lineWidth = 1.3
            line.lineCapStyle = .round
            line.stroke()

            // Two halves of the peg.
            func half(_ m: CGFloat) -> NSBezierPath {
                let p = NSBezierPath()
                p.move(to: NSPoint(x: 9 + m * 0.7, y: 1.0))
                p.line(to: NSPoint(x: 9 + m * 4.6, y: 1.0))
                p.curve(to: NSPoint(x: 9 + m * 3.3, y: 9.0), controlPoint1: NSPoint(x: 9 + m * 4.6, y: 4.0), controlPoint2: NSPoint(x: 9 + m * 3.6, y: 7.0))
                p.line(to: NSPoint(x: 9 + m * 1.8, y: 16.6))
                p.curve(to: NSPoint(x: 9 + m * 0.35, y: 16.6), controlPoint1: NSPoint(x: 9 + m * 1.5, y: 17.3), controlPoint2: NSPoint(x: 9 + m * 0.6, y: 17.3))
                p.line(to: NSPoint(x: 9 + m * 0.35, y: 8.2))
                p.close()
                return p
            }
            half(-1).fill()
            half(1).fill()

            // Spring, punched out with two coils.
            NSBezierPath(roundedRect: NSRect(x: 4.6, y: 6.6, width: 8.8, height: 3.4), xRadius: 1.2, yRadius: 1.2).fill()
            ctx.setBlendMode(.clear)
            NSBezierPath(rect: NSRect(x: 6.6, y: 7.4, width: 0.9, height: 1.8)).fill()
            NSBezierPath(rect: NSRect(x: 8.55, y: 7.4, width: 0.9, height: 1.8)).fill()
            NSBezierPath(rect: NSRect(x: 10.5, y: 7.4, width: 0.9, height: 1.8)).fill()
            // Slit between the jaws, with the hole the line passes through.
            NSBezierPath(rect: NSRect(x: 8.75, y: 10.2, width: 0.5, height: 7.5)).fill()
            NSBezierPath(ovalIn: NSRect(x: 7.9, y: 11.3, width: 2.2, height: 2.2)).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Clipper"
        return image
    }
}
