import SwiftUI

/// A short, friendly walkthrough: a tiny animated desktop with a hand showing each feature.
struct TutorialView: View {
    var fixedProgress: Double? = nil   // for snapshots
    var startPage = 0
    let done: () -> Void

    @State private var page = 0
    @State private var start = Date()

    private struct Step { let title: String; let text: String }
    private let steps: [Step] = [
        Step(title: "Drag to an edge",
             text: "Drag a window to the left or right edge for half the screen. Corners give quarters, the top fills the screen."),
        Step(title: "Or use the keyboard",
             text: "Hold ⌃ Control and ⌥ Option, then press an arrow. Press ← again to try two‑thirds and one‑third."),
        Step(title: "Resize both at once",
             text: "When two windows sit side by side, drag the edge between them. Both follow, like a shared divider."),
        Step(title: "Lock a window in place",
             text: "Press ⌃⌥L. The window stays put — if anything moves it, it slides right back. Press ⌃⌥L again to unlock."),
        Step(title: "You're all set",
             text: "Everything lives under the peg in your menu bar, including Settings and this tour."),
    ]

    var body: some View {
        VStack(spacing: 20) {
            TimelineView(.animation(paused: fixedProgress != nil)) { context in
                let period = 4.2
                let t = fixedProgress ?? (context.date.timeIntervalSince(start).truncatingRemainder(dividingBy: period) / period)
                TutorialStage(page: page, t: t)
            }
            .frame(width: Stage.size.width, height: Stage.size.height)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.separator, lineWidth: 0.5))
            .shadow(color: .black.opacity(0.15), radius: 10, y: 4)

            VStack(spacing: 8) {
                Text(steps[page].title)
                    .font(.system(size: 20, weight: .bold))
                Text(steps[page].text)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(height: 44, alignment: .top)
            }
            .id(page)
            .transition(.opacity)

            HStack(spacing: 7) {
                ForEach(steps.indices, id: \.self) { i in
                    Circle()
                        .fill(i == page ? Color.accentColor : Color.secondary.opacity(0.3))
                        .frame(width: 7, height: 7)
                }
            }

            HStack {
                if page == 0 {
                    Button("Skip") { done() }
                } else {
                    Button("Back") { go(page - 1) }
                }
                Spacer()
                Button(page == steps.count - 1 ? "Done" : "Next") {
                    page == steps.count - 1 ? done() : go(page + 1)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
        }
        .padding(.horizontal, 36)
        .padding(.top, 36)
        .padding(.bottom, 26)
        .frame(width: 480)
        .onAppear { page = startPage }
    }

    private func go(_ p: Int) {
        withAnimation(.easeInOut(duration: 0.2)) { page = p }
        start = Date()
    }
}

// MARK: - The little animated desktop

private enum Stage {
    static let size = CGSize(width: 408, height: 232)
    static let menuH: CGFloat = 16
    static let g: CGFloat = 5
    static var left: CGRect { CGRect(x: g, y: menuH + g, width: size.width / 2 - g * 1.5, height: size.height - menuH - 2 * g) }
    static var right: CGRect { CGRect(x: size.width / 2 + g / 2, y: menuH + g, width: size.width / 2 - g * 1.5, height: size.height - menuH - 2 * g) }
    static var center: CGRect { CGRect(x: 124, y: 62, width: 160, height: 116) }
}

/// Smoothstep progress of t between a and b.
private func seg(_ t: Double, _ a: Double, _ b: Double) -> Double {
    let x = min(max((t - a) / (b - a), 0), 1)
    return x * x * (3 - 2 * x)
}
/// Ease-out with a little overshoot, for springy snaps.
private func spring(_ t: Double, _ a: Double, _ b: Double) -> Double {
    let x = min(max((t - a) / (b - a), 0), 1)
    let c = 1.70158
    return 1 + (c + 1) * pow(x - 1, 3) + c * pow(x - 1, 2)
}
private func mix(_ a: CGFloat, _ b: CGFloat, _ p: Double) -> CGFloat { a + (b - a) * CGFloat(p) }
private func mix(_ a: CGPoint, _ b: CGPoint, _ p: Double) -> CGPoint { CGPoint(x: mix(a.x, b.x, p), y: mix(a.y, b.y, p)) }
private func mix(_ a: CGRect, _ b: CGRect, _ p: Double) -> CGRect {
    CGRect(x: mix(a.minX, b.minX, p), y: mix(a.minY, b.minY, p), width: mix(a.width, b.width, p), height: mix(a.height, b.height, p))
}

private struct TutorialStage: View {
    let page: Int
    let t: Double

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(red: 0.42, green: 0.72, blue: 1.0), Color(red: 0.12, green: 0.38, blue: 0.88)],
                           startPoint: .top, endPoint: .bottom)
            MenuBarStrip(highlightPeg: page == 4 && t > 0.24 && t < 0.92)

            Group {
                switch page {
                case 0: dragScene
                case 1: keyboardScene
                case 2: resizeScene
                case 3: lockScene
                default: menuScene
                }
            }
            // Gentle fade between loops.
            .opacity(seg(t, 0, 0.06) * (1 - seg(t, 0.93, 0.99)))
        }
        .frame(width: Stage.size.width, height: Stage.size.height)
    }

    // 1. Drag a window to the left edge.
    private var dragScene: some View {
        let grab = CGPoint(x: Stage.center.midX, y: Stage.center.minY + 7)
        let edge = CGPoint(x: 3, y: 120)
        let drag = seg(t, 0.25, 0.55)
        let dragged = Stage.center.offsetBy(dx: (edge.x - grab.x) * drag, dy: (edge.y - grab.y) * drag)
        let snap = spring(t, 0.62, 0.74)
        let win = t < 0.62 ? dragged : mix(dragged, Stage.left, snap)
        let previewOn = seg(t, 0.47, 0.53) * (1 - seg(t, 0.62, 0.7))
        let hand = t < 0.25 ? mix(CGPoint(x: 330, y: 220), grab, seg(t, 0.02, 0.22))
                            : t < 0.62 ? mix(grab, edge, drag) : mix(edge, CGPoint(x: 60, y: 210), seg(t, 0.66, 0.86))
        return ZStack(alignment: .topLeading) {
            Preview(rect: Stage.left).opacity(previewOn)
            MiniWindow(tint: .blue).place(win)
            Hand(at: hand, pressed: t > 0.22 && t < 0.62)
        }
    }

    // 2. Keyboard: ⌃⌥← then ⌃⌥→.
    private var keyboardScene: some View {
        let toLeft = spring(t, 0.2, 0.32)
        let toRight = spring(t, 0.55, 0.67)
        let win = t < 0.55 ? mix(Stage.center, Stage.left, toLeft) : mix(Stage.left, Stage.right, toRight)
        let leftDown = t > 0.14 && t < 0.3
        let rightDown = t > 0.49 && t < 0.65
        return ZStack(alignment: .topLeading) {
            MiniWindow(tint: .orange).place(win)
            HStack(spacing: 6) {
                Keycap("⌃", down: leftDown || rightDown)
                Keycap("⌥", down: leftDown || rightDown)
                Keycap("←", down: leftDown)
                Keycap("→", down: rightDown)
            }
            .padding(8)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .position(x: Stage.size.width / 2, y: Stage.size.height - 34)
        }
    }

    // 3. Drag the shared divider; both windows follow.
    private var resizeScene: some View {
        let mid = Stage.size.width / 2
        let out = seg(t, 0.25, 0.48), back = seg(t, 0.56, 0.8)
        let divider = mid + 70 * out - 120 * back
        let left = CGRect(x: Stage.left.minX, y: Stage.left.minY, width: divider - Stage.g / 2 - Stage.left.minX, height: Stage.left.height)
        let right = CGRect(x: divider + Stage.g / 2, y: Stage.right.minY, width: Stage.right.maxX - divider - Stage.g / 2, height: Stage.right.height)
        let grip = CGPoint(x: divider, y: 124)
        let hand = t < 0.25 ? mix(CGPoint(x: 330, y: 220), CGPoint(x: mid, y: 124), seg(t, 0.02, 0.22)) : grip
        return ZStack(alignment: .topLeading) {
            MiniWindow(tint: .blue).place(left)
            MiniWindow(tint: .green).place(right)
            Capsule().fill(Color.white.opacity(0.9 * seg(t, 0.2, 0.25) * (1 - seg(t, 0.8, 0.85))))
                .frame(width: 3, height: 40).position(x: divider, y: 124)
            Hand(at: hand, pressed: t > 0.22 && t < 0.82)
        }
    }

    // 4. A locked window slides back after being dragged.
    private var lockScene: some View {
        let grab = CGPoint(x: Stage.center.midX, y: Stage.center.minY + 7)
        let pulled = seg(t, 0.32, 0.52)
        let ret = spring(t, 0.58, 0.72)
        let dx: CGFloat = 110 * CGFloat(pulled) * CGFloat(1 - ret)
        let dy: CGFloat = 30 * CGFloat(pulled) * CGFloat(1 - ret)
        let win = Stage.center.offsetBy(dx: dx, dy: dy)
        let badge = spring(t, 0.08, 0.2)
        let handPos = t < 0.3 ? mix(CGPoint(x: 330, y: 220), grab, seg(t, 0.12, 0.28))
                              : t < 0.56 ? CGPoint(x: grab.x + 110 * pulled, y: grab.y + 30 * pulled)
                                         : mix(CGPoint(x: grab.x + 110, y: grab.y + 30), CGPoint(x: 360, y: 210), seg(t, 0.6, 0.8))
        let toast = seg(t, 0.6, 0.66) * (1 - seg(t, 0.84, 0.9))
        return ZStack(alignment: .topLeading) {
            ZStack(alignment: .topTrailing) {
                MiniWindow(tint: .purple)
                Image(systemName: "lock.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.accentColor))
                    .scaleEffect(badge)
                    .offset(x: 7, y: -7)
            }
            .place(win)
            HStack(spacing: 6) {
                Image(systemName: "lock.fill").foregroundStyle(Color.accentColor)
                Text("This window is locked").font(.system(size: 11, weight: .medium))
            }
            .padding(.horizontal, 12).frame(height: 26)
            .background(.regularMaterial, in: Capsule())
            .opacity(toast)
            .position(x: Stage.size.width / 2, y: Stage.size.height - 22)
            Hand(at: handPos, pressed: t > 0.3 && t < 0.56)
        }
    }

    // 5. The menu bar peg opens the menu.
    private var menuScene: some View {
        let peg = CGPoint(x: Stage.size.width - 52, y: Stage.menuH / 2)
        let hand = mix(CGPoint(x: 220, y: 200), CGPoint(x: peg.x, y: peg.y + 2), seg(t, 0.04, 0.22))
        let open = seg(t, 0.25, 0.32)
        return ZStack(alignment: .topLeading) {
            MiniWindow(tint: .blue).place(Stage.left)
            MiniWindow(tint: .green).place(Stage.right)
            MiniMenu()
                .opacity(open)
                .scaleEffect(0.96 + 0.04 * open, anchor: .topTrailing)
                .position(x: Stage.size.width - 100, y: Stage.menuH + 4 + 66)
            Hand(at: hand, pressed: t > 0.22 && t < 0.27)
        }
    }
}

// MARK: - Pieces

private extension View {
    func place(_ r: CGRect) -> some View {
        frame(width: max(r.width, 1), height: max(r.height, 1)).position(x: r.midX, y: r.midY)
    }
}

private struct MenuBarStrip: View {
    let highlightPeg: Bool
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "apple.logo").font(.system(size: 9))
            Capsule().frame(width: 26, height: 4).opacity(0.6)
            Capsule().frame(width: 18, height: 4).opacity(0.45)
            Capsule().frame(width: 22, height: 4).opacity(0.45)
            Spacer()
            Capsule().frame(width: 16, height: 4).opacity(0.45)
            Image(nsImage: Glyphs.peg())
                .renderingMode(.template)
                .resizable()
                .frame(width: 11, height: 11)
                .padding(2)
                .background(RoundedRectangle(cornerRadius: 3).fill(Color.white.opacity(highlightPeg ? 0.35 : 0)))
            Capsule().frame(width: 28, height: 4).opacity(0.6)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
        .frame(width: Stage.size.width, height: Stage.menuH)
        .background(Color.white.opacity(0.18))
    }
}

private struct MiniWindow: View {
    let tint: Color
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 3.5) {
                Circle().fill(Color(red: 1, green: 0.37, blue: 0.34)).frame(width: 6, height: 6)
                Circle().fill(Color(red: 1, green: 0.74, blue: 0.18)).frame(width: 6, height: 6)
                Circle().fill(Color(red: 0.16, green: 0.79, blue: 0.25)).frame(width: 6, height: 6)
                Spacer(minLength: 0)
            }
            .padding(.leading, 7)
            .frame(height: 15)
            .background(Color(white: 0.94))
            VStack(alignment: .leading, spacing: 6) {
                RoundedRectangle(cornerRadius: 2).fill(tint.opacity(0.55)).frame(width: 46, height: 6)
                RoundedRectangle(cornerRadius: 2).fill(Color.black.opacity(0.09)).frame(height: 5)
                RoundedRectangle(cornerRadius: 2).fill(Color.black.opacity(0.09)).frame(height: 5).padding(.trailing, 24)
                RoundedRectangle(cornerRadius: 2).fill(Color.black.opacity(0.09)).frame(height: 5).padding(.trailing, 10)
            }
            .padding(9)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.white)
        }
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .shadow(color: .black.opacity(0.22), radius: 6, y: 3)
    }
}

private struct Preview: View {
    let rect: CGRect
    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.white.opacity(0.28))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.85), lineWidth: 1.5))
            .place(rect)
    }
}

private struct Hand: View {
    let at: CGPoint
    let pressed: Bool
    var body: some View {
        Image(systemName: "hand.point.up.left.fill")
            .font(.system(size: 26))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
            .scaleEffect(pressed ? 0.86 : 1, anchor: .topLeading)
            .animation(.easeOut(duration: 0.12), value: pressed)
            // Put the fingertip on the point.
            .position(x: at.x + 10, y: at.y + 13)
    }
}

private struct Keycap: View {
    let label: String
    let down: Bool
    init(_ label: String, down: Bool) { self.label = label; self.down = down }
    var body: some View {
        Text(label)
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .foregroundStyle(down ? .white : .primary)
            .frame(width: 34, height: 30)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(down ? Color.accentColor : Color(nsColor: .controlBackgroundColor)))
            .shadow(color: .black.opacity(down ? 0 : 0.25), radius: 0, y: down ? 0 : 2)
            .offset(y: down ? 2 : 0)
            .animation(.easeOut(duration: 0.1), value: down)
    }
}

private struct MiniMenu: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach([Layout.leftHalf, .rightHalf, .maximize], id: \.self) { l in
                HStack(spacing: 6) {
                    Image(nsImage: Glyphs.layout(l)).renderingMode(.template).resizable().frame(width: 14, height: 10)
                    Text(l.title).font(.system(size: 10))
                }
            }
            Divider()
            HStack(spacing: 6) {
                Image(systemName: "lock").font(.system(size: 9)).frame(width: 14)
                Text("Lock Window in Place").font(.system(size: 10))
            }
            Divider()
            Text("Settings…").font(.system(size: 10)).padding(.leading, 20)
        }
        .padding(9)
        .frame(width: 160, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
    }
}
