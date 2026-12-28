import Testing
import Foundation
@testable import BoostKit

@Suite("Problems and feedback")
struct FeedbackTests {
    private let report = """
    {"app_name":"Boost","timestamp":"2026-12-28 21:00:00.00 +0100","app_version":"1.6.0","bug_type":"309","bundleID":"boost.local.app"}
    {"exception":{"type":"EXC_BREAKPOINT","signal":"SIGTRAP"},"faultingThread":1,
     "threads":[{"frames":[{"symbol":"idle","imageIndex":0}]},
                {"frames":[{"symbol":"closure in Engine.refresh()","imageIndex":1},{"imageOffset":12,"imageIndex":0}]}],
     "usedImages":[{"name":"libsystem"},{"name":"Boost"}]}
    """

    @Test("A crash report is boiled down to what crashed and where")
    func crash() throws {
        let problem = try #require(Problems.crash(from: report))
        #expect(problem.kind == .crash)
        #expect(problem.version == "1.6.0")
        #expect(problem.what == "EXC_BREAKPOINT (SIGTRAP)\nBoost  closure in Engine.refresh()\nlibsystem  +12")
    }

    @Test("Something that is not a crash report is left alone")
    func notCrash() {
        #expect(Problems.crash(from: "") == nil)
        #expect(Problems.crash(from: #"{"bug_type":"288","app_version":"1"}"# + "\n{}") == nil)
    }

    @Test("The name of the person never gets into a report")
    func redacted() {
        let text = Problems.redact("/Users/someone/Library/x and /Users/other/y by someone", home: "/Users/someone")
        #expect(text == "~/Library/x and /Users/…/y by …")
    }

    @Test("Only a long wait counts as a freeze")
    func freeze() {
        #expect(Problems.froze(asked: 10, answered: 10.4) == nil)
        #expect(Problems.froze(asked: 10, answered: 13.5) == 3.5)
    }

    @Test("The link carries the message, and never grows past what GitHub takes")
    func link() throws {
        let url = Feedback.link(kind: .problem, about: "Disk Space", text: String(repeating: "a&b ", count: 5000), details: "Boost 1.6.0")
        #expect(url.host == "github.com")
        #expect(url.absoluteString.count < 8000)
        let short = Feedback.link(kind: .idea, about: "The new look", text: "More themes & colors", details: nil)
        let items = try #require(URLComponents(url: short, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(items.first { $0.name == "title" }?.value == "[Idea] The new look: More themes & colors")
        #expect(items.first { $0.name == "body" }?.value == "More themes & colors")
    }

    @Test("The list on disk keeps the newest and survives a broken line")
    func journal() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "problems-\(UUID().uuidString).jsonl")
        defer { try? FileManager.default.removeItem(at: file) }
        let list = ProblemList(file: file, limit: 3)
        for i in 1...5 { list.add(Problem(kind: .freeze, at: Date(timeIntervalSince1970: Double(i)), version: "1", what: "\(i)")) }
        #expect(list.all().map(\.what) == ["3", "4", "5"])
        try Data("nonsense\n".utf8).write(to: file)
        #expect(list.all().isEmpty)
    }
}
