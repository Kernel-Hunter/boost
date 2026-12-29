import SwiftUI

/// A version of iOS, watchOS or another system that Xcode's Simulator can run.
/// Xcode keeps every one it ever downloaded, about 8 GB each, where only its own
/// tool can remove them.
struct SimulatorRuntime: Identifiable, Equatable, Sendable {
    let id: String, name: String, bytes: UInt64

    /// Those that no simulator was made for. One with a simulator is in use,
    /// and removing it would break that simulator.
    static func unused(runtimes: Data, devices: Data) -> [SimulatorRuntime] {
        struct Runtime: Decodable {
            var identifier: String, runtimeIdentifier: String, version: String?, sizeBytes: UInt64?, deletable: Bool?, state: String?
        }
        struct Device: Decodable {}
        struct Devices: Decodable { var devices: [String: [Device]] }
        guard let all = try? JSONDecoder().decode([String: Runtime].self, from: runtimes),
              let used = try? JSONDecoder().decode(Devices.self, from: devices).devices else { return [] }
        return all.values.filter { r in
            // A type that is not listed at all says nothing about its simulators.
            r.deletable == true && r.state == "Ready" && used[r.runtimeIdentifier]?.isEmpty == true
        }
        .map { SimulatorRuntime(id: $0.identifier, name: name($0.runtimeIdentifier, version: $0.version), bytes: $0.sizeBytes ?? 0) }
        .filter { $0.bytes > 0 && UUID(uuidString: $0.id) != nil }
        .sorted { $0.bytes > $1.bytes }
    }

    /// "com.apple.CoreSimulator.SimRuntime.iOS-27-0" is "iOS 27.0".
    static func name(_ identifier: String, version: String?) -> String {
        let last = identifier.components(separatedBy: ".").last ?? identifier
        let parts = last.components(separatedBy: "-")
        return "\(parts[0]) \(version ?? parts.dropFirst().joined(separator: "."))"
    }

    static func now() -> [SimulatorRuntime] {
        guard let tool, let runtimes = run(tool, ["runtime", "list", "-j"]), let devices = run(tool, ["list", "devices", "-j"]) else { return [] }
        return unused(runtimes: runtimes, devices: devices)
    }

    /// False when it is in use by now, or Xcode's tool refused.
    static func remove(_ runtime: SimulatorRuntime) -> Bool {
        guard let tool, now().contains(where: { $0.id == runtime.id }) else { return false }
        return run(tool, ["runtime", "delete", runtime.id], patience: 120) != nil
    }

    /// Without Xcode, /usr/bin/xcrun would open a window that offers to install
    /// it. So Xcode's own copy is asked, and only when it is there.
    private static var tool: URL? {
        guard let said = run(URL(fileURLWithPath: "/usr/bin/xcode-select"), ["-p"]) else { return nil }
        let folder = String(decoding: said, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        let url = URL(fileURLWithPath: folder).appending(path: "usr/bin/simctl")
        return FileManager.default.isExecutableFile(atPath: url.path) ? url : nil
    }

    private static func run(_ tool: URL, _ arguments: [String], patience: TimeInterval = 15) -> Data? {
        let process = Process(), out = Pipe()
        process.executableURL = tool
        process.arguments = arguments
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let timeout = DispatchWorkItem { process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + patience, execute: timeout)
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        timeout.cancel()
        return process.terminationStatus == 0 ? data : nil
    }
}

struct SimulatorRow: View {
    let runtime: SimulatorRuntime
    @ObservedObject var engine: DiskEngine
    @StateObject private var asking = Flag()

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "iphone").font(.system(size: 13)).foregroundStyle(.secondary).padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(runtime.name) Simulator").font(.system(size: 13, weight: .medium))
                Text("Xcode downloaded this system, and no simulator uses it now. Needed again, it has to be downloaded again.")
                    .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Button("Remove…") { asking.on = true }.boostButton().controlSize(.small).disabled(engine.cleaning || engine.scanning)
            Text(fmtSize(runtime.bytes)).font(.system(size: 13, weight: .medium)).monospacedDigit().frame(width: 110, alignment: .trailing)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .boostSurface(cornerRadius: Radius.medium)
        .confirmationDialog("Remove the \(runtime.name) Simulator?", isPresented: $asking.on) {
            Button("Remove", role: .destructive) { engine.remove(runtime) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Frees \(fmtSize(runtime.bytes)). It does not go to the Trash. To build for \(runtime.name) you may need it: "
                 + "download it again in Xcode, Settings, Components.")
        }
    }
}
