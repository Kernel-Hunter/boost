import AppKit
import ApplicationServices

/// Makes the red close button behave like "quit": when an app's last window goes
/// away, quit the app.
///
/// macOS deliberately keeps an app alive with no windows so ⌘N is instant. This
/// opts individual apps out of that.
///
/// Window counts come from the Accessibility API rather than CGWindowList,
/// because a *minimised* window still counts as a window there. CGWindowList's
/// on-screen list drops minimised windows, which would make minimising an app
/// quit it — and its full list counts hidden internal panels (TextEdit reports
/// seven windows for one document), so neither variant is usable here.
///
/// That means Spotify and other Electron-shell apps, whose red button
/// minimises the window rather than destroying it, are NOT reached by this
/// feature at all — deliberately: the alternative is minimising any app's
/// last window quitting it, which is a worse trade for everything else. Close
/// those by hand (Dock icon → Quit, or Boost's own list).
@MainActor
final class WindowWatcher {
    static let shared = WindowWatcher()

    /// How long an app must sit at zero windows before it is quit. Covers the
    /// moment between closing one document and opening the next.
    var settleDelay: TimeInterval = 2.0
    /// Apps legitimately have no windows while starting up.
    var launchGrace: TimeInterval = 8.0
    /// Apps the user pinned. Injected so this class stands alone.
    var keepList: () -> Set<String> = { [] }
    /// Whether it's safe to quit something right now. Injected for the same
    /// reason as keepList: Free Memory and Close both take a before/after
    /// memory reading around their own work, and an unrelated quit landing
    /// in that window gets its freed memory misattributed to whichever of
    /// them is running. Defaults to always-safe so this class still stands
    /// alone with no Engine around it, e.g. in tests.
    var canQuitNow: () -> Bool = { true }
    /// Called whenever an app is quit, for logging in tests and the UI.
    var onQuit: (String) -> Void = { _ in }

    /// An app that may be quit, and how.
    struct App { let pid: pid_t; let name: String; let quit: () -> Void }
    /// These four are replaced in tests, where there are no such apps to ask.
    var allowed: () -> Bool = { WindowWatcher.hasPermission }
    lazy var apps: () -> [App] = { [weak self] in self?.running() ?? [] }
    var windows: @Sendable (pid_t) async -> Int? = { await OtherWindows.count(of: $0) }
    /// Whether it has a window on another desktop, where the count does not look.
    var elsewhere: (pid_t) -> Bool = { WindowPlaces.hasWindow($0) }

    private var timer: Timer?
    /// The apps being asked now. An app that hangs takes a second to give up on,
    /// so the next round waits for this one to end.
    private(set) var round: Task<Void, Never>?
    private var startedAt: Date?
    private var emptySince: [pid_t: Date] = [:]
    /// Apps we have actually seen holding a window. Only matters during the
    /// startup grace window right after watching begins: an app that already
    /// had none right then (a windowless Terminal, say) gets left alone for a
    /// beat rather than judged for a "closing" it never did in front of us.
    /// That immunity is not permanent — Spotify or a Safari web app commonly
    /// sit at zero windows (playing in the background) at the exact moment
    /// Boost starts, and the point of this feature is that closing their
    /// window quits them, same as any other app. Once the grace window has
    /// passed, everyone is judged purely on "is it empty right now", history
    /// or not.
    private var everHadWindows: Set<pid_t> = []

    var isEnabled = false {
        didSet {
            guard isEnabled != oldValue else { return }
            isEnabled ? start() : stop()
        }
    }

    // MARK: - Permission

    static var hasPermission: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt and deep-links to Settings. Harmless if already granted.
    static func requestPermission() {
        // Spelled literally rather than via kAXTrustedCheckOptionPrompt: that
        // symbol is an imported mutable global, which Swift 6 will not treat as
        // concurrency-safe. The string it holds is API and does not change.
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    static func openAccessibilitySettings() {
        let url = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        if let u = URL(string: url) { NSWorkspace.shared.open(u) }
    }

    // MARK: - Watching

    private func start() {
        timer?.invalidate()
        startedAt = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    func stop() {
        round?.cancel()
        round = nil
        timer?.invalidate()
        timer = nil
        startedAt = nil
        emptySince.removeAll()
        everHadWindows.removeAll()
    }

    private func running() -> [App] {
        let now = Date(), kept = keepList()
        return NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular, !app.isTerminated else { return nil }
            let name = app.localizedName ?? ""
            let id = app.bundleIdentifier ?? name
            if Guard.isProtected(id: id, name: name) { return nil }   // Finder, Boost, the desktop
            if kept.contains(id) { return nil }                        // you pinned it
            if let launched = app.launchDate, now.timeIntervalSince(launched) < launchGrace { return nil }
            // Unrefusable, straight away — not a lesser version of a
            // real quit. By the time an app's window count is genuinely
            // zero, the close has already fully happened: if there was
            // anything unsaved, macOS already put up that sheet and the
            // window would still be here. There is nothing left for a
            // polite terminate() to protect, only apps (Spotify, YT
            // Music) that accept it, stop what they're doing, and then
            // just never exit — which is what made this feel broken.
            return App(pid: app.processIdentifier, name: name) { app.forceTerminate() }
        }
    }

    func tick() {
        guard round == nil, allowed() else { return }
        let apps = apps(), windows = windows
        let seen = Set(apps.map(\.pid))
        emptySince = emptySince.filter { seen.contains($0.key) }
        everHadWindows.formIntersection(seen)
        round = Task {
            for app in apps {
                let count = await windows(app.pid)
                // Switched off meanwhile.
                guard !Task.isCancelled else { return }
                // Judged at once, before another app is asked: a window may open any time.
                // No answer: leave it alone, and wait anew once it does answer.
                if let count { judge(app, windows: count) } else { emptySince[app.pid] = nil }
            }
            round = nil
        }
    }

    private func judge(_ app: App, windows count: Int) {
        let now = Date(), pid = app.pid
        if count > 0 {
            emptySince[pid] = nil
            everHadWindows.insert(pid)
            return
        }
        // Never seen it with a window — only a pass during the initial
        // grace window. Past that, it's judged like everything else.
        if !everHadWindows.contains(pid) {
            let sinceStart = startedAt.map { now.timeIntervalSince($0) } ?? .infinity
            if sinceStart < launchGrace { return }
        }
        guard let since = emptySince[pid] else { emptySince[pid] = now; return }
        guard now.timeIntervalSince(since) >= settleDelay else { return }
        // Left running rather than quit into the middle of a
        // Free Memory or Close reading. emptySince is untouched,
        // so the next tick simply tries again — this defers the
        // quit rather than losing it.
        guard canQuitNow() else { return }
        guard !elsewhere(pid) else { emptySince[pid] = now; return }
        emptySince[pid] = nil
        // Others may have taken seconds to answer, and it may be pinned since.
        guard apps().contains(where: { $0.pid == pid }) else { return }
        onQuit(app.name)
        app.quit()
    }
}
