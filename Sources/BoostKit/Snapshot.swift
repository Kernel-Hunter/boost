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
        let borrowed = ["firstRunDismissed", "projectCutoffDays", "historyRange", "selectedTab", "diskSection", "askedAboutLook"]
        nonisolated(unsafe) let original = borrowed.map { ($0, UserDefaults.standard.object(forKey: $0)) }
        @Sendable func restoreSettings() {
            for (key, value) in original {
                if let value { UserDefaults.standard.set(value, forKey: key) }
                else { UserDefaults.standard.removeObject(forKey: key) }
            }
            UserDefaults.standard.synchronize()
        }
        // Also when it is stopped halfway.
        let stops = [SIGTERM, SIGINT, SIGHUP].map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .global())
            source.setEventHandler { restoreSettings(); _exit(1) }
            source.resume()
            return source
        }
        defer { withExtendedLifetime(stops) {} }
        // Screenshots show the app as it looks once the welcome card is gone.
        UserDefaults.standard.set(true, forKey: "firstRunDismissed")
        UserDefaults.standard.set(30, forKey: "projectCutoffDays")
        // Screenshots show the short range until a Mac has a day of readings.
        UserDefaults.standard.set(HistoryRange.twoHours.rawValue, forKey: "historyRange")

        #if DEBUG
        if CommandLine.arguments.contains("--sample") {
            UserDefaults.standard.set(HistoryRange.day.rawValue, forKey: "historyRange")
            Sample.write(to: directory)
            restoreSettings()
            exit(0)
        }
        #endif

        let engine = Engine.shared
        for _ in 0..<4 { engine.refresh() }

        for scheme in [ColorScheme.dark, ColorScheme.light] {
            let label = scheme == .dark ? "dark" : "light"
            let cardOnly = CommandLine.arguments.contains("--star-card-only")
            if !cardOnly {
                write(MenuBarContent(), size: nil, name: "popover-\(label)", scheme: scheme, settle: 0.5, to: directory)
                for page in MenuPanel.all.dropFirst() {
                    MenuPanel.shared.page = page.id
                    write(MenuBarContent(), size: nil, name: "popover-\(page.id)-\(label)", scheme: scheme, settle: 2.5, to: directory)
                }
                MenuPanel.shared.page = "memory"
            }

            for pane in SettingsEntry.all(adding: AddOns.settings.map { .init(id: $0.id, title: $0.title, symbol: $0.symbol) }) {
                write(BoostSettingsView(selection: SettingsSelection(pane.id)), size: CGSize(width: 980, height: 640),
                      name: "settings-\(pane.id)-\(label)", scheme: scheme, settle: 0.4, to: directory)
            }

            write(IconPicker().padding(24), size: nil, name: "icon-picker-\(label)", scheme: scheme, settle: 0.4, to: directory)
            write(StarCard(snoozed: false, onStar: {}, onLater: {}, onDismiss: {}, onHover: { _ in }).padding(24),
                  size: nil, name: "star-card-\(label)", scheme: scheme, settle: 0.5, to: directory)
            // `--star-card-only` renders just the star card and Settings, without listing this Mac's apps or scanning it.
            if cardOnly { continue }

            // `--only license` or `--only caches` draws a single screen.
            let args = CommandLine.arguments
            if let i = args.firstIndex(of: "--only"), args.indices.contains(i + 1) {
                if let section = DiskSection(rawValue: args[i + 1]) {
                    TabSelection.shared.tab = .disk
                    DiskSectionSelection.shared.section = section
                    if section == .caches, DiskEngine.shared.targets.isEmpty { DiskEngine.shared.scan() }
                    waitUntil(timeout: 90) { !DiskEngine.shared.scanning }
                } else {
                    TabSelection.shared.addOn = args[i + 1]
                }
                write(ContentView(), size: CGSize(width: 1180, height: 800),
                      name: "\(args[i + 1])-\(label)", scheme: scheme, settle: 2, to: directory)
                continue
            }

            // `--themes` draws the first screen once in each theme.
            if CommandLine.arguments.contains("--themes") {
                TabSelection.shared.tab = .memory
                let was = (Look.shared.theme, Look.shared.accent)
                for theme in Theme.allCases {
                    Look.shared.choose(theme)
                    write(ContentView(), size: CGSize(width: 1180, height: 800),
                          name: "theme-\(theme.rawValue)-\(label)", scheme: scheme, settle: 1.5, to: directory)
                }
                (Look.shared.theme, Look.shared.accent) = was
                continue
            }
            // `--memory-only` skips the tabs that scan the disk, which take minutes.
            let tabs: [Tab] = CommandLine.arguments.contains("--memory-only") ? [.memory] : Tab.allCases
            for tab in tabs where tab != .disk {
                UserDefaults.standard.set(tab.rawValue, forKey: "selectedTab")
                TabSelection.shared.tab = tab
                write(ContentView(), size: CGSize(width: 1180, height: 800),
                      name: "\(tab.rawValue)-\(label)", scheme: scheme, settle: 3, to: directory)
            }
            for addOn in AddOns.at(.sidebar) + AddOns.at(.disk) {
                if addOn.place == .disk {
                    TabSelection.shared.tab = .disk
                    DiskSectionSelection.shared.addOn = addOn.id
                } else {
                    TabSelection.shared.addOn = addOn.id
                }
                write(ContentView(), size: CGSize(width: 1180, height: 800),
                      name: "\(addOn.id)-\(label)", scheme: scheme, settle: 4, to: directory)
            }
            TabSelection.shared.addOn = nil
            DiskSectionSelection.shared.addOn = nil
            if CommandLine.arguments.contains("--add-ons-only") { continue }
            guard tabs.contains(.disk) else { continue }
            // The scans outlast any fixed settle time, so wait for them. The
            // lists show real files from this Mac: check before publishing.
            TabSelection.shared.tab = .disk
            DiskEngine.shared.scan()
            ProjectEngine.shared.scan()
            // `--no-files` leaves out your own folders, which macOS asks about.
            if !CommandLine.arguments.contains("--no-files") { LargeFileEngine.shared.scan() }
            ModelEngine.shared.scan()
            UninstallEngine.shared.load()
            waitUntil(timeout: 120) {
                !DiskEngine.shared.scanning && !ProjectEngine.shared.scanning && !LargeFileEngine.shared.scanning
                    && !ModelEngine.shared.scanning && !UninstallEngine.shared.loading
                    && UninstallEngine.shared.apps.allSatisfy { $0.bytes != nil }
            }
            for section in DiskSection.allCases {
                DiskSectionSelection.shared.section = section
                write(ContentView(), size: CGSize(width: 1180, height: 800),
                      name: "disk-\(section.rawValue)-\(label)", scheme: scheme, settle: 1.5, to: directory)
                if section == .caches {
                    DiskEngine.shared.selection = DiskScan.safeIDs(DiskEngine.shared.targets)
                    write(ContentView(), size: CGSize(width: 1180, height: 800),
                          name: "disk-caches-chosen-\(label)", scheme: scheme, settle: 1, to: directory)
                    DiskEngine.shared.selection = []
                } else if section == .apps, let app = UninstallEngine.shared.visibleApps.first {
                    UninstallEngine.shared.select(app)
                    write(ContentView(), size: CGSize(width: 1180, height: 800),
                          name: "disk-app-\(label)", scheme: scheme, settle: 3, to: directory)
                    UninstallEngine.shared.clearSelection()
                }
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

    /// `--sharp` draws three pixels for each point, for film and print.
    @MainActor
    private static func bitmap(for host: NSView) -> NSBitmapImageRep? {
        guard CommandLine.arguments.contains("--sharp") else { return host.bitmapImageRepForCachingDisplay(in: host.bounds) }
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(host.bounds.width * 3), pixelsHigh: Int(host.bounds.height * 3),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        rep?.size = host.bounds.size
        return rep
    }

    @MainActor
    static func write<V: View>(_ view: V, size: CGSize?, name: String, scheme: ColorScheme,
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
        // Wherever the pointer happens to be, nothing is hovered in a picture.
        window.ignoresMouseEvents = true
        window.backgroundColor = NSColor.windowBackgroundColor
        host.frame = frame
        window.contentView = host
        window.orderBack(nil)
        host.layoutSubtreeIfNeeded()

        // Give SwiftUI and the engines a few turns of the run loop to fill in.
        RunLoop.main.run(until: Date().addingTimeInterval(settle))
        host.layoutSubtreeIfNeeded()

        guard let rep = bitmap(for: host) else {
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
