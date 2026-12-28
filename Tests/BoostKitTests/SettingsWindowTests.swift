import Testing
@testable import BoostKit

/// The Settings window used to be as tall as its whole form. On a short screen
/// the bottom ran off the edge and nothing scrolled.
@Suite("Settings window height")
struct SettingsWindowTests {

    @Test("A tall screen gets the full-size window")
    func tallScreen() {
        #expect(BoostSettingsView.windowHeight(forScreenHeight: 1400) == 480)
    }

    @Test("A short screen gets a window that fits with room to spare")
    func shortScreen() {
        #expect(BoostSettingsView.windowHeight(forScreenHeight: 500) == 420)
    }

    @Test("It never goes below a usable height")
    func floor() {
        #expect(BoostSettingsView.windowHeight(forScreenHeight: 300) == 360)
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
