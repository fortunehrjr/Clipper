import AppKit
import Carbon.HIToolbox

enum Command: Hashable {
    case layout(Layout)
    case toggleLock
    case toggleOnTop
    case nextDisplay
    case previousDisplay

    @MainActor func perform() {
        switch self {
        case .layout(let l): WindowManager.shared.perform(l)
        case .toggleLock: LockManager.shared.toggleFocused()
        case .toggleOnTop: LockManager.shared.toggleOnTopFocused()
        case .nextDisplay: WindowManager.shared.moveToDisplay(offset: 1)
        case .previousDisplay: WindowManager.shared.moveToDisplay(offset: -1)
        }
    }
}

struct Shortcut: Identifiable {
    let command: Command
    let title: String
    let keyCode: Int
    let keyEquivalent: String
    let keySymbol: String
    var withCommand = false

    var id: String { title }
    var carbonModifiers: UInt32 { UInt32(controlKey | optionKey | (withCommand ? cmdKey : 0)) }
    var modifierFlags: NSEvent.ModifierFlags { withCommand ? [.control, .option, .command] : [.control, .option] }
    var display: String { "⌃⌥" + (withCommand ? "⌘" : "") + keySymbol }
}

@MainActor
enum Shortcuts {
    private static func arrow(_ v: Int) -> String { String(Character(UnicodeScalar(v)!)) }

    private static func l(_ layout: Layout, _ code: Int, _ key: String, _ symbol: String) -> Shortcut {
        Shortcut(command: .layout(layout), title: layout.title, keyCode: code, keyEquivalent: key, keySymbol: symbol)
    }

    static let all: [Shortcut] = [
        l(.leftHalf, kVK_LeftArrow, arrow(NSLeftArrowFunctionKey), "←"),
        l(.rightHalf, kVK_RightArrow, arrow(NSRightArrowFunctionKey), "→"),
        l(.topHalf, kVK_UpArrow, arrow(NSUpArrowFunctionKey), "↑"),
        l(.bottomHalf, kVK_DownArrow, arrow(NSDownArrowFunctionKey), "↓"),
        l(.topLeft, kVK_ANSI_U, "u", "U"),
        l(.topRight, kVK_ANSI_I, "i", "I"),
        l(.bottomLeft, kVK_ANSI_J, "j", "J"),
        l(.bottomRight, kVK_ANSI_K, "k", "K"),
        l(.leftThird, kVK_ANSI_D, "d", "D"),
        l(.centerThird, kVK_ANSI_F, "f", "F"),
        l(.rightThird, kVK_ANSI_G, "g", "G"),
        l(.leftTwoThirds, kVK_ANSI_E, "e", "E"),
        l(.rightTwoThirds, kVK_ANSI_T, "t", "T"),
        l(.maximize, kVK_Return, "\r", "↩"),
        l(.center, kVK_ANSI_C, "c", "C"),
        l(.restore, kVK_Delete, "\u{8}", "⌫"),
        Shortcut(command: .toggleLock, title: "Lock / Unlock Window", keyCode: kVK_ANSI_L, keyEquivalent: "l", keySymbol: "L"),
        Shortcut(command: .toggleOnTop, title: "Lock & Keep on Top", keyCode: kVK_ANSI_P, keyEquivalent: "p", keySymbol: "P"),
        Shortcut(command: .previousDisplay, title: "Previous Display", keyCode: kVK_LeftArrow, keyEquivalent: arrow(NSLeftArrowFunctionKey), keySymbol: "←", withCommand: true),
        Shortcut(command: .nextDisplay, title: "Next Display", keyCode: kVK_RightArrow, keyEquivalent: arrow(NSRightArrowFunctionKey), keySymbol: "→", withCommand: true),
    ]

    static func shortcut(for command: Command) -> Shortcut? { all.first { $0.command == command } }

    static func apply() {
        HotKeys.shared.unregisterAll()
        guard Prefs.flag(Prefs.shortcutsEnabled) else { return }
        for s in all {
            HotKeys.shared.register(keyCode: UInt32(s.keyCode), modifiers: s.carbonModifiers) { s.command.perform() }
        }
    }
}

/// Global hotkeys via Carbon — the one API that needs no extra permission.
@MainActor
final class HotKeys {
    static let shared = HotKeys()
    private var refs: [EventHotKeyRef] = []
    private var actions: [UInt32: () -> Void] = [:]
    private var nextID: UInt32 = 1
    private var installed = false

    private func install() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let id = hk.id
            MainActor.assumeIsolated { HotKeys.shared.actions[id]?() }
            return noErr
        }, 1, &spec, nil, nil)
    }

    func register(keyCode: UInt32, modifiers: UInt32, action: @escaping () -> Void) {
        install()
        let id = nextID
        nextID += 1
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(keyCode, modifiers, EventHotKeyID(signature: OSType(0x434C_5052), id: id),
                                         GetApplicationEventTarget(), 0, &ref)
        if status == noErr, let ref {
            refs.append(ref)
            actions[id] = action
        }
    }

    func unregisterAll() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        actions.removeAll()
    }
}
