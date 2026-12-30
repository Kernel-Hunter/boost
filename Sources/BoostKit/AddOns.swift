import SwiftUI
import Combine

/// A screen another build adds, to the sidebar or as a section of Disk Space.
///
/// Boost itself registers none. This is the seam that lets a separate app be
/// built on BoostKit without a copy of its code.
public struct AddOn: Identifiable {
    public enum Place: Sendable { case sidebar, disk }

    public let id: String
    public let place: Place
    public let title: String
    public let symbol: String
    public let help: String
    public let content: @MainActor () -> AnyView
    /// Shown, but not part of this app.
    var locked = false

    public init<V: View>(id: String, place: Place = .sidebar, title: String, symbol: String, help: String,
                         @ViewBuilder content: @escaping @MainActor () -> V) {
        self.id = id
        self.place = place
        self.title = title
        self.symbol = symbol
        self.help = help
        self.content = { AnyView(content()) }
    }
}

/// A subject another build adds to Settings, before Updates.
public struct SettingsPage: Identifiable {
    public let id: String
    public let title: String
    public let symbol: String
    public let content: @MainActor () -> AnyView

    public init<V: View>(id: String, title: String, symbol: String, @ViewBuilder content: @escaping @MainActor () -> V) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.content = { AnyView(content()) }
    }
}

@MainActor
public enum AddOns {
    /// Set before the first window opens, like `all`.
    public static var settings: [SettingsPage] = []
    /// Fills the added screens with invented figures, when `Edition.invented`.
    public static var invent: @MainActor () -> Void = {}
    /// Added screens in another state, each one more picture: its name, the
    /// screen, and what to do before it is drawn.
    public static var moreViews: [(name: String, id: String, before: @MainActor () -> Void)] = []
    /// Whether another build is in the middle of something a restart would cut off.
    public static var working: @MainActor () -> Bool = { false }
    /// The same for everything together.
    static var isWorking: Bool {
        let disk = DiskEngine.shared
        return working() || Engine.shared.isWorking || disk.scanning || disk.cleaning || LargeFileEngine.shared.scanning
            || ModelEngine.shared.scanning || ProjectEngine.shared.scanning || UninstallEngine.shared.scanningLeftovers
    }
    /// Changing something right now, which a restart would leave half done.
    static var isCleaning: Bool { working() || Engine.shared.busy != nil || DiskEngine.shared.cleaning }
    /// Opens the main window on one of the added screens.
    public static func open(_ id: String) { TabSelection.shared.addOn = id; AppWindows.showMain() }
    /// The same for one that is a section of Disk Space.
    public static func openDisk(_ id: String) { DiskSectionSelection.shared.addOn = id; AppWindows.showMain(tab: .disk) }
    /// Set before the first window opens.
    public static var all: [AddOn] = []
    static func at(_ place: AddOn.Place) -> [AddOn] {
        shown(registered: all, hidden: Look.simple || UserDefaults.standard.bool(forKey: "hidePro")).filter { $0.place == place }
    }
}

/// Which app this is. A build with another name keeps its files apart, so two
/// of them never write to the same history or the same list of paused apps.
public enum Edition {
    public static let name = Bundle.main.object(forInfoDictionaryKey: "BoostEdition") as? String ?? "Boost"

    /// The screens show invented figures: `--snapshot <directory> --sample`, in
    /// debug builds only. Nothing on this Mac may be read or kept then.
    public static let invented: Bool = {
        #if DEBUG
        return CommandLine.arguments.contains("--snapshot") && CommandLine.arguments.contains("--sample")
        #else
        return false
        #endif
    }()

    public static var supportFolder: URL {
        // A folder of its own, which starts empty and is gone afterwards.
        if invented { return FileManager.default.temporaryDirectory.appending(path: "boost-invented-\(getpid())", directoryHint: .isDirectory) }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/\(name)", isDirectory: true)
    }
}

/// One reading of the Mac, for code outside BoostKit.
public struct Reading: Sendable {
    public struct App: Sendable {
        public let name: String
        public let bytes: UInt64
        /// Percent of one core.
        public let cpu: Double
    }
    public let used: UInt64
    public let total: UInt64
    public let swap: UInt64
    /// 0 fine, 1 getting tight, 2 run out: the kernel's own verdict.
    public let level: Int
    public let apps: [App]
}

extension Engine {
    /// Share of all cores in use, by everything on the Mac.
    public var processorUse: Double? { processor }
    public var batteryHeat: Double? { chip.batteryHeat }

    /// Which app each process belongs to, so a browser's twenty helpers count as
    /// one browser.
    public var owners: [Int32: (name: String, path: String?)] {
        items.reduce(into: [:]) { out, item in
            for pid in item.pids { out[pid] = (item.name, item.bundlePath) }
        }
    }

    public var reading: Reading {
        Reading(used: mem.used, total: mem.total, swap: mem.swapUsed,
                level: mem.level == .easy ? 0 : mem.level == .moderate ? 1 : 2,
                apps: items.filter { $0.category != .system }
                    .map { .init(name: $0.name, bytes: $0.rssBytes, cpu: $0.cpu) })
    }
}

/// Shows up in the overview's history like Boost's own cleaning.
@MainActor @discardableResult
public func recordRemoval(_ what: String, bytes: UInt64) -> UUID {
    CleanHistory.shared.add(what, bytes: bytes, trashed: true)
}

/// For an undo.
@MainActor
public func takeBackRemoval(_ id: UUID) { CleanHistory.shared.takeBack(id) }

/// Boost's window, menus and commands.
public struct BoostScene: Scene {
    public init() {}

    // Nothing here observes the engine. This body describes every window and
    // menu, and it used to be worked out again on every memory reading.
    public var body: some Scene {
        Window(Edition.name, id: AppWindows.mainID) {
            ContentView()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1220, height: 760)
        .commands {
            // Under the app name, next to About, where Mac apps put it.
            CommandGroup(after: .appInfo) {
                CheckForUpdatesButton()
                StarOnGitHubButton()
            }
            CommandGroup(replacing: .help) {
                Button("Report a Problem or an Idea…") {
                    AppWindows.showMain()
                    Feedback.shared.show()
                }
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { AppWindows.showSettings() }
                    .keyboardShortcut(",", modifiers: .command)
            }
            CommandGroup(after: .toolbar) {
                Button("Refresh") { Engine.shared.refresh() }
                    .keyboardShortcut("r", modifiers: .command)
                Button("Resume Everything") { Engine.shared.resumeEverything() }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
            }
        }
    }
}

@MainActor
public final class BoostDelegate: NSObject, NSApplicationDelegate {
    public func applicationDidFinishLaunching(_ notification: Notification) {
        let quiet = Updates.cameBackQuietly()
        if quiet || AppWindows.staysInMenuBar(NSAppleEventManager.shared().currentAppleEvent) { AppWindows.stayInMenuBar(givingBack: quiet) }
        if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
           Updates.noteVersion(version) {
            if quiet { Notices.shared.updated(to: version) } else { Updates.shared.tell(.updated(version)) }
        }
        Notices.shared.listen()
        Look.shared.apply()
        Look.shared.applyIcon()
        // Memory use is worth knowing before you go looking for it, so the
        // menu bar item is there whether or not the window is.
        StatusItemController.shared.start()
        Updates.shared.start()
        Problems.shared.start()
        ShareAsk.shared.opened()
        DiskEngine.shared.startSchedule()
        if AddOns.all.isEmpty { StarPromptController.shared.start() }
        if CommandLine.arguments.contains("--popover") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { StatusItemController.shared.click() }
        }
    }

    /// A click in the Dock, or opening the app again, while no window shows.
    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        // With no window made yet, SwiftUI makes it, and only when told true.
        guard !hasVisibleWindows, AppWindows.canShowMain else { return true }
        AppWindows.showMain()
        return false
    }

    /// Boost lives in the menu bar, so closing its window is not quitting it.
    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
