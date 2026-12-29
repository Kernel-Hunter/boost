import SwiftUI

/// A short, friendly question: would you tell someone about Boost? It comes after
/// a week of real use, waits on the first screen without getting in the way, and
/// comes back once at most.
@MainActor
final class ShareAsk: ObservableObject {
    static let shared = ShareAsk()

    struct State: Codable, Equatable, Sendable {
        var firstDay: Date?
        /// Days Boost was opened on, today's included.
        var days = 0
        var lastDay: Date?
        var putOff = 0
        var again: Date?
        var done = false
    }

    nonisolated static let link = URL(string: "https://kernel-hunter.github.io/boost/")!
    nonisolated static let message = "I use Boost to see what fills my Mac's memory and disk. It is free and open source."
    nonisolated static let title = "Enjoying Boost?"
    nonisolated static let body = "I make it on my own and keep improving it. If it helps you, please tell a friend who could use it. Thank you!"

    @Published private(set) var state: State
    private let store: UserDefaults

    init(store: UserDefaults = .standard) {
        self.store = store
        state = store.data(forKey: "shareAsk").flatMap { try? JSONDecoder().decode(State.self, from: $0) } ?? State()
    }

    nonisolated static func opened(_ state: State, now: Date) -> State {
        var s = state
        if s.firstDay == nil { s.firstDay = now }
        if let last = s.lastDay, Calendar.current.isDate(last, inSameDayAs: now) { return s }
        s.lastDay = now
        s.days += 1
        return s
    }

    nonisolated static func isDue(_ s: State, now: Date) -> Bool {
        guard !s.done, let first = s.firstDay else { return false }
        if let again = s.again { return now >= again }
        return s.days >= 4 && now.timeIntervalSince(first) >= 7 * 86_400
    }

    /// Once more after two months. The second no is final.
    nonisolated static func later(_ state: State, now: Date) -> State {
        var s = state
        s.putOff += 1
        s.again = now.addingTimeInterval(60 * 86_400)
        if s.putOff > 1 { s.done = true }
        return s
    }

    var due: Bool { Edition.name == "Boost" && Self.isDue(state, now: Date()) }

    func opened() { save(Self.opened(state, now: Date())) }
    func later() { save(Self.later(state, now: Date())) }
    func shared() { var s = state; s.done = true; save(s) }

    private func save(_ new: State) {
        guard new != state else { return }
        state = new
        store.set(try? JSONEncoder().encode(new), forKey: "shareAsk")
    }
}
