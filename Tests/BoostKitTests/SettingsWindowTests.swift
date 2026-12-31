import Foundation
import Testing
@testable import BoostKit

@Suite("Settings")
@MainActor
struct SettingsSectionTests {

    @Test("What another build adds stands before Updates, which stays last")
    func order() {
        let fans = SettingsEntry(id: "fans", title: "Fans", symbol: "fan", added: true)
        let ids = SettingsEntry.all(adding: [fans]).map(\.id)
        #expect(ids == ["general", "look", "memory", "disk", "alerts", "sleeping", "fans", "updates"])
        #expect(SettingsEntry.all(adding: []).map(\.id) == SettingsPane.allCases.map(\.rawValue))
    }

    @Test("Settings are not the tab you come back to")
    func notATab() {
        let tabs = TabSelection(), was = UserDefaults.standard.string(forKey: "selectedTab")
        tabs.addOn = TabSelection.settings
        #expect(UserDefaults.standard.string(forKey: "selectedTab") == was)
        #expect(!AddOns.all.contains { $0.id == TabSelection.settings })
    }

    @Test("A copy that cannot update keeps your choice under Sparkle's own names")
    func updateChoices() throws {
        let name = "boost-test-\(UUID().uuidString)", store = try #require(UserDefaults(suiteName: name))
        defer { store.removePersistentDomain(forName: name) }
        #expect(Updates.kept(in: store) == (true, true))
        store.set(false, forKey: "SUEnableAutomaticChecks")
        store.set(false, forKey: "SUAutomaticallyUpdate")
        #expect(Updates.kept(in: store) == (false, false))
    }
}

/// The menu bar item is redrawn only when its face changes, so the face has to
/// hold everything the item shows.
@Suite("Menu bar item")
@MainActor
struct StatusFaceTests {

    private func mem(used: UInt64, kernel: Int32) -> MemStats {
        var m = MemStats()
        m.total = 100
        m.used = used
        m.kernelLevel = kernel
        return m
    }

    @Test("Quiet while memory is fine, a number once it is not")
    func quietUntilNeeded() {
        #expect(StatusItemController.Face(mem: mem(used: 60, kernel: 1), paused: 0, always: false).text == "")
        #expect(StatusItemController.Face(mem: mem(used: 60, kernel: 2), paused: 0, always: false).text == "60%")
        #expect(StatusItemController.Face(mem: mem(used: 60, kernel: 1), paused: 0, always: true).text == "60%")
        #expect(StatusItemController.Face(mem: mem(used: 60, kernel: 1), paused: 0, always: true, processor: 0.123, heat: 54.4).text == "60%  12% CPU  54°")
        #expect(StatusItemController.Face(mem: mem(used: 60, kernel: 1), paused: 0, always: false, heat: 54.4).text == "54°")
    }

    @Test("Red only when memory has run out")
    func alarm() {
        #expect(!StatusItemController.Face(mem: mem(used: 95, kernel: 2), paused: 0, always: false).alarming)
        #expect(StatusItemController.Face(mem: mem(used: 95, kernel: 4), paused: 0, always: false).alarming)
    }

    @Test("Says how many apps are paused")
    func paused() {
        let face = StatusItemController.Face(mem: mem(used: 60, kernel: 1), paused: 2, always: false)
        #expect(face.symbol == "pause.circle.fill")
        #expect(face.label == "Memory 60 percent used, 2 paused")
    }
}
