import SwiftUI
import Combine

/// A screen another build adds to Boost's sidebar.
///
/// Boost itself registers none. This is the seam that lets a separate app be
/// built on BoostKit without a copy of its code.
public struct AddOn: Identifiable {
    public let id: String
    public let title: String
    public let symbol: String
    public let help: String
    public let content: @MainActor () -> AnyView

    public init<V: View>(id: String, title: String, symbol: String, help: String,
                         @ViewBuilder content: @escaping @MainActor () -> V) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.help = help
        self.content = { AnyView(content()) }
    }
}

@MainActor
public enum AddOns {
    /// Set before the first window opens.
    public static var all: [AddOn] = []
}

/// Which app this is. A build with another name keeps its files apart, so two
/// of them never write to the same history or the same list of paused apps.
public enum Edition {
    public static let name = Bundle.main.object(forInfoDictionaryKey: "BoostEdition") as? String ?? "Boost"

    public static var supportFolder: URL {
        FileManager.default.homeDirectoryForCurrentUser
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
    public var reading: Reading {
        Reading(used: mem.used, total: mem.total, swap: mem.swapUsed,
                level: mem.level == .easy ? 0 : mem.level == .moderate ? 1 : 2,
                apps: items.filter { $0.category != .system }
                    .map { .init(name: $0.name, bytes: $0.rssBytes, cpu: $0.cpu) })
    }
}

/// Shows up in the overview's history like Boost's own cleaning.
@MainActor
public func recordRemoval(_ what: String, bytes: UInt64) {
    CleanHistory.shared.add(what, bytes: bytes, trashed: true)
}

/// Boost's window, menus and commands.
public struct BoostScene: Scene {
    public init() {}

    // Nothing here observes the engine. This body describes every window and
    // menu, and it used to be worked out again on every memory reading.
    public var body: some Scene {
        Window(Edition.name, id: AppWindows.mainID) {
            ContentView()
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1040, height: 760)
        .commands {
            // Under the app name, next to About, where Mac apps put it.
            CommandGroup(after: .appInfo) {
                CheckForUpdatesButton()
                StarOnGitHubButton()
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
        // Memory use is worth knowing before you go looking for it, so the
        // menu bar item is there whether or not the window is.
        StatusItemController.shared.start()
        Updates.shared.start()
        DiskEngine.shared.startSchedule()
        if AddOns.all.isEmpty { StarPromptController.shared.start() }
        if CommandLine.arguments.contains("--popover") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { StatusItemController.shared.click() }
        }
    }

    /// Boost lives in the menu bar, so closing its window is not quitting it.
    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
