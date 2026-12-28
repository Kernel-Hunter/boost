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

    public static func showSettings() {
        if settings == nil {
            let host = NSHostingController(rootView: BoostSettingsView())
            host.sizingOptions = .preferredContentSize
            // The title bar floats over the sidebar, so it takes no room.
            host.safeAreaRegions = []
            let window = NSWindow(contentViewController: host)
            window.title = "Boost Settings"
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
