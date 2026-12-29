import AppKit
import Combine
import Sparkle

/// In-app updates, through Sparkle.
///
/// Before this, updating meant noticing a release on GitHub, deleting the old
/// app and installing the new one by hand, and most people never did. Sparkle
/// reads a small feed (`SUFeedURL` in Info.plist), and when it lists a newer
/// version it shows the release and an Install button.
///
/// How it behaves:
/// - It checks when Boost opens, when you switch back to it, and every
///   five minutes. Sparkle's own schedule cannot go below an hour, so the timer
///   here does it. Boost lives in the
///   menu bar for days, so a check only at launch would miss every release made
///   after it started.
///   (`SUEnableAutomaticChecks` is on in Info.plist). If a newer version
///   exists, Sparkle shows the release notes and an Install button.
/// - It never installs without a click, until you turn on "Install updates
///   automatically" in Settings (or tick the same box in Sparkle's window).
///   `SUAllowsAutomaticUpdates` is on so that choice exists; the default stays off.
/// - It sends no system profile. `SUEnableSystemProfiling` is never set.
///
/// Every download is checked against the EdDSA key in Info.plist
/// (`SUPublicEDKey`) before anything is replaced, so a feed or zip someone
/// tampered with is refused.
/// Sparkle shows the alert for a check it started itself (not one you clicked)
/// at launch, or when the Mac has been idle for minutes. Otherwise it holds the
/// alert until you next switch to the app. Boost lives in the menu bar for days,
/// so that meant a new version could sit unseen until you opened Settings. This
/// takes over the timing: when a check finds an update, `onUpdate` fires at once.
@MainActor
private final class UpdateReminders: NSObject, @preconcurrency SPUStandardUserDriverDelegate {
    var onUpdate: (@MainActor (SUAppcastItem) -> Void)?

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool { false }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        guard !handleShowingUpdate, !state.userInitiated else { return }
        onUpdate?(update)
    }
}

@MainActor
public final class Updates: ObservableObject {
    public static let shared = Updates()

    /// False while a check is already running, and always false in a build
    /// that has no feed. The menu item and the button follow it.
    @Published public private(set) var canCheck = false

    /// Sparkle stores this itself, in the app's defaults. Mirrored here so
    /// SwiftUI can bind a toggle to it.
    @Published public var automaticallyChecks = false {
        didSet {
            guard isRunning, automaticallyChecks != updater.automaticallyChecksForUpdates else { return }
            updater.automaticallyChecksForUpdates = automaticallyChecks
        }
    }

    /// Download and install updates without asking each time. Off until chosen.
    @Published public var automaticallyInstalls = false {
        didSet {
            guard isRunning, automaticallyInstalls != updater.automaticallyDownloadsUpdates else { return }
            updater.automaticallyDownloadsUpdates = automaticallyInstalls
        }
    }

    /// Whether this build can update itself at all. `swift run`, the snapshot
    /// mode and the test runner have no Info.plist with a feed, and starting
    /// Sparkle there only produces an error dialog about a missing SUFeedURL.
    public let isAvailable: Bool

    /// Set when a check has found a newer version, for the Settings status line.
    @Published public private(set) var availableVersion: String?

    private let reminders: UpdateReminders
    private var promptedVersions: Set<String> = []
    private let controller: SPUStandardUpdaterController
    private var isRunning = false
    private var watchers: Set<AnyCancellable> = []
    private var timer: Timer?

    private var updater: SPUUpdater { controller.updater }

    private init() {
        let reminders = UpdateReminders()
        self.reminders = reminders
        controller = SPUStandardUpdaterController(
            startingUpdater: false, updaterDelegate: nil, userDriverDelegate: reminders)
        isAvailable = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil
    }

    /// Called once at launch. Starting the updater is not the same as checking:
    /// with automatic checks off, or not yet agreed to, it schedules nothing.
    public func start() {
        guard isAvailable, !isRunning else { return }
        reminders.onUpdate = { [weak self] update in self?.found(update) }
        controller.startUpdater()
        isRunning = true

        updater.publisher(for: \.canCheckForUpdates)
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.canCheck = $0 }
            .store(in: &watchers)
        updater.publisher(for: \.automaticallyDownloadsUpdates)
            .receive(on: RunLoop.main)
            .sink { [weak self] value in
                guard let self, self.automaticallyInstalls != value else { return }
                self.automaticallyInstalls = value
            }
            .store(in: &watchers)
        // Tell the person about a new version when they open Boost, not up to a
        // day later. A background check shows a window only if there is an update.
        if updater.automaticallyChecksForUpdates { updater.checkForUpdatesInBackground() }
        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in self?.checkIfStale() }
            .store(in: &watchers)
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            MainActor.assumeIsolated { Updates.shared.checkIfStale() }
        }
        timer?.tolerance = 15
        updater.publisher(for: \.automaticallyChecksForUpdates)
            .receive(on: RunLoop.main)
            .sink { [weak self] value in
                guard let self, self.automaticallyChecks != value else { return }
                self.automaticallyChecks = value
            }
            .store(in: &watchers)
    }

    /// A check found a newer version. Say so right away, once per version per run:
    /// bring Boost forward and let Sparkle show the release and the Install button.
    /// "Remind Me Later" is respected until Boost is opened again, and the version
    /// stays in the Settings status line meanwhile.
    private func found(_ update: SUAppcastItem) {
        availableVersion = update.displayVersionString
        guard promptedVersions.insert(update.versionString).inserted else { return }
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    /// Seconds between two checks.
    nonisolated static let interval: TimeInterval = 300

    nonisolated static func isDue(last: Date?, now: Date = Date()) -> Bool {
        guard let last else { return true }
        // A clock set back must not stop the checks until it catches up.
        return abs(now.timeIntervalSince(last)) >= interval
    }

    /// Runs on the timer and when you switch back to Boost. Never while a check,
    /// a download or Sparkle's window is already busy.
    private func checkIfStale() {
        guard isRunning, updater.automaticallyChecksForUpdates, !updater.sessionInProgress,
              Self.isDue(last: updater.lastUpdateCheckDate) else { return }
        updater.checkForUpdatesInBackground()
    }

    /// The "Check for Updates…" action. Boost is often in the background when
    /// this is clicked, because it was clicked from the menu bar popover or a
    /// Settings window that does not own focus, and Sparkle's window would then
    /// open behind whatever app is in front. So come forward first.
    public func checkForUpdates() {
        guard isRunning else { return }
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    /// When the last check finished, for the Settings window. Nil if never.
    public var lastChecked: Date? { isRunning ? updater.lastUpdateCheckDate : nil }
}
