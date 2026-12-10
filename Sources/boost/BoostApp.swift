import SwiftUI
import BoostKit

@main
struct BoostApp: App {
    @ObservedObject private var engine = Engine.shared

    init() {
        if let directory = Snapshot.requestedDirectory() {
            MainActor.assumeIsolated { Snapshot.run(to: directory) }
        }
        MainActor.assumeIsolated {
            Updates.shared.start()
            StarPromptController.shared.start()
        }
    }

    var body: some Scene {
        WindowGroup("Boost") {
            ContentView()
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1040, height: 760)
        .commands {
            CommandGroup(replacing: .newItem) {}
            // Under the app name, next to About, where Mac apps put it.
            CommandGroup(after: .appInfo) {
                CheckForUpdatesButton()
                StarOnGitHubButton()
            }
            CommandGroup(after: .toolbar) {
                Button("Refresh") { Engine.shared.refresh() }
                    .keyboardShortcut("r", modifiers: .command)
                Button("Resume Everything") { Engine.shared.resumeEverything() }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
            }
        }

        // Memory pressure is worth knowing before you go looking for it, and the
        // moment you want this app is the moment the Mac is too slow to go
        // hunting for its window.
        MenuBarExtra {
            MenuBarContent()
        } label: {
            MenuBarLabel(engine: engine)
        }
        .menuBarExtraStyle(.window)

        Settings {
            BoostSettingsView()
        }
    }
}
