import AppKit

enum Layout: String, CaseIterable, Identifiable {
    case leftHalf, rightHalf, topHalf, bottomHalf
    case topLeft, topRight, bottomLeft, bottomRight
    case leftThird, centerThird, rightThird, leftTwoThirds, rightTwoThirds
    case maximize, center, restore

    var id: String { rawValue }

    var title: String {
        switch self {
        case .leftHalf: "Left"
        case .rightHalf: "Right"
        case .topHalf: "Top"
        case .bottomHalf: "Bottom"
        case .topLeft: "Top Left"
        case .topRight: "Top Right"
        case .bottomLeft: "Bottom Left"
        case .bottomRight: "Bottom Right"
        case .leftThird: "First Third"
        case .centerThird: "Center Third"
        case .rightThird: "Last Third"
        case .leftTwoThirds: "First Two Thirds"
        case .rightTwoThirds: "Last Two Thirds"
        case .maximize: "Fill Screen"
        case .center: "Center"
        case .restore: "Restore"
        }
    }

    /// Fraction of the visible screen, with y measured from the top.
    var unit: CGRect? {
        let t: CGFloat = 1.0 / 3.0
        switch self {
        case .leftHalf: return CGRect(x: 0, y: 0, width: 0.5, height: 1)
        case .rightHalf: return CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
        case .topHalf: return CGRect(x: 0, y: 0, width: 1, height: 0.5)
        case .bottomHalf: return CGRect(x: 0, y: 0.5, width: 1, height: 0.5)
        case .topLeft: return CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
        case .topRight: return CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5)
        case .bottomLeft: return CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5)
        case .bottomRight: return CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)
        case .leftThird: return CGRect(x: 0, y: 0, width: t, height: 1)
        case .centerThird: return CGRect(x: t, y: 0, width: t, height: 1)
        case .rightThird: return CGRect(x: 2 * t, y: 0, width: t, height: 1)
        case .leftTwoThirds: return CGRect(x: 0, y: 0, width: 2 * t, height: 1)
        case .rightTwoThirds: return CGRect(x: t, y: 0, width: 2 * t, height: 1)
        case .maximize: return CGRect(x: 0, y: 0, width: 1, height: 1)
        case .center, .restore: return nil
        }
    }

    /// Target frame (top-left coordinates) inside a visible screen rect, with even gaps.
    func rect(in visible: CGRect, gap: CGFloat) -> CGRect {
        guard let u = unit else { return visible }
        let base = visible.insetBy(dx: gap / 2, dy: gap / 2)
        let r = CGRect(x: base.minX + u.minX * base.width,
                       y: base.minY + u.minY * base.height,
                       width: u.width * base.width,
                       height: u.height * base.height).insetBy(dx: gap / 2, dy: gap / 2)
        return CGRect(x: r.minX.rounded(), y: r.minY.rounded(), width: r.width.rounded(), height: r.height.rounded())
    }

    /// Pressing the same shortcut again walks through related sizes.
    var cycle: [Layout]? {
        switch self {
        case .leftHalf: [.leftHalf, .leftTwoThirds, .leftThird]
        case .rightHalf: [.rightHalf, .rightTwoThirds, .rightThird]
        default: nil
        }
    }
}

enum Prefs {
    static let dragToSnap = "dragToSnap"
    static let linkedResize = "linkedResize"
    static let gap = "gap"
    static let cycleSizes = "cycleSizes"
    static let unsnapOnDrag = "unsnapOnDrag"
    static let haptics = "haptics"
    static let showHUD = "showHUD"
    static let shortcutsEnabled = "shortcutsEnabled"
    static let onboarded = "onboarded"
    static let tutorialSeen = "tutorialSeen"

    static func register() {
        UserDefaults.standard.register(defaults: [
            dragToSnap: true, linkedResize: true, gap: 6.0, cycleSizes: true,
            unsnapOnDrag: true, haptics: true, showHUD: true, shortcutsEnabled: true, onboarded: false, tutorialSeen: false,
        ])
    }

    private static var d: UserDefaults { .standard }
    static var gapValue: CGFloat { CGFloat(d.double(forKey: gap)) }
    static func flag(_ key: String) -> Bool { d.bool(forKey: key) }
}
