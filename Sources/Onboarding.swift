import SwiftUI

struct OnboardingView: View {
    @ObservedObject private var permissions = PermissionMonitor.shared
    let done: () -> Void

    var body: some View {
        VStack(spacing: 22) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 112, height: 112)
                .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
                .padding(.top, 8)

            VStack(spacing: 6) {
                Text("Welcome to Clipper")
                    .font(.system(size: 26, weight: .bold))
                Text("Snap, resize and pin your windows — calmly.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 16) {
                Feature(symbol: "rectangle.split.2x1", title: "Snap to the edges",
                        text: "Drag a window to the left, right or top of the screen — or press ⌃⌥ with an arrow key.")
                Feature(symbol: "arrow.left.and.right", title: "Resize together",
                        text: "Drag the edge between two windows and both of them follow.")
                Feature(symbol: "lock", title: "Lock in place",
                        text: "Press ⌃⌥L and a window stays put until you unlock it.")
            }
            .padding(.horizontal, 8)

            Divider()

            if permissions.trusted {
                VStack(spacing: 14) {
                    Label("Clipper is ready. Look for the peg in your menu bar.", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.callout.weight(.medium))
                    Button("Get Started", action: done)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .keyboardShortcut(.defaultAction)
                }
            } else {
                VStack(spacing: 14) {
                    Text("To move windows, Clipper needs Accessibility access. Switch on **Clipper** in Privacy & Security › Accessibility.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Open Accessibility Settings") { Permissions.requestAndOpenSettings() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .keyboardShortcut(.defaultAction)
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Waiting for access…").font(.caption).foregroundStyle(.secondary)
                    }
                    Button("Already switched on? Reset and try again") { Permissions.resetAndRequest() }
                        .buttonStyle(.link)
                        .font(.caption)
                }
            }
        }
        .padding(.horizontal, 40)
        .padding(.vertical, 32)
        .frame(width: 480)
        .animation(.easeInOut, value: permissions.trusted)
    }
}

private struct Feature: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
