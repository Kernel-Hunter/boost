import Testing
import AppKit
import SwiftUI
@testable import BoostKit

/// Real mouse events through a real window. Pressing by accessibility skips
/// whatever lies in the way of a mouse, so it proves nothing about a click.
@MainActor
@Suite("Clicks", .serialized)
struct ClickTests {
    private final class FrontWindow: NSWindow {
        override var isKeyWindow: Bool { true }
        override var canBecomeKey: Bool { true }
        override func constrainFrameRect(_ r: NSRect, to screen: NSScreen?) -> NSRect { r }
    }
    private final class Count { var n = 0 }

    private func wait(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }

    private func clicks<V: View>(at points: [CGPoint], on view: V) {
        _ = NSApplication.shared
        let size = NSSize(width: 600, height: 400)
        let window = FrontWindow(contentRect: NSRect(origin: NSPoint(x: -6000, y: 0), size: size), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        host.safeAreaRegions = []
        window.contentView = host
        window.orderFrontRegardless()
        wait(0.4)
        for point in points {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                window.sendEvent(NSEvent.mouseEvent(with: type, location: NSPoint(x: point.x, y: size.height - point.y), modifierFlags: [],
                                                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                                                    eventNumber: 1, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0)!)
                wait(0.05)
            }
        }
        wait(0.1)
        window.close()
    }

    @Test("A plain button is reached, so the test itself works")
    func plain() {
        let count = Count()
        clicks(at: [CGPoint(x: 300, y: 200)], on: Button("Press here") { count.n += 1 }.buttonStyle(.plain))
        #expect(count.n == 1)
    }

    @Test("A card does not catch clicks meant for the cards before it")
    func cards() {
        let first = Count(), second = Count()
        let view = VStack(spacing: 0) {
            Button("Press here") { first.n += 1 }.boostButton().frame(width: 500, height: 150).boostSurface()
            Button("Press here") { second.n += 1 }.boostButton().frame(width: 500, height: 150).boostSurface()
        }
        clicks(at: [CGPoint(x: 300, y: 125), CGPoint(x: 300, y: 275)], on: view.frame(width: 600, height: 400).boostBackdrop())
        #expect(first.n == 1)
        #expect(second.n == 1)
    }
}
