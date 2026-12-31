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
/// - A new version is downloaded and goes in as soon as nobody is using Boost,
///   and Boost comes back in the menu bar. While the window is open it says so in
///   the sidebar and waits for you. `SUAutomaticallyUpdate` in Info.plist makes
///   that the default. "Install updates by itself" in Settings turns it off, and
///   then Sparkle's window asks each time.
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

/// A version you were already told about is not opened again by a check in the
/// background. It would sit there unseen and hold up every later check.
@MainActor
private final class UpdateFilter: NSObject, @preconcurrency SPUUpdaterDelegate {
    var known: (@MainActor (String) -> Bool)?
    var ready: (@MainActor (SUAppcastItem, @escaping () -> Void) -> Void)?
    /// A download began, and whether a check in the background led to it.
    var downloading: (@MainActor (SUAppcastItem, Bool) -> Void)?
    var stopped: (@MainActor () -> Void)?
    private var inBackground = false

    func updater(_ updater: SPUUpdater, willDownloadUpdate item: SUAppcastItem, with request: NSMutableURLRequest) {
        downloading?(item, inBackground)
    }

    func updater(_ updater: SPUUpdater, failedToDownloadUpdate item: SUAppcastItem, error: Error) { stopped?() }
    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) { stopped?() }

    /// Downloaded and checked. Sparkle alone would wait until Boost quits, and an
    /// app in the menu bar runs for weeks. It still installs at quitting too.
    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock immediateInstallHandler: @escaping () -> Void) -> Bool {
        guard let ready else { return false }
        ready(item, immediateInstallHandler)
        return true
    }

    func updater(_ updater: SPUUpdater, shouldProceedWithUpdate item: SUAppcastItem, updateCheck: SPUUpdateCheck) throws {
        inBackground = updateCheck == .updatesInBackground
        if inBackground, known?(item.versionString) == true {
            throw NSError(domain: "Boost", code: 1, userInfo: [NSLocalizedDescriptionKey: "You were already told about this version."])
        }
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
            if !isAvailable { UserDefaults.standard.set(automaticallyChecks, forKey: Self.checksKey) }
            guard isRunning, automaticallyChecks != updater.automaticallyChecksForUpdates else { return }
            updater.automaticallyChecksForUpdates = automaticallyChecks
        }
    }

    /// Download and install updates without asking each time. On until turned off.
    @Published public var automaticallyInstalls = false {
        didSet {
            if !isAvailable { UserDefaults.standard.set(automaticallyInstalls, forKey: Self.installsKey) }
            guard isRunning, automaticallyInstalls != updater.automaticallyDownloadsUpdates else { return }
            updater.automaticallyDownloadsUpdates = automaticallyInstalls
        }
    }

    /// Sparkle's own names for the two choices. A test copy keeps them there, so
    /// the copy that can update finds them.
    nonisolated static let checksKey = "SUEnableAutomaticChecks", installsKey = "SUAutomaticallyUpdate"

    nonisolated static func kept(in store: UserDefaults) -> (checks: Bool, installs: Bool) {
        (store.object(forKey: checksKey) as? Bool ?? true, store.object(forKey: installsKey) as? Bool ?? true)
    }

    /// Whether this build can update itself at all. `swift run`, the snapshot
    /// mode and the test runner have no Info.plist with a feed, and starting
    /// Sparkle there only produces an error dialog about a missing SUFeedURL.
    public let isAvailable: Bool

    /// Set when a check has found a newer version, for the Settings status line.
    @Published public private(set) var availableVersion: String?

    /// Downloaded, and put in place by a restart.
    @Published public private(set) var readyVersion: String?
    private var install: (() -> Void)?

    /// What the window says about an update, if anything.
    @Published private(set) var notice: UpdateNotice?
    /// Asked to restart while something is being cleaned: it waits for that.
    @Published private(set) var finishing = false
    private var putOff: String?

    private let reminders: UpdateReminders
    private let filter: UpdateFilter
    private var promptedVersions: Set<String> = []
    /// Ready, and shown when you next come to Boost.
    private var waiting = false
    private let controller: SPUStandardUpdaterController
    private var isRunning = false
    private var watchers: Set<AnyCancellable> = []
    private var timer: Timer?

    private var updater: SPUUpdater { controller.updater }

    private init() {
        let reminders = UpdateReminders()
        self.reminders = reminders
        let filter = UpdateFilter()
        self.filter = filter
        controller = SPUStandardUpdaterController(
            startingUpdater: false, updaterDelegate: filter, userDriverDelegate: reminders)
        isAvailable = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil
        if !isAvailable { (automaticallyChecks, automaticallyInstalls) = Self.kept(in: .standard) }
    }

    /// Called once at launch. Starting the updater is not the same as checking:
    /// with automatic checks off, or not yet agreed to, it schedules nothing.
    public func start() {
        guard isAvailable, !isRunning else { return }
        reminders.onUpdate = { [weak self] update in self?.found(update) }
        filter.known = { [weak self] in self?.promptedVersions.contains($0) ?? false }
        filter.ready = { [weak self] update, install in
            self?.install = install
            self?.availableVersion = update.displayVersionString
            self?.readyVersion = update.displayVersionString
            self?.tell(.ready(update.displayVersionString))
            self?.tellOutside()
        }
        filter.downloading = { [weak self] update, inBackground in
            guard let self, Self.tellsOfDownload(inBackground: inBackground, byItself: self.automaticallyInstalls) else { return }
            self.tell(.downloading(update.displayVersionString))
        }
        filter.stopped = { [weak self] in
            if case .downloading = self?.notice { self?.notice = nil }
        }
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
            .sink { [weak self] _ in self?.cameForward() }
            .store(in: &watchers)
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            MainActor.assumeIsolated {
                Updates.shared.installIfQuiet()
                Updates.shared.checkIfStale()
            }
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
        guard Self.showsNow(installsByItself: automaticallyInstalls, inFront: NSApp.isActive) else { waiting = true; return }
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    /// With "Install updates by itself" on, nobody is pulled out of their work:
    /// it installs when Boost quits, or is offered when you next open Boost.
    nonisolated static func showsNow(installsByItself: Bool, inFront: Bool) -> Bool { !installsByItself || inFront }

    private func cameForward() {
        if waiting { waiting = false; controller.checkForUpdates(nil) } else { checkIfStale() }
    }

    // MARK: - Saying so

    func tell(_ new: UpdateNotice) {
        guard new.shows(putOff: putOff) else { return }
        notice = new
        guard case .updated = new else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
            if self?.notice == new { self?.notice = nil }
        }
    }

    func later() {
        if let notice, notice.canRestart { putOff = notice.version }
        notice = nil
        finishing = false
    }

    /// For the pictures.
    func sample(_ notice: UpdateNotice?) {
        self.notice = notice
        readyVersion = notice.flatMap { $0.canRestart ? $0.version : nil }
    }

    nonisolated static func tellsOfDownload(inBackground: Bool, byItself: Bool) -> Bool { inBackground && byItself }

    nonisolated static func notifies(inFront: Bool, installsSoon: Bool) -> Bool { !inFront && !installsSoon }

    /// The card is in the window. With another app in front, macOS says it.
    private func tellOutside() {
        guard let readyVersion, Self.notifies(inFront: NSApp.isActive, installsSoon: isQuiet) else { return }
        Notices.shared.ready(readyVersion)
    }

    // MARK: - Installing by itself

    /// Never while Boost is being looked at or is in the middle of something.
    nonisolated static func installsNow(ready: Bool, byItself: Bool, inUse: Bool, busy: Bool) -> Bool {
        ready && byItself && !inUse && !busy
    }

    private var isQuiet: Bool {
        // A window in the Dock is one you mean to come back to.
        let inUse = NSApp.isActive || NSApp.windows.contains { ($0.isVisible && $0.styleMask.contains(.titled)) || $0.isMiniaturized }
            || StatusItemController.shared.isOpen
        return Self.installsNow(ready: install != nil, byItself: automaticallyInstalls, inUse: inUse, busy: AddOns.isWorking)
    }

    private func installIfQuiet() {
        guard isQuiet else { return }
        UserDefaults.standard.set(Date(), forKey: Self.quietKey)
        install?()
    }

    /// The window comes back with the new version. A cleanup is not cut off.
    public func restartNow() {
        guard install != nil, !finishing else { return }
        guard AddOns.isCleaning else { install?(); return }
        finishing = true
        Task { [weak self] in
            while AddOns.isCleaning { try? await Task.sleep(for: .seconds(1)) }
            guard let self, self.finishing else { return }
            self.finishing = false
            self.install?()
        }
    }

    nonisolated static let quietKey = "updatedQuietlyAt", versionKey = "lastRunVersion", updatedKey = "updatedAt"

    /// Whether this start is the end of an update nobody was looking at. Then the
    /// window stays away. Asked once, and an update that never finished is forgotten.
    nonisolated static func cameBackQuietly(store: UserDefaults = .standard, now: Date = Date()) -> Bool {
        guard let left = store.object(forKey: quietKey) as? Date else { return false }
        store.removeObject(forKey: quietKey)
        return abs(now.timeIntervalSince(left)) < 600
    }

    /// Remembers the version that runs. True when it is not the one before.
    @discardableResult
    nonisolated static func noteVersion(_ version: String, store: UserDefaults = .standard, now: Date = Date()) -> Bool {
        let before = store.string(forKey: versionKey)
        guard before != version else { return false }
        store.set(version, forKey: versionKey)
        guard before != nil else { return false }
        store.set(now, forKey: updatedKey)
        return true
    }

    public var lastUpdated: Date? { UserDefaults.standard.object(forKey: Self.updatedKey) as? Date }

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
