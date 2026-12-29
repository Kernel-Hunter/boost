import Foundation
import SwiftUI

/// What Boost has removed, so "what did it take last month?" has an answer.
/// Names and sizes only, kept on this Mac.
struct CleanLog: Codable, Equatable {

    struct Entry: Codable, Equatable, Identifiable {
        var id = UUID()
        var date: Date
        /// "Homebrew downloads", "3 projects", "Slack".
        var what: String
        var bytes: UInt64
        /// In the Trash, so it can come back and the space is not free yet.
        var trashed: Bool
        var scheduled = false
    }

    /// Newest first.
    private(set) var entries: [Entry] = []
    private static let limit = 400

    /// What the entries that no longer fit in the list removed.
    private var older: UInt64?

    var total: UInt64 { entries.reduce(older ?? 0) { $0 + $1.bytes } }

    mutating func add(_ entry: Entry) {
        guard entry.bytes > 0 else { return }
        entries.insert(entry, at: 0)
        if entries.count > Self.limit {
            older = entries.dropFirst(Self.limit).reduce(older ?? 0) { $0 + $1.bytes }
            entries.removeLast(entries.count - Self.limit)
        }
    }

    mutating func remove(_ id: UUID) { entries.removeAll { $0.id == id } }

    static var defaultURL: URL {
        HistoryStore.defaultURL.deletingLastPathComponent().appending(path: "cleaned.json")
    }

    static func load(from url: URL = defaultURL) -> CleanLog {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(CleanLog.self, from: $0) } ?? CleanLog()
    }

    func save(to url: URL = defaultURL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}

/// The history the window shows and the engines add to.
@MainActor
final class CleanHistory: ObservableObject {
    static let shared = CleanHistory()
    @Published private(set) var log = CleanLog.load()

    /// Returns the entry's id, for taking it back when a removal is undone.
    @discardableResult
    func add(_ what: String, bytes: UInt64, trashed: Bool, scheduled: Bool = false) -> UUID {
        let entry = CleanLog.Entry(date: Date(), what: what, bytes: bytes, trashed: trashed, scheduled: scheduled)
        log.add(entry)
        log.save()
        Engine.shared.diskChanged()
        return entry.id
    }

    func takeBack(_ id: UUID) {
        log.remove(id)
        log.save()
    }

    func clear() {
        log = CleanLog()
        log.save()
    }
}

/// How often Boost clears the safe caches by itself.
enum CleanSchedule: String, CaseIterable, Identifiable {
    case off, weekly, monthly
    var id: String { rawValue }

    var title: String {
        switch self {
        case .off:     return "Never"
        case .weekly:  return "Every week"
        case .monthly: return "Every month"
        }
    }

    func isDue(last: Date?, now: Date) -> Bool {
        let days: Double
        switch self {
        case .off:     return false
        case .weekly:  days = 7
        case .monthly: days = 30
        }
        guard let last, last <= now else { return true }
        return now.timeIntervalSince(last) >= days * 86_400
    }
}

#if DEBUG
extension CleanHistory {
    func sample(_ entries: [CleanLog.Entry]) {
        // Only on the screen. The real log on disk is not touched.
        var sample = CleanLog()
        sample.replace(entries)
        log = sample
    }
}
extension CleanLog { mutating func replace(_ entries: [Entry]) { self.entries = entries } }
#endif
