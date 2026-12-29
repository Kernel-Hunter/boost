import Foundation
import Testing
@testable import BoostKit

@Suite("Reports that send themselves")
@MainActor
struct ReportsTests {
    private final class Sent: @unchecked Sendable { var bodies: [Data] = [] }

    private func fixture(told: Bool = true, since: Date? = .distantPast) throws -> (Reports, ProblemList, UserDefaults) {
        let store = try #require(UserDefaults(suiteName: "reports-\(UUID().uuidString)"))
        store.set(told, forKey: "reportsTold")
        if let since { store.set(since, forKey: "reportsSent") }
        let list = ProblemList(file: FileManager.default.temporaryDirectory.appending(path: "reports-\(UUID().uuidString).jsonl"))
        list.add(Problem(kind: .crash, at: Date(timeIntervalSince1970: 100), version: "1.8", what: "EXC_BREAKPOINT\nBoost at \(NSHomeDirectory())/x"))
        list.add(Problem(kind: .feedback, at: Date(timeIntervalSince1970: 150), version: "1.8", what: "private words"))
        list.add(Problem(kind: .freeze, at: Date(timeIntervalSince1970: 200), version: "1.8", what: "Did not answer for 3.0 seconds, on the disk screen"))
        list.add(Problem(kind: .freeze, at: Date(timeIntervalSince1970: 300), version: "1.8", what: "Did not answer for 9.1 seconds, on the disk screen"))
        return (Reports(address: URL(string: "https://example.test/report"), store: store), list, store)
    }

    @Test("Each fault goes out once, without the person in it")
    func sends() async throws {
        let (reports, list, _) = try fixture(), sent = Sent()
        await reports.send(from: list) { sent.bodies.append($0.httpBody ?? Data()); return true }
        await reports.send(from: list) { sent.bodies.append($0.httpBody ?? Data()); return true }
        #expect(sent.bodies.count == 2)
        let text = sent.bodies.map { String(decoding: $0, as: UTF8.self) }.joined()
        #expect(text.contains("EXC_BREAKPOINT") && text.contains("disk screen"))
        #expect(!text.contains("private words") && !text.contains(NSUserName()) && !text.contains("Users"))
    }

    @Test("Nothing before it was said, when turned off, or in a build without an address")
    func silent() async throws {
        let sent = Sent()
        let (untold, list, store) = try fixture(told: false)
        #expect(untold.mustTell)
        await untold.send(from: list) { sent.bodies.append($0.httpBody ?? Data()); return true }
        let (off, list2, _) = try fixture()
        off.on = false
        await off.send(from: list2) { sent.bodies.append($0.httpBody ?? Data()); return true }
        let none = Reports(address: nil, store: store)
        #expect(!none.mustTell && !none.working)
        #expect(sent.bodies.isEmpty)
    }

    @Test("Old faults from before the message stay on the Mac")
    func before() async throws {
        let (reports, list, _) = try fixture(since: nil), sent = Sent()
        await reports.send(from: list) { sent.bodies.append($0.httpBody ?? Data()); return true }
        await reports.send(from: list) { sent.bodies.append($0.httpBody ?? Data()); return true }
        #expect(sent.bodies.isEmpty)
    }

    @Test("Without a connection it tries again next time")
    func retries() async throws {
        let (reports, list, _) = try fixture(), sent = Sent()
        await reports.send(from: list) { _ in false }
        await reports.send(from: list) { sent.bodies.append($0.httpBody ?? Data()); return true }
        #expect(sent.bodies.count == 2)
    }

    @Test("A search opens the closed groups")
    func search() {
        let engine = Engine()
        let shut = Category.allCases.first { !engine.isExpanded($0) }
        engine.search = "x"
        #expect(Category.allCases.allSatisfy(engine.isExpanded))
        engine.search = ""
        if let shut { #expect(!engine.isExpanded(shut)) }
    }
}
