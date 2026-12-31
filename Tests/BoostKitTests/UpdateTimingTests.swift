import Foundation
import Sparkle
import Testing
@testable import BoostKit

@Suite("When to look for updates")
struct UpdateTimingTests {
    @Test("Every five minutes, at once if never, and still after the clock was set back")
    func due() {
        let now = Date()
        #expect(Updates.isDue(last: nil, now: now))
        #expect(!Updates.isDue(last: now.addingTimeInterval(-200), now: now))
        #expect(Updates.isDue(last: now.addingTimeInterval(-300), now: now))
        #expect(Updates.isDue(last: now.addingTimeInterval(86_400), now: now))
    }
}

@Suite("Updates that install by themselves")
struct QuietUpdateTests {
    private func store() -> UserDefaults {
        let name = "boost.tests.quiet.\(UUID().uuidString)"
        let store = UserDefaults(suiteName: name)!
        store.removePersistentDomain(forName: name)
        return store
    }

    @Test("Only when wanted, and never while Boost is used or busy")
    func moment() {
        #expect(Updates.installsNow(ready: true, byItself: true, inUse: false, busy: false))
        #expect(!Updates.installsNow(ready: false, byItself: true, inUse: false, busy: false))
        #expect(!Updates.installsNow(ready: true, byItself: false, inUse: false, busy: false))
        #expect(!Updates.installsNow(ready: true, byItself: true, inUse: true, busy: false))
        #expect(!Updates.installsNow(ready: true, byItself: true, inUse: false, busy: true))
    }

    @Test("The window stays away once after a quiet update, not after one that never finished")
    func quiet() {
        let store = store(), now = Date()
        #expect(!Updates.cameBackQuietly(store: store, now: now))
        store.set(now.addingTimeInterval(-20), forKey: Updates.quietKey)
        #expect(Updates.cameBackQuietly(store: store, now: now))
        #expect(!Updates.cameBackQuietly(store: store, now: now))
        store.set(now.addingTimeInterval(-3_600), forKey: Updates.quietKey)
        #expect(!Updates.cameBackQuietly(store: store, now: now))
    }

    @Test("A first start is not an update, another version is")
    func version() {
        let store = store()
        #expect(!Updates.noteVersion("1.8.2", store: store))
        #expect(!Updates.noteVersion("1.8.2", store: store))
        #expect(store.object(forKey: Updates.updatedKey) == nil)
        #expect(Updates.noteVersion("1.8.3", store: store))
        #expect(store.object(forKey: Updates.updatedKey) != nil)
    }
}

@Suite("Saying that an update is there")
struct UpdateNoticeTests {
    @Test("Put off stays away for that version, and the next version is told again")
    func later() {
        #expect(UpdateNotice.ready("1.9").shows(putOff: nil))
        #expect(!UpdateNotice.ready("1.9").shows(putOff: "1.9"))
        #expect(!UpdateNotice.downloading("1.9").shows(putOff: "1.9"))
        #expect(UpdateNotice.ready("1.9.1").shows(putOff: "1.9"))
        #expect(UpdateNotice.updated("1.9").shows(putOff: "1.9"))
    }

    @Test("Only a version that is ready can be restarted into")
    func restart() {
        #expect(UpdateNotice.ready("1.9").canRestart)
        #expect(!UpdateNotice.downloading("1.9").canRestart)
        #expect(!UpdateNotice.updated("1.9").canRestart)
    }

    @Test("It names the version")
    func words() {
        for notice in [UpdateNotice.downloading("1.9"), .ready("1.9"), .updated("1.9")] {
            #expect(notice.title.contains("1.9"))
            #expect(!notice.detail.isEmpty)
        }
    }

    @Test("macOS tells you only when Boost is out of sight and will not install by itself in a moment")
    func outside() {
        #expect(Updates.notifies(inFront: false, installsSoon: false))
        #expect(!Updates.notifies(inFront: true, installsSoon: false))
        #expect(!Updates.notifies(inFront: false, installsSoon: true))
    }

    @Test("Sparkle's own window shows its own download")
    func download() {
        #expect(Updates.tellsOfDownload(inBackground: true, byItself: true))
        #expect(!Updates.tellsOfDownload(inBackground: false, byItself: true))
        #expect(!Updates.tellsOfDownload(inBackground: true, byItself: false))
    }
}

/// Who gets updates that install by themselves, asked of Sparkle itself with an
/// app made for the test. Only a choice somebody made may count as "off".
@Suite("Updates that install by themselves, for people who had Boost before")
@MainActor
struct UpdateDefaultTests {
    /// The answer for an app with this Info.plist and this stored choice.
    private func installs(byDefault: Bool, chosen: Bool?) throws -> (answer: Bool, stored: Bool) {
        let id = "boost.tests.sparkle.\(UUID().uuidString)"
        let app = FileManager.default.temporaryDirectory.appendingPathComponent("\(id).app")
        let contents = app.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: app) }
        var info: [String: Any] = ["CFBundleIdentifier": id, "CFBundleName": "Test", "CFBundleVersion": "1", "CFBundlePackageType": "APPL",
                                   "SUEnableAutomaticChecks": true, "SUAllowsAutomaticUpdates": true]
        if byDefault { info["SUAutomaticallyUpdate"] = true }
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: contents.appendingPathComponent("Info.plist"))
        let store = try #require(UserDefaults(suiteName: id)), bundle = try #require(Bundle(url: app))
        defer { store.removePersistentDomain(forName: id) }
        if let chosen { store.set(chosen, forKey: Updates.installsKey) }
        let updater = SPUUpdater(hostBundle: bundle, applicationBundle: bundle,
                                 userDriver: SPUStandardUserDriver(hostBundle: bundle, delegate: nil), delegate: nil)
        let answer = updater.automaticallyDownloadsUpdates
        return (answer, store.object(forKey: Updates.installsKey) != nil)
    }

    @Test("Off only because it was the default is not a choice: nothing is stored, and the new default counts")
    func untouched() throws {
        let before = try installs(byDefault: false, chosen: nil), after = try installs(byDefault: true, chosen: nil)
        #expect(!before.answer && !before.stored)
        #expect(after.answer && !after.stored)
    }

    @Test("Somebody who turned it off keeps it off, and on stays on")
    func chosen() throws {
        #expect(try !installs(byDefault: true, chosen: false).answer)
        #expect(try installs(byDefault: false, chosen: true).answer)
    }
}
