import AppKit
import SwiftUI
import Testing
@testable import BoostKit

/// How long the main thread needs for one step of scrolling. Run by hand:
/// BOOST_SCROLL=1 ./Scripts/test.sh --filter ScrollProbe
@Suite("Scroll probe", .enabled(if: ProcessInfo.processInfo.environment["BOOST_SCROLL"] != nil))
struct ScrollProbeTests {
    @MainActor private func scroller(in view: NSView) -> [NSScrollView] {
        (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap { scroller(in: $0) }
    }

    @Test("Scrolling the first screen") @MainActor func dashboard() throws {
        TabSelection.shared.tab = .memory
        Engine.shared.refresh()
        let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 1180, height: 780), styleMask: [.borderless], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: ContentView())
        window.contentView = host
        window.orderBack(nil)
        for _ in 0..<40 { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        let all = scroller(in: host)
        let scroll = try #require(all.max { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) })
        let height = (scroll.documentView?.frame.height ?? 0) - scroll.contentView.bounds.height
        print("scrollers \(all.count) height \(height)")
        for (name, from, to) in [("cards", 0.0, min(300, height)), ("rows", min(500, height), min(1100, height))] {
            var times: [Double] = []
            for i in 0..<120 {
                let y = from + (to - from) * Double(i % 60) / 60
                let t = CACurrentMediaTime()
                scroll.contentView.scroll(to: NSPoint(x: 0, y: y)); scroll.reflectScrolledClipView(scroll.contentView)
                host.layoutSubtreeIfNeeded(); host.displayIfNeeded(); CATransaction.flush()
                times.append((CACurrentMediaTime() - t) * 1000)
                RunLoop.main.run(until: Date().addingTimeInterval(0.002))
            }
            times.sort()
            print("PROBE \(name): median \(String(format: "%.1f", times[60])) ms, worst tenth \(String(format: "%.1f", times[108])) ms, max \(String(format: "%.1f", times[119])) ms")
        }
        window.orderOut(nil)
    }
}
