import Foundation
import Testing
@testable import BoostKit

@Suite("Simulator systems nobody uses")
struct SimulatorRuntimeTests {
    private let one = "14CBE23E-D61A-4224-8D0A-1A4792F2C631", two = "24CBE23E-D61A-4224-8D0A-1A4792F2C632"
    private func runtimes(_ id: String, deletable: Bool = true, state: String = "Ready") -> Data {
        Data(#"""
        {"\#(id)":{"identifier":"\#(id)","runtimeIdentifier":"com.apple.CoreSimulator.SimRuntime.iOS-27-0","version":"27.0",
        "sizeBytes":8067000161,"deletable":\#(deletable),"state":"\#(state)","kind":"x"}}
        """#.utf8)
    }
    private func devices(_ list: String) -> Data { Data(#"{"devices":{\#(list)}}"#.utf8) }
    private let none = #""com.apple.CoreSimulator.SimRuntime.iOS-27-0":[]"#

    @Test("One without a simulator is listed, by a name people know")
    func listed() {
        #expect(SimulatorRuntime.unused(runtimes: runtimes(one), devices: devices(none)) == [SimulatorRuntime(id: one, name: "iOS 27.0", bytes: 8_067_000_161)])
        #expect(SimulatorRuntime.name("com.apple.CoreSimulator.SimRuntime.watchOS-11-2", version: nil) == "watchOS 11.2")
    }

    @Test("Never one in use, one macOS keeps, or one nobody can be sure about")
    func kept() {
        let used = #""com.apple.CoreSimulator.SimRuntime.iOS-27-0":[{"name":"iPhone 17","udid":"x"}]"#
        #expect(SimulatorRuntime.unused(runtimes: runtimes(one), devices: devices(used)).isEmpty)
        #expect(SimulatorRuntime.unused(runtimes: runtimes(one), devices: devices("")).isEmpty)
        #expect(SimulatorRuntime.unused(runtimes: runtimes(one, deletable: false), devices: devices(none)).isEmpty)
        #expect(SimulatorRuntime.unused(runtimes: runtimes(one, state: "Deleting"), devices: devices(none)).isEmpty)
        #expect(SimulatorRuntime.unused(runtimes: runtimes("all"), devices: devices(none)).isEmpty)
        #expect(SimulatorRuntime.unused(runtimes: Data("oops".utf8), devices: devices(none)).isEmpty)
        #expect(SimulatorRuntime.unused(runtimes: runtimes(one), devices: Data()).isEmpty)
    }
}
