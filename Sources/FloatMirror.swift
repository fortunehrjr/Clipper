import AppKit
import ApplicationServices
import CoreMedia
import ScreenCaptureKit

/// Keeps a locked window visible above everything else.
///
/// macOS doesn't let one app change another app's window level, so Clipper shows a live,
/// pixel-exact mirror of the window in a floating panel at the same spot (ScreenCaptureKit,
/// window-only capture, so covered parts still render). Clicking the mirror hands you the
/// real window. The capture only runs while the mirror is showing, and ScreenCaptureKit only
/// sends frames when the window's content actually changes.
@MainActor
final class FloatMirror {
    let windowID: CGWindowID
    private let window: AXWindow
    private var frame: CGRect                 // top-left (AX) coordinates
    private let panel: MirrorPanel
    private let view: MirrorView
    private var stream: SCStream?
    private let sink = FrameSink()
    private var starting = false
    private var visible = false

    init(window: AXWindow, id: CGWindowID, frame: CGRect) {
        self.window = window
        self.windowID = id
        self.frame = frame
        view = MirrorView(frame: NSRect(origin: .zero, size: frame.size))
        panel = MirrorPanel(contentRect: Screens.flip(frame), styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.ignoresCycle, .fullScreenNone]
        panel.contentView = view
        view.onClick = { [weak self] event in self?.handOver(event) }
        sink.layer = view.layer
        sink.onFirstFrame = { [weak self] in self?.panel.invalidateShadow() }
    }

    func setFrame(_ f: CGRect) {
        guard !f.isClose(to: frame, tolerance: 0.5) else { return }
        frame = f
        panel.setFrame(Screens.flip(f), display: false)
        if stream != nil { restartCapture() }
    }

    /// Show the mirror whenever the real window is on this Space but not the one you're using.
    func update() {
        let shouldShow = isOnScreen && !isFocused
        guard shouldShow != visible else { return }
        visible = shouldShow
        if shouldShow {
            panel.setFrame(Screens.flip(frame), display: false)
            panel.orderFrontRegardless()
            startCapture()
        } else {
            panel.orderOut(nil)
            stopCapture()
        }
    }

    func close() {
        visible = false
        panel.orderOut(nil)
        stopCapture()
        panel.close()
    }

    // MARK: State of the real window

    private var isFocused: Bool {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == window.pid else { return false }
        let app = AXUIElementCreateApplication(window.pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        guard let focused: AXUIElement = AXWindow.copy(app, kAXFocusedWindowAttribute) else { return false }
        return CFEqual(focused, window.element)
    }

    /// False when the window is minimized, hidden, or on another Space.
    private var isOnScreen: Bool {
        guard let list = CGWindowListCopyWindowInfo(.optionIncludingWindow, windowID) as? [[String: Any]],
              let info = list.first else { return false }
        return (info[kCGWindowIsOnscreen as String] as? Bool) ?? false
    }

    // MARK: Clicking the mirror

    /// Bring the real window forward and pass the click through, so one click just works.
    private func handOver(_ event: NSEvent) {
        let point = Screens.flip(NSEvent.mouseLocation)
        visible = false
        panel.orderOut(nil)
        stopCapture()
        AXUIElementPerformAction(window.element, kAXRaiseAction as CFString)
        NSRunningApplication(processIdentifier: window.pid)?.activate()
        guard event.type == .leftMouseDown else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            let src = CGEventSource(stateID: .hidSystemState)
            CGEvent(mouseEventSource: src, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
            CGEvent(mouseEventSource: src, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
        }
    }

    // MARK: Capture

    private func startCapture() {
        guard stream == nil, !starting else { return }
        starting = true
        let id = windowID
        let size = frame.size
        let scale = Screens.screen(containing: frame).backingScaleFactor
        Task { [weak self] in
            defer { self?.starting = false }
            guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false),
                  let target = content.windows.first(where: { $0.windowID == id }) else { return }
            guard let self, self.visible else { return }
            let config = SCStreamConfiguration()
            config.width = max(2, Int(size.width * scale))
            config.height = max(2, Int(size.height * scale))
            config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
            config.pixelFormat = kCVPixelFormatType_32BGRA
            config.showsCursor = false
            config.queueDepth = 3
            if #available(macOS 14.0, *) { config.ignoreShadowsSingleWindow = true }
            let stream = SCStream(filter: SCContentFilter(desktopIndependentWindow: target), configuration: config, delegate: self.sink)
            do {
                try stream.addStreamOutput(self.sink, type: .screen, sampleHandlerQueue: self.sink.queue)
                try await stream.startCapture()
                if self.visible { self.stream = stream } else { try? await stream.stopCapture() }
            } catch {
                self.visible = false
                self.panel.orderOut(nil)
            }
        }
    }

    private func stopCapture() {
        guard let s = stream else { return }
        stream = nil
        Task { try? await s.stopCapture() }
    }

    private func restartCapture() {
        stopCapture()
        if visible { startCapture() }
    }
}

/// Receives frames off the main thread and hands the IOSurface straight to the layer (no copies).
private final class FrameSink: NSObject, SCStreamOutput, SCStreamDelegate {
    let queue = DispatchQueue(label: "clipper.mirror", qos: .userInteractive)
    weak var layer: CALayer?
    var onFirstFrame: (() -> Void)?
    private var gotFirst = false

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = attachments.first?[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete,
              let pixels = CMSampleBufferGetImageBuffer(sampleBuffer),
              let surface = CVPixelBufferGetIOSurface(pixels)?.takeUnretainedValue() else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.layer?.contents = surface
            CATransaction.commit()
            if !self.gotFirst { self.gotFirst = true; self.onFirstFrame?() }
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {}
}

final class MirrorPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class MirrorView: NSView {
    var onClick: ((NSEvent) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.contentsGravity = .resize
        layer?.masksToBounds = true
        autoresizingMask = [.width, .height]
    }

    required init?(coder: NSCoder) { nil }

    override var wantsUpdateLayer: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onClick?(event) }
    override func rightMouseDown(with event: NSEvent) { onClick?(event) }
    override func scrollWheel(with event: NSEvent) { onClick?(event) }
}

/// Screen Recording access, needed only for "Keep on Top".
enum ScreenAccess {
    static var granted: Bool { CGPreflightScreenCaptureAccess() }

    /// Asks once; macOS shows its own prompt. Opens the right Settings pane as a fallback.
    static func request() {
        if !CGRequestScreenCaptureAccess(),
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}
