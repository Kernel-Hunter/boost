import AppKit
import SwiftUI
import Testing
@testable import BoostKit

/// How long the main thread is held while a screen is only open and its figures
/// change. By hand, in an optimised build:
/// BOOST_HITCH=1 ./Scripts/test.sh -c release -Xswiftc -enable-testing --filter HitchProbe
@Suite("Hitch probe", .enabled(if: ProcessInfo.processInfo.environment["BOOST_HITCH"] != nil))
struct HitchProbeTests {
    @Test("Holding still") @MainActor func still() async {
        let old = ProcessInfo.processInfo.environment["BOOST_HITCH"] == "old"
        let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 1220, height: 760), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ContentView())
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        let only = ProcessInfo.processInfo.environment["BOOST_TAB"]
        for tab in [Tab.memory, .strays, .disk] where only == nil || only == tab.rawValue {
            TabSelection.shared.tab = tab
            _ = await heldUp(for: 2.5)
            let first = Engine.shared.readings
            var late: [Double] = []
            for _ in 0..<6 {
                if old { Engine.shared.refresh() } else { Engine.shared.refreshQuietly() }
                late += await heldUp(for: 1)
            }
            print("HITCH \(old ? "on main" : "quiet") \(tab): \(Engine.shared.readings - first) readings, \(late.count) frames late: \(late.sorted(by: >).prefix(10).map { Int($0) }) ms")
        }
    }
}

/// Lets the app live for a while, and notes every time the main thread was held.
/// It must give the thread back between looks: work that waits for the main
/// actor does not run inside a nested run loop, and nothing would be measured.
@MainActor
func heldUp(for seconds: Double) async -> [Double] {
    var late: [Double] = []
    var last = CACurrentMediaTime()
    let end = last + seconds
    while last < end {
        draw()
        try? await Task.sleep(for: .microseconds(500))
        let now = CACurrentMediaTime()
        if now - last > 0.008 { late.append((now - last) * 1000) }
        last = now
    }
    return late.sorted(by: >)
}

@MainActor
private func draw() {
    RunLoop.main.run(until: Date().addingTimeInterval(0.0005))
    CATransaction.flush()
}
