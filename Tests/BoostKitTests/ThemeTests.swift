import Testing
import SwiftUI
import AppKit
@testable import BoostKit

/// A theme chosen in an open window has to look like one the window was opened
/// with. Pictures alone do not show it: each of those is drawn from nothing.
@MainActor
@Suite("Changing the look", .serialized)
struct ThemeTests {
    @MainActor private final class Shown {
        let window: NSWindow, host: NSView
        init<V: View>(_ view: V, _ size: CGSize?) {
            let host = NSHostingView(rootView: view.environment(\.colorScheme, .dark))
            host.appearance = NSAppearance(named: .darkAqua)
            let frame = NSRect(origin: NSPoint(x: -6000, y: 0), size: size ?? host.fittingSize)
            window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = host.appearance
            window.contentView = host
            window.orderBack(nil)
            self.host = host
        }
        /// The mean colour of each square of a grid.
        func colors() -> [SIMD3<Double>] {
            host.layoutSubtreeIfNeeded()
            let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: rep)
            let across = 24, down = 16
            return (0..<(across * down)).map { cell in
                var sum = SIMD3<Double>.zero
                for k in 0..<36 {
                    let x = (Double(cell % across) + (Double(k % 6) + 0.5) / 6) / Double(across), y = (Double(cell / across) + (Double(k / 6) + 0.5) / 6) / Double(down)
                    let c = rep.colorAt(x: Int(x * Double(rep.pixelsWide)), y: Int(y * Double(rep.pixelsHigh)))!.usingColorSpace(.sRGB)!
                    sum += [c.redComponent, c.greenComponent, c.blueComponent]
                }
                return sum / 36
            }
        }
    }
    private func wait(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }

    /// The largest difference between any two squares.
    private func difference<V: View>(_ size: CGSize?, _ view: () -> V) -> Double {
        _ = NSApplication.shared
        let was = (Look.shared.theme, Look.shared.accent)
        defer { (Look.shared.theme, Look.shared.accent) = was }
        (Look.shared.theme, Look.shared.accent) = (.silk, .mint)
        let open = Shown(view(), size)
        wait(0.4)
        (Look.shared.theme, Look.shared.accent) = (.ember, .sky)
        wait(0.7)
        let changed = open.colors()
        open.window.close()
        let fresh = Shown(view(), size)
        wait(0.7)
        let right = fresh.colors()
        fresh.window.close()
        return zip(changed, right).map { let d = $0 - $1; return max(abs(d.x), abs(d.y), abs(d.z)) }.max()!
    }

    @Test("The top bar, with Free Memory in it")
    func topBar() {
        #expect(difference(CGSize(width: 900, height: 56)) { TopBar(title: "Memory", searches: false, engine: .shared).background(.black) } < 0.04)
    }

    @Test("The cloth behind a window, and the glass on it")
    func cloth() {
        #expect(difference(CGSize(width: 700, height: 460)) {
            Text("Card").frame(width: 300, height: 200).modifier(Frost(cornerRadius: 20)).frame(maxWidth: .infinity, maxHeight: .infinity).boostBackdrop()
        } < 0.04)
    }

    @Test("Buttons")
    func buttons() {
        #expect(difference(CGSize(width: 300, height: 60)) {
            HStack { Button("One") {}.buttonStyle(AccentButtonStyle()); Button("Two") {}.buttonStyle(FrostButtonStyle()) }.frame(width: 300, height: 60).background(.black)
        } < 0.04)
    }

    @Test("The menu bar panel")
    func panel() { #expect(difference(nil) { MenuBarContent() } < 0.08) }

    @Test("Settings")
    func settings() { #expect(difference(CGSize(width: 660, height: 480)) { BoostSettingsView() } < 0.04) }

    @Test("A theme brings the colour that suits it")
    func pair() {
        let was = (Look.shared.theme, Look.shared.accent)
        defer { (Look.shared.theme, Look.shared.accent) = was }
        for theme in Theme.allCases {
            Look.shared.choose(theme)
            #expect(Look.shared.theme == theme && Look.shared.accent == theme.accent)
        }
        #expect(Set(Theme.allCases.map(\.accent)).count == Theme.allCases.count)
    }
}
