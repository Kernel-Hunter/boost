import AppKit
import SwiftUI
@preconcurrency import UserNotifications

/// Whether macOS lets this app notify. An alert that is switched on here and
/// off in System Settings never arrives, and nothing else would say why.
@MainActor
public final class Notices: ObservableObject {
    public static let shared = Notices()
    @Published public private(set) var denied = false

    /// nil outside an app, where asking ends the process.
    private var center: UNUserNotificationCenter? { Bundle.main.bundleURL.pathExtension == "app" ? .current() : nil }

    private init() {
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Notices.shared.look() }
        }
        look()
    }

    public func look() {
        center?.getNotificationSettings { settings in
            let denied = settings.authorizationStatus == .denied
            Task { @MainActor in if Notices.shared.denied != denied { Notices.shared.denied = denied } }
        }
    }

    /// After an update nobody saw happen. Says nothing where notifications were
    /// never allowed: this is not worth asking for them.
    func updated(to version: String) {
        let content = UNMutableNotificationContent()
        content.title = "\(Edition.name) was updated"
        content.body = "You now have version \(version). It installed by itself."
        center?.add(UNNotificationRequest(identifier: "updated", content: content, trigger: nil))
    }

    public func ask() {
        center?.requestAuthorization(options: [.alert, .sound]) { _, _ in Task { @MainActor in Notices.shared.look() } }
    }
}

/// Shown beside alerts that are on while macOS keeps them back.
public struct NoticesHint: View {
    @ObservedObject private var notices = Notices.shared
    let on: Bool
    public init(on: Bool) { self.on = on }

    public var body: some View {
        if on, notices.denied {
            HStack(spacing: 8) {
                Label("Notifications for \(Edition.name) are off in System Settings, so no alert can arrive.", systemImage: "bell.slash")
                    .font(.system(size: 11)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button("Open Settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!)
                }
                .controlSize(.small)
            }
        }
    }
}
