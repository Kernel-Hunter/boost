import Foundation
import Testing
@testable import BoostKit

@Suite("Reports that send themselves")
@MainActor
struct ReportsTests {
    private final class Sent: @unchecked Sendable { var bodies: [Data] = [] }

    private func fixture(told: Bool = true, since: Date? = .distantPast) throws -> (Reports, ProblemList, UserDefaults) {
        let store = try #require(UserDefaults(suiteName: "reports-\(UUID().uuidString)"))
        store.set(told, forKey: Reports.toldKey)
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

    @Test("Two freezes are one fault when the same part of Boost was busy")
    func sameFreeze() {
        func key(_ seconds: Double, _ places: [String]) -> String {
            Reports.signature(Problem(kind: .freeze, at: Date(), version: "1.9", what: Problems.frozen(seconds, on: "disk", in: places)))
        }
        #expect(key(2, ["libsystem_kernel.dylib  read", "Boost  slow", "Boost  main"]) == key(3, ["libsystem_malloc.dylib  malloc", "Boost  slow", "Boost  other"]))
        #expect(key(2, ["Boost  slow"]) != key(2, ["Boost  another"]))
        #expect(key(2, []) == key(3, []))
    }

    @Test("A figure that cannot be true goes out in words the service takes")
    func figure() async throws {
        let (reports, list, _) = try fixture(since: Date(timeIntervalSince1970: 900)), sent = Sent()
        list.add(Problem(kind: .figure, at: Date(timeIntervalSince1970: 1000), version: "1.9", what: "More in use than there is"))
        await reports.send(from: list) { sent.bodies.append($0.httpBody ?? Data()); return true }
        let report = try JSONDecoder().decode(Reports.Report.self, from: try #require(sent.bodies.first))
        #expect(sent.bodies.count == 1 && report.kind == "crash")
        #expect(report.what == "Not a crash, a figure that cannot be true.\nMore in use than there is")
    }

    @Test("Whoever agreed to crash reports is told again before figures are sent")
    func toldAgain() throws {
        let (_, _, store) = try fixture(told: false)
        store.set(true, forKey: "reportsTold")
        #expect(Reports(address: URL(string: "https://example.test"), store: store).mustTell)
    }

    @Test("A memory reading that cannot be true is noticed, and an ordinary one is not")
    func oddMemory() {
        let gb: UInt64 = 1 << 30
        var m = MemStats(total: 16 * gb, used: 13 * gb, cached: 2 * gb, free: gb, compressed: 4 * gb, wired: 2 * gb)
        #expect(m.odd == nil && MemStats().odd == nil && SystemScan.memory().odd == nil)
        m.used = 20 * gb
        #expect(m.odd?.hasPrefix("More in use than there is. Total 16") == true)
        m.used = 13 * gb
        m.wired = 15 * gb
        #expect(m.odd?.hasPrefix("Wired and compressed") == true)
    }

    /// Sends one real report, so the app and the service are known to agree.
    /// `BOOST_REPORTS_LIVE=https://… ./Scripts/test.sh --filter "The service"`
    @Test("The service takes what the app sends", .enabled(if: ProcessInfo.processInfo.environment["BOOST_REPORTS_LIVE"] != nil))
    func live() async throws {
        final class Answers: @unchecked Sendable { var codes: [Int] = [] }
        let (_, _, store) = try fixture(), answers = Answers()
        let list = ProblemList(file: FileManager.default.temporaryDirectory.appending(path: "reports-\(UUID().uuidString).jsonl"))
        list.add(Problem(kind: .freeze, at: Date(timeIntervalSince1970: 100), version: "0.0", what: "Setup test from the app, safe to delete"))
        let address = try #require(ProcessInfo.processInfo.environment["BOOST_REPORTS_LIVE"].flatMap(URL.init(string:)))
        await Reports(address: address, store: store).send(from: list) { request in
            let code = (try? await URLSession.shared.data(for: request)).flatMap { ($0.1 as? HTTPURLResponse)?.statusCode } ?? 0
            answers.codes.append(code)
            return code == 204
        }
        #expect(answers.codes == [204])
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
