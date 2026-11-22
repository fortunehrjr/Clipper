# Clipper

**Snap, resize and pin your windows, calmly.**

Clipper lives in your menu bar (look for the peg icon) and gives you Windows-style window snapping on the Mac.

- Needs: any Mac (Apple silicon or Intel), macOS 14 or later
- Version: 1.1

## Install

Download **`Clipper.dmg`** from this repo's **Releases** page (on the right side of the GitHub page), then:

1. Open `Clipper.dmg` and drag **Clipper** onto **Applications**.
2. Open Clipper. First time only: if macOS says it can't verify the app, go to **System Settings › Privacy & Security** and click **Open Anyway**.
3. Clipper asks for **Accessibility** access. That's what lets it move windows. Switch **Clipper** on in **System Settings › Privacy & Security › Accessibility**. The welcome window continues by itself once access is granted.

## Battery friendly

Version 1.1 was tuned for low CPU, GPU and energy use. It sits at **0% CPU when idle**, uses no timers it doesn't need, and stops decorative animations when the window is hidden, the app isn't in front, or Low Power Mode is on. It's a universal app that runs natively on Apple silicon and Intel Macs.

## Use it

| Do this | Get this |
|---|---|
| Drag a window to the left or right edge | It fills that half of the screen |
| Drag to a corner | A quarter of the screen |
| Drag to the top | Fill the screen |
| ⌃ Control + ⌥ Option + ← / → | Left or right half. Press again for ⅔, then ⅓ |
| ⌃⌥ + ↑ / ↓ | Top or bottom half |
| Drag the edge between two side-by-side windows | Both resize together, like a shared divider |
| ⌃⌥ L | Lock the window in place. If anything moves it, it slides back. Press again to unlock |

Also available: thirds, two-thirds, center, fill and restore, all from the menu bar peg.

Everything lives under the **peg in your menu bar**: layouts, Settings, and the guided tour (run it again any time).

## Update

Quit Clipper from the menu bar, open the new `Clipper.dmg`, drag it to Applications and choose **Replace**. Clipper keeps its Accessibility permission across updates.

## Rebuild from source

```bash
./build.sh --install
```

`build.sh` compiles with `swiftc` (no Xcode project needed) and installs to `/Applications`.

## Built with

Swift 5 · SwiftUI + AppKit · macOS Accessibility API (AXUIElement) for moving windows · Carbon hot keys for shortcuts
