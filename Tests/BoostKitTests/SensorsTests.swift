import Testing
@testable import BoostKit

@Suite("Sensors")
struct SensorsTests {
    @Test("The hottest sensor counts, and nonsense does not")
    func hottest() {
        #expect(Sensors.hottest([0, 44.5, 61.2, 129, -3]) == 61.2)
        #expect(Sensors.hottest([0, 255]) == nil)
    }

    @Test("Each sensor is told apart by its name")
    func kinds() {
        #expect(Sensors.kind(of: "Tp0a", chip: "Apple M5") == \.cpuHeat)
        #expect(Sensors.kind(of: "Tp0P", chip: "Intel(R) Core(TM) i7") == nil)   // the power supply
        #expect(Sensors.kind(of: "Tg05", chip: "Apple M5") == \.gpuHeat)
        #expect(Sensors.kind(of: "Tf04", chip: "Apple M3 Pro") == \.cpuHeat)
        #expect(Sensors.kind(of: "Tf04", chip: "Apple M5") == nil)
        #expect(Sensors.kind(of: "TC0P", chip: "Intel(R) Core(TM) i7") == \.cpuHeat)
        #expect(Sensors.kind(of: "TC3C", chip: "Intel(R) Core(TM) i7") == \.cpuHeat)
        #expect(Sensors.kind(of: "TG0D", chip: "Intel(R) Core(TM) i7") == \.gpuHeat)
        #expect(Sensors.kind(of: "TCMb", chip: "Intel(R) Core(TM) i7") == nil)
        #expect(Sensors.kind(of: "TB0T", chip: "Apple M5") == nil)   // the battery
    }

    @Test("Values are read in the form each chip writes them")
    func decode() {
        #expect(Sensors.decode([0, 0, 72, 66], type: "flt ") == 50)
        #expect(Sensors.decode([0x32, 0x80], type: "sp78") == 50.5)
        #expect(Sensors.decode([0x1F, 0x40], type: "fpe2") == 2000)
        #expect(Sensors.decode([2], type: "ui8 ") == 2)
        #expect(Sensors.decode([1], type: "flt ") == nil)
    }

    @Test("Graphics use comes from the driver, as a share")
    func graphics() {
        #expect(Sensors.share(in: ["Device Utilization %": 57]) == 0.57)
        #expect(Sensors.share(in: ["GPU Activity(%)": 12]) == 0.12)
        #expect(Sensors.share(in: [:]) == nil)
    }

    @Test("Heat in words follows the number")
    func words() {
        #expect(heatText(51.6) == "52 °C")
        #expect(heatText(nil) == nil)
    }
}

@Suite("Names in the list")
struct ShownNameTests {
    @Test("A row always has a name")
    func names() {
        #expect(SystemScan.shownName("Safari", path: "/Applications/Safari.app") == "Safari")
        #expect(SystemScan.shownName("", path: "/System/Library/CoreServices/Thing.app") == "Thing")
        #expect(SystemScan.shownName(" \u{200B}", path: "/usr/libexec/helper") == "helper")
        #expect(SystemScan.shownName(nil, path: nil) == "Unknown")
    }
}
