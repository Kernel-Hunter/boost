import Foundation
import IOKit

/// How hot the chip is and how busy the graphics are. Both are read, never
/// guessed: what a Mac does not report stays nil and is not shown.
public struct ChipReading: Equatable, Sendable {
    public var cpuHeat: Double?
    public var gpuHeat: Double?
    public var gpuShare: Double?
    public var fans: [Fan] = []
    public var batteryHeat: Double?

    public init(cpuHeat: Double? = nil, gpuHeat: Double? = nil, gpuShare: Double? = nil, fans: [Fan] = []) {
        self.cpuHeat = cpuHeat
        self.gpuHeat = gpuHeat
        self.gpuShare = gpuShare
        self.fans = fans
    }
}

/// In turns per minute. Zero is normal: many Macs stop their fans when cool.
public struct Fan: Equatable, Sendable, Identifiable {
    public var id: Int
    public var speed: Double
    public var lowest: Double
    public var highest: Double
    /// An app has set the speed, so macOS does not.
    public var held = false

    public init(id: Int, speed: Double, lowest: Double, highest: Double, held: Bool = false) {
        self.held = held
        self.id = id
        self.speed = speed
        self.lowest = lowest
        self.highest = highest
    }
}

public func heatText(_ celsius: Double?) -> String? { celsius.map { "\(Int($0.rounded())) °C" } }

/// Talks to the System Management Controller, which holds the temperatures.
/// No password needed for reading.
public actor Sensors {
    public static let shared = Sensors()

    private struct Key { let code: UInt32; let size: UInt32; let type: UInt32 }
    private var connection: io_connect_t = 0
    private var found: (cpu: [Key], gpu: [Key])?
    private var batteryKey: Key?
    private var fanKeys: [(speed: Key, lowest: Key, highest: Key, held: Key?)] = []

    public func read() -> ChipReading {
        if found == nil { found = open() ? search() : ([], []) }
        var reading = ChipReading(cpuHeat: Self.hottest(found!.cpu.compactMap(value)),
                           gpuHeat: Self.hottest(found!.gpu.compactMap(value)),
                           gpuShare: Self.graphicsShare(),
                           fans: fanKeys.enumerated().compactMap { i, keys in
                               guard let speed = value(keys.speed), let low = value(keys.lowest), let high = value(keys.highest), high > low else { return nil }
                               return Fan(id: i, speed: max(0, speed), lowest: low, highest: high, held: keys.held.flatMap(value) == 1)
                           })
        reading.batteryHeat = batteryKey.flatMap(value).flatMap { Self.hottest([$0]) }
        return reading
    }

    /// A chip has dozens of sensors. The hottest is the one that decides when it
    /// slows down. Parked cores answer zero, broken ones nonsense.
    static func hottest(_ values: [Double]) -> Double? {
        values.filter { $0 > 10 && $0 < 125 }.max()
    }

    /// The graphics driver counts this itself. The largest, if there are two chips.
    static func graphicsShare() -> Double? {
        var list: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &list) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(list) }
        var best: Double?
        while case let service = IOIteratorNext(list), service != 0 {
            defer { IOObjectRelease(service) }
            let stats = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? [String: Any]
            if let share = share(in: stats ?? [:]) { best = max(best ?? 0, share) }
        }
        return best
    }

    static func share(in stats: [String: Any]) -> Double? {
        // Some AMD drivers only have the second name.
        ((stats["Device Utilization %"] ?? stats["GPU Activity(%)"]) as? NSNumber).map { min(1, max(0, $0.doubleValue / 100)) }
    }

    // MARK: - The controller

    /// The names the chip's own sensors go by: Tp and Te for the processor
    /// cores (also Tf on M3), Tg for the graphics.
    static func kind(of name: String, chip: String) -> WritableKeyPath<ChipReading, Double?>? {
        if name.hasPrefix("Tg") { return \.gpuHeat }
        if chip.hasPrefix("Apple"), name.hasPrefix("Tp") || name.hasPrefix("Te") { return \.cpuHeat }
        if name.hasPrefix("Tf"), chip.hasPrefix("Apple M3") { return \.cpuHeat }
        // Intel: TC and a number for the processor and its cores, TG and a
        // number for a graphics chip.
        if !chip.hasPrefix("Apple"), name.count == 4, name.dropFirst(2).first?.isNumber == true {
            if name.hasPrefix("TC") { return \.cpuHeat }
            if name.hasPrefix("TG") { return \.gpuHeat }
        }
        return nil
    }

    static func decode(_ bytes: [UInt8], type: String) -> Double? {
        switch type {
        case "flt " where bytes.count >= 4:
            return Double(Float(bitPattern: UInt32(bytes[0]) | UInt32(bytes[1]) << 8 | UInt32(bytes[2]) << 16 | UInt32(bytes[3]) << 24))
        case "sp78" where bytes.count >= 2:
            return Double(Int16(bitPattern: UInt16(bytes[0]) << 8 | UInt16(bytes[1]))) / 256
        case "fpe2" where bytes.count >= 2:
            return Double(UInt16(bytes[0]) << 8 | UInt16(bytes[1])) / 4
        case "ui8 " where !bytes.isEmpty:
            return Double(bytes[0])
        default: return nil
        }
    }

    private func open() -> Bool {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }
        return IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS
    }

    /// Every sensor by its number, once. A couple of thousand short questions.
    private func search() -> (cpu: [Key], gpu: [Key]) {
        var cpu: [Key] = [], gpu: [Key] = []
        guard let count = ask(Self.code("#KEY"), command: 5, size: 4) else { return (cpu, gpu) }
        let total = Self.number(count, at: 48, bigEndian: true)
        let chip = MemoryReport.sysctlString("machdep.cpu.brand_string")
        for index in 0..<min(total, 10_000) {
            guard let answer = ask(0, command: 8, index: index) else { continue }
            let code = Self.number(answer, at: 0)
            guard let kind = Self.kind(of: Self.name(code), chip: chip), let info = ask(code, command: 9) else { continue }
            let key = Key(code: code, size: Self.number(info, at: 28), type: Self.number(info, at: 32))
            guard ["flt ", "sp78"].contains(Self.name(key.type)) else { continue }
            if kind == \.cpuHeat { cpu.append(key) } else { gpu.append(key) }
        }
        batteryKey = key("TB0T")
        if let count = key("FNum").flatMap(value) {
            for i in 0..<min(8, Int(count)) {
                if let speed = key("F\(i)Ac"), let low = key("F\(i)Mn"), let high = key("F\(i)Mx") { fanKeys.append((speed, low, high, key("F\(i)md") ?? key("F\(i)Md"))) }
            }
        }
        return (cpu, gpu)
    }

    private func key(_ name: String) -> Key? {
        ask(Self.code(name), command: 9).map { Key(code: Self.code(name), size: Self.number($0, at: 28), type: Self.number($0, at: 32)) }
    }

    private func value(_ key: Key) -> Double? {
        guard let answer = ask(key.code, command: 5, size: key.size) else { return nil }
        return Self.decode(Array(answer[48..<48 + Int(min(key.size, 32))]), type: Self.name(key.type))
    }

    /// One question is 80 bytes and so is the answer: the name at 0, the size at
    /// 28, the type at 32, the result at 40, the command at 42, a number at 44,
    /// and the value from 48.
    private func ask(_ code: UInt32, command: UInt8, size: UInt32 = 0, index: UInt32 = 0) -> [UInt8]? {
        var question = [UInt8](repeating: 0, count: 80), answer = question, length = 80
        Self.put(code, into: &question, at: 0)
        Self.put(size, into: &question, at: 28)
        question[42] = command
        Self.put(index, into: &question, at: 44)
        guard IOConnectCallStructMethod(connection, 2, question, 80, &answer, &length) == KERN_SUCCESS, answer[40] == 0 else { return nil }
        return answer
    }

    private static func put(_ n: UInt32, into bytes: inout [UInt8], at i: Int) {
        for k in 0..<4 { bytes[i + k] = UInt8(truncatingIfNeeded: n >> (8 * UInt32(k))) }
    }

    private static func number(_ bytes: [UInt8], at i: Int, bigEndian: Bool = false) -> UInt32 {
        (0..<4).reduce(0) { $0 | UInt32(bytes[i + $1]) << (8 * UInt32(bigEndian ? 3 - $1 : $1)) }
    }

    static func code(_ name: String) -> UInt32 { name.utf8.reduce(0) { $0 << 8 | UInt32($1) } }
    static func name(_ code: UInt32) -> String {
        String(decoding: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: code >> $0) }, as: UTF8.self)
    }
}
