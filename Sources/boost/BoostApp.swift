import SwiftUI
import BoostKit

@main
struct BoostApp: App {
    @NSApplicationDelegateAdaptor(BoostDelegate.self) private var delegate

    init() {
        if let directory = Snapshot.requestedDirectory() {
            MainActor.assumeIsolated { Snapshot.run(to: directory) }
        }
    }

    // Nothing here observes the engine. This body describes every window and
    // menu, and it used to be worked out again on every memory reading.
    var body: some Scene {
        Window("Boost", id: AppWindows.mainID) {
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
final class BoostDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Memory use is worth knowing before you go looking for it, so the
        // menu bar item is there whether or not the window is.
        StatusItemController.shared.start()
        Updates.shared.start()
        DiskEngine.shared.startSchedule()
        StarPromptController.shared.start()
        if CommandLine.arguments.contains("--popover") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { StatusItemController.shared.click() }
        }
    }

    /// Boost lives in the menu bar, so closing its window is not quitting it.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
