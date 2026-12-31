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

    @Test("A row in the list of apps is reached over its whole height, not only at its top")
    func rows() {
        let counts = (0..<4).map { _ in Count() }
        let view = ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(0..<4, id: \.self) { i in
                    Button { counts[i].n += 1 } label: {
                        Color.clear.frame(height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                        .background(CardSlice(top: i == 0, bottom: i == 3))
                }
            }
        }
        // Near the top, in the middle and near the bottom of every row.
        for place in [4.0, 22, 40] {
            counts.forEach { $0.n = 0 }
            clicks(at: (0..<4).map { CGPoint(x: 300, y: Double($0) * 44 + place) }, on: view)
            #expect(counts.map(\.n) == [1, 1, 1, 1], "\(place) points down: \(counts.map(\.n))")
        }
    }

    @Test("The boxes of real app rows are ticked by a click, near their top and near their bottom")
    func boxes() {
        for place in [15.0, 22, 29] {
            // Its own engine, which ticks some real apps by itself: only the test's rows count.
            let engine = Engine()
            let items = (0..<3).map {
                Item(baseID: "test.row.\($0)", id: "test.row.\($0)", name: "Row \($0)", category: .app, isAppleSoftware: false,
                     pids: [999_990 + pid_t($0)], rssBytes: 1_000_000, rssKnown: true, cpu: 0, isPaused: false, bundlePath: nil, runningAppPID: nil)
            }
            let view = ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(items) { item in
                        ItemRow(engine: engine, item: item, largest: 1, selected: false, kept: false, sleeps: false, growth: nil)
                            .frame(height: 44).background(CardSlice())
                    }
                }
            }
            clicks(at: (0..<3).map { CGPoint(x: 44, y: Double($0) * 44 + place) }, on: view)
            let ticked = engine.selection.filter { $0.hasPrefix("test.row.") }.sorted()
            #expect(ticked == items.map(\.id), "\(place) points down: \(ticked)")
        }
    }
}
