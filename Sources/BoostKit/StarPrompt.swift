import AppKit
import SwiftUI

/// Every string of the star prompt, in one place so a translation can replace them together.
public enum StarText {
    public static let title = "Enjoying Boost?"
    public static let body = "A star helps other people find it."
    public static let star = "Star on GitHub"
    public static let later = "Remind me later"
    public static let dismiss = "Not now"
    public static let menuItem = "Star on GitHub"
    public static let settingsHelp = "Opens the Boost page on GitHub in your browser."
}

public enum StarLinks {
    public static let repo = URL(string: "https://github.com/Kernel-Hunter/boost")!

    /// Starring has to happen on GitHub, so this only opens the page.
    @MainActor public static func open() { NSWorkspace.shared.open(repo) }
}

/// The numbers behind the prompt, in seconds and counts.
public enum StarRules {
    /// The third launch, or about a minute of active use.
    public static let visitsNeeded = 3
    public static let activeNeeded: TimeInterval = 60
    /// On a later launch the prompt still waits for a little use, so it never greets you.
    public static let minActive: TimeInterval = 20
    /// Never within the first seconds of a launch.
    public static let minRunning: TimeInterval = 15
    public static let showFor: TimeInterval = 9
    /// After "Remind me later", or a timeout, it comes back once: after this many launches or days.
    public static let snoozeVisits = 3
    public static let snoozeSeconds: TimeInterval = 3 * 24 * 60 * 60
}

/// Where the tracker keeps its record. A closure pair so tests need no UserDefaults.
public struct StarStore: Sendable {
    public var load: @Sendable () -> Data?
    public var save: @Sendable (Data) -> Void

    public init(load: @escaping @Sendable () -> Data?, save: @escaping @Sendable (Data) -> Void) {
        self.load = load
        self.save = save
    }

    /// The app's own defaults. The record never leaves this Mac.
    public static let defaults = StarStore(
        load: { UserDefaults.standard.data(forKey: "starPrompt") },
        save: { UserDefaults.standard.set($0, forKey: "starPrompt") })
}

/// Counts launches and active time and says when the prompt is due. It is due once, after real
/// use, and never again after it was answered.
public struct StarTracker: Sendable {
    struct State: Codable, Equatable {
        var visits = 0
        var activeSeconds: TimeInterval = 0
        /// Set once the prompt was answered: star click, Not now, or a second snooze.
        var done = false
        /// Times the prompt was put off. It is put off once; the next one ends it.
        var snoozes = 0
        var snoozeVisit = 0
        var snoozeAt: TimeInterval = 0
    }

    private(set) var state = State()
    private let store: StarStore

    public init(store: StarStore) {
        self.store = store
        // An unreadable record starts again, which at worst asks once more.
        if let data = store.load(), let saved = try? JSONDecoder().decode(State.self, from: data) {
            state = State(visits: max(0, saved.visits),
                          activeSeconds: max(0, saved.activeSeconds.isFinite ? saved.activeSeconds : 0),
                          done: saved.done,
                          snoozes: saved.snoozes > 0 ? 1 : 0,
                          snoozeVisit: max(0, saved.snoozeVisit),
                          snoozeAt: max(0, saved.snoozeAt.isFinite ? saved.snoozeAt : 0))
        }
    }

    public var done: Bool { state.done }
    /// True once it was put off, so the next showing is the last.
    public var snoozed: Bool { state.snoozes > 0 }

    /// Call once per launch.
    public mutating func recordVisit() {
        guard !state.done else { return }
        state.visits += 1
        save()
    }

    /// Call every second or so with the time that passed and whether the person was using the app.
    public mutating func addActive(_ seconds: TimeInterval, active: Bool) {
        guard !state.done, active else { return }
        state.activeSeconds += seconds
        save()
    }

    /// True when the prompt may appear: never on a first launch, only after real use.
    public func isDue(now: Date = Date()) -> Bool {
        let s = state
        if s.done { return false }
        if s.snoozes > 0 { return s.visits >= s.snoozeVisit || now.timeIntervalSince1970 >= s.snoozeAt }
        if s.activeSeconds >= StarRules.activeNeeded { return true }
        return s.visits >= StarRules.visitsNeeded && s.activeSeconds >= StarRules.minActive
    }

    /// Answered with a star click or Not now: do not show it again.
    public mutating func finish() {
        state.done = true
        save()
    }

    /// "Remind me later", or the card timing out. A second snooze ends it for good.
    public mutating func snooze(now: Date = Date()) {
        if state.snoozes > 0 { return finish() }
        state.snoozes = 1
        state.snoozeVisit = state.visits + StarRules.snoozeVisits
        state.snoozeAt = now.timeIntervalSince1970 + StarRules.snoozeSeconds
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(state) { store.save(data) }
    }
}

/// The small card. It is shown in a panel that never takes focus, see `StarPromptController`.
struct StarCard: View {
    let snoozed: Bool
    let onStar: () -> Void
    let onLater: () -> Void
    let onDismiss: () -> Void
    let onHover: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "star.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.brandStrong)
                    .frame(width: 32, height: 32)
                    .background(Color.brandStrong.opacity(0.14), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(StarText.title).font(.system(size: 13, weight: .semibold))
                    Text(StarText.body).font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 6) {
                Button(StarText.star, action: onStar).boostProminentButton()
                Spacer(minLength: 0)
                if !snoozed { Button(StarText.later, action: onLater).buttonStyle(.plain).foregroundStyle(.secondary) }
                Button(StarText.dismiss, action: onDismiss).buttonStyle(.plain).foregroundStyle(.secondary)
            }
            .controlSize(.small)
            .font(.system(size: 12))
        }
        .padding(14)
        .frame(width: 320)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Radius.medium))
        .overlay(RoundedRectangle(cornerRadius: Radius.medium).strokeBorder(.separator))
        .onHover(perform: onHover)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(StarText.title) \(StarText.body)")
    }
}

/// A panel that is shown without becoming key or activating the app, so it can never take
/// keystrokes meant for something else. Its buttons still work on a click.
private final class StarPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Watches for real use of the app and shows the star card once, in a corner, for a few seconds.
@MainActor
public final class StarPromptController {
    public static let shared = StarPromptController()

    private var tracker = StarTracker(store: .defaults)
    private var timer: Timer?
    private var started = Date()
    private var panel: StarPanel?
    private var hideTimer: Timer?

    /// Set by `start()`; tests and snapshots leave the real app alone.
    private init() {}

    /// Called once at launch.
    public func start() {
        tracker.recordVisit()
        guard !tracker.done else { return }
        started = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func tick() {
        // Active means Boost is in front and the person touched the keyboard or mouse in the
        // last ten seconds. A menu bar utility sits idle most of the day, and idle is not use.
        let active = NSApp.isActive && Self.secondsSinceInput() < 10
        tracker.addActive(1, active: active)
        guard active, panel == nil,
              Date().timeIntervalSince(started) >= StarRules.minRunning,
              tracker.isDue(), !Self.isBusy() else { return }
        timer?.invalidate()
        timer = nil
        show()
    }

    private static func secondsSinceInput() -> TimeInterval {
        // ~0 is "any event type": the time since any keyboard or mouse input in this session.
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }

    /// Something else has the person's attention: a sheet, a modal, a permission prompt or an update window.
    private static func isBusy() -> Bool {
        if NSApp.modalWindow != nil { return true }
        if Engine.shared.busy != nil { return true }
        return NSApp.windows.contains { $0.attachedSheet != nil || ($0.isVisible && $0.level == .modalPanel) }
    }

    private func show() {
        let card = StarCard(
            snoozed: tracker.snoozed,
            onStar: { [weak self] in StarLinks.open(); self?.answer { $0.finish() } },
            onLater: { [weak self] in self?.answer { $0.snooze() } },
            onDismiss: { [weak self] in self?.answer { $0.finish() } },
            onHover: { [weak self] inside in self?.hover(inside) })
        let host = NSHostingView(rootView: card)
        let size = host.fittingSize
        let panel = StarPanel(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = host
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        let screen = NSApp.keyWindow?.screen ?? NSScreen.main ?? NSScreen.screens[0]
        let area = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: area.maxX - size.width - 16, y: area.maxY - size.height - 16))
        self.panel = panel

        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.orderFrontRegardless()
        } else {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { $0.duration = 0.2; panel.animator().alphaValue = 1 }
        }
        NSAccessibility.post(element: panel, notification: .announcementRequested,
                             userInfo: [.announcement: "\(StarText.title) \(StarText.body)"])
        armHide()
    }

    private func armHide() {
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: StarRules.showFor, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.answer { $0.snooze() } }
        }
    }

    /// Hovering the card keeps it open; leaving restarts the clock.
    private func hover(_ inside: Bool) {
        if inside { hideTimer?.invalidate() } else if panel != nil { armHide() }
    }

    private func answer(_ change: (inout StarTracker) -> Void) {
        hideTimer?.invalidate()
        change(&tracker)
        guard let panel else { return }
        self.panel = nil
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.orderOut(nil)
        } else {
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.16; panel.animator().alphaValue = 0 },
                                                 completionHandler: { panel.orderOut(nil) })
        }
    }
}

/// The permanent, quiet entry for people who dismissed the card.
public struct StarOnGitHubButton: View {
    public init() {}
    public var body: some View {
        Button(StarText.menuItem) { StarLinks.open() }
    }
}
