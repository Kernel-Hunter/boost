import AppKit
import SwiftUI

/// Opens Boost's windows from anywhere: the popover, a shortcut, the menu.
///
/// SwiftUI only opens windows from inside its own scenes. The popover is not
/// one, and the old way of asking for Settings by selector has done nothing
/// since macOS 14, so both windows are reached from here.
@MainActor
public enum AppWindows {
    public static let mainID = "main"

    /// Handed over by the main window when it first appears.
    static var openMainWindow: (() -> Void)?
    private static var settings: NSWindow?

    /// False until the main window has been made once.
    static var canShowMain: Bool {
        openMainWindow != nil || NSApp.windows.contains { $0.identifier?.rawValue.hasPrefix(mainID) == true }
    }

    public static func showMain(tab: Tab? = nil) {
        if let tab { TabSelection.shared.tab = tab }
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first(where: { $0.identifier?.rawValue.hasPrefix(mainID) == true }) {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        } else if let openMainWindow {
            openMainWindow()
        } else {
            // Never opened this run: the same as clicking the Dock icon.
            NSWorkspace.shared.open(Bundle.main.bundleURL)
        }
    }

    /// Whether macOS started the app at login, and not the person.
    nonisolated static func isLogin(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventID == AEEventID(kAEOpenApplication) else { return false }
        return event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }

    /// At login the menu bar item is enough, unless the window was asked for.
    nonisolated static func staysInMenuBar(_ event: NSAppleEventDescriptor?, store: UserDefaults = .standard) -> Bool {
        isLogin(event) && !store.bool(forKey: windowAtLoginKey)
    }
    nonisolated static let windowAtLoginKey = "windowAtLogin"

    /// SwiftUI opens the window anyway, at a moment of its own, so it is put
    /// away as soon as it is there. Hidden, not closed: the next click shows it.
    static func stayInMenuBar(tries: Int = 40) {
        if let window = NSApp.windows.first(where: { $0.identifier?.rawValue.hasPrefix(mainID) == true }) {
            window.alphaValue = 0
            // Once SwiftUI has finished putting it up.
            DispatchQueue.main.async { window.orderOut(nil); window.alphaValue = 1 }
        } else if tries > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { stayInMenuBar(tries: tries - 1) }
        }
    }

    public static func showSettings() {
        if settings == nil {
            let host = NSHostingController(rootView: BoostSettingsView())
            host.sizingOptions = .preferredContentSize
            // The title bar floats over the sidebar, so it takes no room.
            host.safeAreaRegions = []
            let window = NSWindow(contentViewController: host)
            window.title = "\(Edition.name) Settings"
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isReleasedWhenClosed = false
            window.center()
            settings = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settings?.makeKeyAndOrderFront(nil)
    }
}

/// Moves the close, minimise and zoom buttons in from the corner, so they sit
/// inside the floating sidebar. macOS puts them back whenever the window
/// changes, so they are moved again each time.
struct WindowButtons: NSViewRepresentable {
    func makeNSView(context: Context) -> Mover { Mover() }
    func updateNSView(_ view: Mover, context: Context) {}

    final class Mover: NSView {
        private static let inset = CGPoint(x: 24, y: 22)

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard let window else { return }
            // A new appearance, title or toolbar lays the title bar out again
            // without a word from the window, so the button itself is watched.
            if let button = window.standardWindowButton(.closeButton) {
                button.postsFrameChangedNotifications = true
                NotificationCenter.default.addObserver(self, selector: #selector(place), name: NSView.frameDidChangeNotification, object: button)
            }
            for name in [NSWindow.didResizeNotification, NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification,
                         NSWindow.didExitFullScreenNotification, NSWindow.didEndLiveResizeNotification,
                         // After every pass of the event loop. A new appearance
                         // swaps the buttons for new ones and says nothing else.
                         NSWindow.didUpdateNotification] {
                NotificationCenter.default.addObserver(self, selector: #selector(place), name: name, object: window)
            }
            place()
            DispatchQueue.main.async { [weak self] in self?.place() }
        }

        private var placing = false

        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            DispatchQueue.main.async { [weak self] in self?.place() }
        }

        @objc private func place() {
            guard !placing, let window, !window.styleMask.contains(.fullScreen) else { return }
            let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap(window.standardWindowButton)
            guard buttons.count == 3, let bar = buttons[0].superview, let holder = bar.superview else { return }
            placing = true
            defer { placing = false }
            let size = buttons[0].frame.size, gap = buttons[1].frame.minX - buttons[0].frame.minX
            let height = Self.inset.y * 2 + size.height - 16
            let there = NSPoint(x: Self.inset.x, y: height - Self.inset.y - size.height)
            guard buttons[0].frame.origin != there || holder.frame.height != height else { return }
            holder.frame = NSRect(x: 0, y: window.frame.height - height, width: holder.frame.width, height: height)
            for (i, button) in buttons.enumerated() {
                button.setFrameOrigin(NSPoint(x: Self.inset.x + CGFloat(i) * gap, y: height - Self.inset.y - size.height))
            }
        }
    }
}

/// Empty space along the top that moves the window, as a title bar would.
struct DragStrip: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Strip() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class Strip: NSView {
        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 { window?.performZoom(nil) } else { window?.performDrag(with: event) }
        }
    }
}
