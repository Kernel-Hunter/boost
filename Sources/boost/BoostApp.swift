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

    var body: some Scene { BoostScene() }
}
