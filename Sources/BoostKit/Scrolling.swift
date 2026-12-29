import AppKit

/// Figures wait while something scrolls. Putting new ones on screen takes
/// longer than a frame lasts, and a page that moves shows it at once.
@MainActor
public final class Scrolling {
    public static let shared = Scrolling()

    private var began = Date.distantPast
    private var last = Date.distantPast

    private init() {
        // The one of its notifications that an ordinary mouse wheel sends too.
        NotificationCenter.default.addObserver(forName: NSScrollView.didLiveScrollNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Scrolling.shared.moved() }
        }
    }

    func moved(at now: Date = Date()) {
        if now.timeIntervalSince(last) > 0.3 { began = now }
        last = now
    }

    /// Never for long: someone who keeps scrolling still gets new figures.
    public func holds(at now: Date = Date()) -> Bool {
        now.timeIntervalSince(last) < 0.3 && now.timeIntervalSince(began) < 3
    }
}
