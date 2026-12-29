import SwiftUI

// What Boost Pro adds, shown in Boost with a lock. Only names, words and drawn
// examples live here: none of the Pro code is in Boost.

enum ProFeature: String, CaseIterable {
    case live, battery, lookBack = "look-back", health, safety, startup, ports, drive, duplicates, docker

    var place: AddOn.Place { [.drive, .duplicates, .docker].contains(self) ? .disk : .sidebar }

    var title: String {
        switch self {
        case .live:       return "Live"
        case .battery:    return "Battery"
        case .lookBack:   return "Look Back"
        case .health:     return "Health"
        case .safety:     return "Safety"
        case .startup:    return "Startup"
        case .ports:      return "Ports"
        case .drive:      return "Drive"
        case .duplicates: return "Duplicates"
        case .docker:     return "Docker"
        }
    }

    var symbol: String {
        switch self {
        case .live:       return "waveform.path.ecg"
        case .battery:    return "battery.75percent"
        case .lookBack:   return "clock.arrow.circlepath"
        case .health:     return "heart.text.square"
        case .safety:     return "shield.lefthalf.filled"
        case .startup:    return "power"
        case .ports:      return "point.3.connected.trianglepath.dotted"
        case .drive:      return "internaldrive"
        case .duplicates: return "doc.on.doc"
        case .docker:     return "cube"
        }
    }

    var line: String {
        switch self {
        case .live:       return "Heat, fans, battery and network, as they happen."
        case .battery:    return "How worn it is, what it gives, and where it goes."
        case .lookBack:   return "What your Mac was doing at any time in the last two weeks."
        case .health:     return "Protection, hardware and upkeep, checked, with what to do."
        case .safety:     return "Known malware and odd behavior on this Mac, with the evidence."
        case .startup:    return "Everything that starts by itself, and which app put it there."
        case .ports:      return "Which app is listening for connections, and on which port."
        case .drive:      return "What the drive is doing now, and how worn it is."
        case .duplicates: return "Files you have more than once, and what the extra copies take."
        case .docker:     return "What Docker keeps on your disk, and what can go."
        }
    }

    /// Only what Boost Pro does today. A promise here would be a broken one there.
    var points: [String] {
        switch self {
        case .live:
            return ["Heat as a chart, every second",
                    "Fan control, with a curve of your own",
                    "Smooth fan changes, at your pace",
                    "What uses the processor and graphics",
                    "Power and network, app by app",
                    "The same in the menu bar"]
        case .battery:
            return ["Charge limit from 20% to 95%",
                    "Discharge while plugged in",
                    "Pause charging when hot",
                    "Calibration, done for you",
                    "Limits on a schedule",
                    "Level, heat and power over a week"]
        case .lookBack:
            return ["The day as a dial",
                    "Which apps held the memory",
                    "Slow moments, marked",
                    "Your week in one page",
                    "The app behind most trouble",
                    "Two weeks, kept on this Mac"]
        case .health:
            return ["Up to 20 checks in one go",
                    "Encryption, firewall and updates",
                    "Battery and drive wear",
                    "What to do about each problem",
                    "Crashes of the last 30 days",
                    "An alert when it runs hot"]
        case .safety:
            return ["Apple's own malware rules, run on demand",
                    "Who made each app, and if it was changed",
                    "Startup items and programs that hide",
                    "Browser extensions that read every page",
                    "New apps and downloads, checked at once",
                    "Check a file, link or message for scams"]
        case .startup:
            return ["Every background program",
                    "The app each one belongs to",
                    "When it starts, and if it runs",
                    "Switch it off, and back on",
                    "The system's own, with a password",
                    "Leftovers of deleted apps"]
        case .ports:
            return ["Every open port, with its app",
                    "What your network can reach",
                    "What stays on this Mac",
                    "Open a port in the browser",
                    "Stop the one in the way"]
        case .drive:
            return ["Read and write speed, live",
                    "Total written and read",
                    "Temperature and life left",
                    "Hours running and power cycles",
                    "Eject external disks",
                    "The same in the menu bar"]
        case .duplicates:
            return ["Compares contents, not names",
                    "Looks in the folders you choose",
                    "A preview of each file",
                    "Selects the extra copies for you",
                    "One copy always stays"]
        case .docker:
            return ["Images, containers, build cache",
                    "Unused space, measured by Docker",
                    "Your databases are never cleared",
                    "Asks before anything goes"]
        }
    }
}

extension AddOns {
    /// The screens another build registered or, in Boost by itself, the locked ones.
    static func shown(registered: [AddOn], hidden: Bool) -> [AddOn] {
        guard registered.isEmpty else { return registered }
        guard !hidden else { return [] }
        return ProFeature.allCases.map { feature in
            var addOn = AddOn(id: feature.rawValue, place: feature.place, title: feature.title, symbol: feature.symbol,
                              help: "\(feature.line) Part of Boost Pro.") { LockedScreen(feature: feature) }
            addOn.locked = true
            return addOn
        }
    }
}

/// Real Boost Pro screens. They are blurred in the files themselves, so nothing
/// in them can be read, and Boost works without them.
enum ProExample {
    static func url(of feature: ProFeature, in folder: URL) -> URL? {
        let url = folder.appending(path: "ProExamples/\(feature.rawValue)-dark.jpg")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    static func picture(of feature: ProFeature) -> NSImage? {
        var folders = [Bundle.main.resourceURL].compactMap { $0 }
        #if DEBUG
        folders.append(URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../Resources").standardizedFileURL)
        #endif
        return folders.lazy.compactMap { url(of: feature, in: $0) }.first.flatMap(NSImage.init(contentsOf:))
    }
}

struct LockedScreen: View {
    let feature: ProFeature

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 16)
            HStack(alignment: .center, spacing: 32) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 7) {
                        Image(systemName: "lock.fill").font(.system(size: 10, weight: .bold))
                        Text("Boost Pro").font(.system(size: 11.5, weight: .bold))
                    }
                    .foregroundStyle(.black).padding(.horizontal, 10).frame(height: 24)
                    .background(Color.brandFill, in: Capsule())
                    VStack(alignment: .leading, spacing: 6) {
                        Text(feature.title).font(.boostDisplay).kerning(-0.6).accessibilityAddTraits(.isHeader)
                        Text(feature.line).font(.system(size: 14)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    VStack(alignment: .leading, spacing: 9) {
                        ForEach(feature.points, id: \.self) { point in
                            HStack(spacing: 9) {
                                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.brand)
                                Text(point).font(.system(size: 13))
                            }
                        }
                    }
                    Text("Boost Pro is a separate app and is not on sale yet. Everything else in Boost stays free.")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: 270, alignment: .leading)
                example
            }
            .padding(28)
            .boostSurface(cornerRadius: Radius.large)
            .boostArrive(0)
            .padding(.horizontal, 18)
            Spacer(minLength: 16)
            Text("You can hide these in Settings.").font(.system(size: 11)).foregroundStyle(.secondary).padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The real screen, blurred and marked as an example, so nobody takes it for a reading.
    private var example: some View {
        ZStack {
            if let picture = ProExample.picture(of: feature) {
                Image(nsImage: picture).resizable().scaledToFill()
            } else {
                rows.blur(radius: 5).opacity(0.85)
            }
            VStack(spacing: 8) {
                Image(systemName: "lock.fill").font(.system(size: 20, weight: .semibold))
                    .frame(width: 52, height: 52).background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.25), lineWidth: 1))
                Text("Example").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: 400).frame(height: 300)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
        .accessibilityHidden(true)
    }

    private var rows: some View {
        VStack(spacing: 14) {
            ForEach(0..<6, id: \.self) { i in
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 8).fill([Color.sky1, .mint1, .violet1, .amber1, .coral1, .mint1][i]).frame(width: 30, height: 30)
                    VStack(alignment: .leading, spacing: 5) {
                        Capsule().fill(Color.primary.opacity(0.7)).frame(width: [120, 90, 150, 104, 132, 84][i], height: 8)
                        Capsule().fill(Color.primary.opacity(0.25)).frame(width: [170, 140, 120, 180, 150, 130][i], height: 6)
                    }
                    Spacer()
                    Capsule().fill(Color.brand).frame(width: [70, 58, 46, 34, 26, 18][i], height: 8)
                }
            }
        }
        .padding(24)
    }
}
