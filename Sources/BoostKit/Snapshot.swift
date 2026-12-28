import SwiftUI
import AppKit

/// Renders views to PNG files and exits: `Boost --snapshot <directory>`.
///
/// Each view is hosted in a real, offscreen AppKit window and drawn from there,
/// so lists, buttons and materials come out as they do on screen. Screenshots
/// for the README should be made this way, from the real views with real data,
/// rather than from a mockup.
public enum Snapshot {

    public static func requestedDirectory() -> URL? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--snapshot"), args.indices.contains(i + 1) else { return nil }
        return URL(fileURLWithPath: args[i + 1], isDirectory: true)
    }

    @MainActor
    public static func run(to directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        RenderMode.offscreen = true
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        // The render borrows a few settings. They are put back before exit so
        // running it on your own Mac does not change your preferences.
        let borrowed = ["firstRunDismissed", "projectCutoffDays", "historyRange", "selectedTab"]
        let original = borrowed.map { ($0, UserDefaults.standard.object(forKey: $0)) }
        func restoreSettings() {
            for (key, value) in original {
                if let value { UserDefaults.standard.set(value, forKey: key) }
                else { UserDefaults.standard.removeObject(forKey: key) }
            }
            UserDefaults.standard.synchronize()
        }
        // Screenshots show the app as it looks once the welcome card is gone.
        UserDefaults.standard.set(true, forKey: "firstRunDismissed")
        UserDefaults.standard.set(30, forKey: "projectCutoffDays")
        // Screenshots show the short range until a Mac has a day of readings.
        UserDefaults.standard.set(HistoryRange.twoHours.rawValue, forKey: "historyRange")

        let engine = Engine.shared
        for _ in 0..<4 { engine.refresh() }

        for scheme in [ColorScheme.dark, ColorScheme.light] {
            let label = scheme == .dark ? "dark" : "light"
            let cardOnly = CommandLine.arguments.contains("--star-card-only")
            if !cardOnly {
                write(MenuBarContent(), size: nil, name: "popover-\(label)", scheme: scheme, settle: 0.5, to: directory)
            }

            for pane in SettingsPane.allCases {
                write(BoostSettingsView(pane: pane), size: CGSize(width: 660, height: 480),
                      name: "settings-\(pane.rawValue)-\(label)", scheme: scheme, settle: 0.4, to: directory)
            }

            write(StarCard(snoozed: false, onStar: {}, onLater: {}, onDismiss: {}, onHover: { _ in }).padding(24),
                  size: nil, name: "star-card-\(label)", scheme: scheme, settle: 0.5, to: directory)
            // `--star-card-only` renders just the star card and Settings, without listing this Mac's apps or scanning it.
            if cardOnly { continue }

            // `--memory-only` skips the tabs that scan the disk, which take minutes.
            let tabs: [Tab] = CommandLine.arguments.contains("--memory-only") ? [.memory] : Tab.allCases
            for tab in tabs {
                UserDefaults.standard.set(tab.rawValue, forKey: "selectedTab")
                // The app scans this tab only when you press Scan, so the
                // render does it for you. The list shows real files from this
                // Mac, so check it before it goes anywhere public.
                // The disk, projects and model scans can outlast any fixed
                // settle time on a Mac with big caches, which left the Disk tab
                // on "Measuring…". Wait for them to finish instead.
                var waitFor: (@MainActor () -> Bool)?
                switch tab {
                case .largeFiles:
                    LargeFileEngine.shared.scan()
                    waitFor = { !LargeFileEngine.shared.scanning }
                case .disk:
                    DiskEngine.shared.scan()
                    waitFor = { !DiskEngine.shared.scanning }
                case .projects:
                    ProjectEngine.shared.scan()
                    waitFor = { !ProjectEngine.shared.scanning }
                case .aiModels:
                    ModelEngine.shared.scan()
                    waitFor = { !ModelEngine.shared.scanning }
                default: break
                }
                if let waitFor { waitUntil(timeout: 120, waitFor) }
                write(ContentView(), size: CGSize(width: 1040, height: 760),
                      name: "\(tab.rawValue)-\(label)", scheme: scheme,
                      settle: tab == .memory ? 3.0 : 12.0, to: directory)
            }
        }
        restoreSettings()
        exit(0)
    }

    /// Runs the main run loop until `condition` is true or `timeout` seconds
    /// pass. Returns whether the condition was met.
    @MainActor
    @discardableResult
    static func waitUntil(timeout: TimeInterval, poll: TimeInterval = 0.1,
                          _ condition: @MainActor () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() >= deadline { return false }
            RunLoop.main.run(until: Date().addingTimeInterval(poll))
        }
        return true
    }

    @MainActor
    private static func write<V: View>(_ view: V, size: CGSize?, name: String, scheme: ColorScheme,
                                       settle: TimeInterval, to directory: URL) {
        let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        NSApp.appearance = appearance
        let host = NSHostingView(rootView: view
            .background(Color(nsColor: .windowBackgroundColor))
            .environment(\.colorScheme, scheme))
        host.appearance = appearance
        let finalSize = size ?? host.fittingSize
        let frame = NSRect(origin: .zero, size: finalSize)

        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = appearance
        window.backgroundColor = NSColor.windowBackgroundColor
        host.frame = frame
        window.contentView = host
        window.orderBack(nil)
        host.layoutSubtreeIfNeeded()

        // Give SwiftUI and the engines a few turns of the run loop to fill in.
        RunLoop.main.run(until: Date().addingTimeInterval(settle))
        host.layoutSubtreeIfNeeded()

        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            FileHandle.standardError.write(Data("snapshot failed: \(name)\n".utf8))
            return
        }
        appearance?.performAsCurrentDrawingAppearance {
            host.cacheDisplay(in: host.bounds, to: rep)
        }
        guard let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: directory.appendingPathComponent("\(name).png"))
        window.orderOut(nil)
    }
}
