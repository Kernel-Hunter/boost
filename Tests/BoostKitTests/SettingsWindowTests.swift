import Testing
@testable import BoostKit

/// The Settings window used to be as tall as its whole form. On a short screen
/// the bottom ran off the edge and nothing scrolled.
@Suite("Settings window height")
struct SettingsWindowTests {

    @Test("A tall screen gets the full-size window")
    func tallScreen() {
        #expect(BoostSettingsView.windowHeight(forScreenHeight: 1400) == 820)
    }

    @Test("A short screen gets a window that fits with room to spare")
    func shortScreen() {
        #expect(BoostSettingsView.windowHeight(forScreenHeight: 700) == 620)
    }

    @Test("It never goes below a usable height")
    func floor() {
        #expect(BoostSettingsView.windowHeight(forScreenHeight: 300) == 360)
    }
}
