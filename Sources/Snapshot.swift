import AppKit
import SwiftUI

/// Developer aid: `Clipper --snapshot <dir>` renders each window's content to PNG and quits.
@MainActor
enum Snapshot {
    static func run(to dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        render(OnboardingView {}, "onboarding", dir)
        for page in 0..<5 {
            for (i, p) in [0.3, 0.55, 0.75].enumerated() {
                render(TutorialView(fixedProgress: p, startPage: page) {}, "tour\(page)_\(i)", dir)
            }
        }
        render(GeneralSettings(), "general", dir)
        render(SnappingSettings(), "snapping", dir)
        render(ShortcutSettings(), "shortcuts", dir)
        render(LockedSettings(), "locked", dir)
        let menuGlyphs = HStack(spacing: 12) {
            Image(nsImage: Glyphs.peg()).resizable().frame(width: 36, height: 36)
            ForEach(Layout.allCases) { Image(nsImage: Glyphs.layout($0)).resizable().frame(width: 40, height: 30) }
        }.padding()
        render(menuGlyphs, "glyphs", dir)
        NSApp.terminate(nil)
    }

    private static func render<V: View>(_ view: V, _ name: String, _ dir: String) {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        let size = host.fittingSize
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    }
}
