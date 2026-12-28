import Testing
import AppKit
import SwiftUI
@testable import BoostKit

@MainActor
@Suite("Window buttons")
struct WindowButtonsTests {
    /// A window like Boost's own: content all the way up, under a clear title bar.
    private func window() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 640),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        let content = NSView(frame: NSRect(x: 0, y: 0, width: 1000, height: 640))
        window.contentView = content
        return window
    }

    @Test("They sit inside the sidebar, and still take clicks there")
    func place() throws {
        let window = window()
        let frame = try #require(window.contentView?.superview)
        window.contentView?.addSubview(WindowButtons.Mover())
        let close = try #require(window.standardWindowButton(.closeButton))
        let at = close.convert(close.bounds, to: nil)
        #expect(at.minX == 24)
        #expect(window.frame.height - at.maxY == 22)
        let hit = frame.hitTest(NSPoint(x: at.midX, y: at.midY))
        #expect(hit === close)
        // macOS moves them back by itself, for one when the appearance changes.
        close.setFrameOrigin(NSPoint(x: 9, y: 9))
        #expect(close.frame.minX == 24)
    }

    @Test("A click on the top bar reaches the top bar, not the title bar over it", arguments: [12.0, 20, 28, 40])
    func topBar(fromTop: Double) throws {
        let window = window()
        let host = NSHostingView(rootView: Button("Free Memory") {}.buttonStyle(AccentButtonStyle())
            .frame(width: 1000, height: 640, alignment: .topTrailing).background(WindowButtons()))
        host.frame = NSRect(x: 0, y: 0, width: 1000, height: 640)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let hit = try #require(window.contentView?.superview?.hitTest(NSPoint(x: 950, y: 640 - fromTop)))
        #expect(hit === host || hit.isDescendant(of: host))
    }
}
