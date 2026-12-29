import AppKit
import ServiceManagement

/// Start at login, through the system's own login item list.
///
/// Registered with SMAppService, so it appears in System Settings under Login
/// Items where it can be switched off without opening Boost. macOS can refuse,
/// most often when the app is not in /Applications, and the refusal is shown
/// as it is rather than swallowed.
@MainActor
public final class LoginItemModel: ObservableObject {
    @Published public private(set) var enabled: Bool
    @Published public private(set) var problem: String?

    public static let shared = LoginItemModel()

    private init() {
        enabled = SMAppService.mainApp.status == .enabled
        // It can be switched in System Settings too.
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { LoginItemModel.shared.look() }
        }
    }

    private func look() {
        let now = SMAppService.mainApp.status == .enabled
        guard now != enabled else { return }
        enabled = now
        problem = nil
    }

    public func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            problem = nil
        } catch {
            problem = "macOS would not allow it: \(error.localizedDescription)"
        }
        enabled = SMAppService.mainApp.status == .enabled
        if SMAppService.mainApp.status == .requiresApproval {
            problem = "Allow \(Edition.name) under System Settings, General, Login Items."
        }
    }
}
