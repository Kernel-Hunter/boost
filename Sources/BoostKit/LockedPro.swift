import SwiftUI

// What Boost Pro adds, shown in Boost with a lock. Only names, words and drawn
// examples live here: none of the Pro code is in Boost.

enum ProFeature: String, CaseIterable {
    case live, battery, lookBack = "look-back", health, startup, ports, duplicates, docker

    var place: AddOn.Place { self == .duplicates || self == .docker ? .disk : .sidebar }

    var title: String {
        switch self {
        case .live:       return "Live"
        case .battery:    return "Battery"
        case .lookBack:   return "Look Back"
        case .health:     return "Health"
        case .startup:    return "Startup"
        case .ports:      return "Ports"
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
        case .startup:    return "power"
        case .ports:      return "point.3.connected.trianglepath.dotted"
        case .duplicates: return "doc.on.doc"
        case .docker:     return "cube"
        }
    }

    var line: String {
        switch self {
        case .live:       return "Heat, fans, battery and network, as they happen."
        case .battery:    return "How worn it is, what it gives, and where it goes."
        case .lookBack:   return "What your Mac was doing at any time in the last two weeks."
        case .health:     return "Battery, drive, heat and crashes on one page."
        case .startup:    return "Everything that starts by itself, and which app put it there."
        case .ports:      return "Which app is listening for connections, and on which port."
        case .duplicates: return "Files you have more than once, and what the extra copies take."
        case .docker:     return "What Docker keeps on your disk, and what can go."
        }
    }

    /// Only what Boost Pro does today. A promise here would be a broken one there.
    var points: [ProPoint] {
        switch self {
        case .live:
            return [
                ProPoint(symbol: "thermometer.medium", title: "Heat as a chart", detail: "Processor and graphics, by the hottest sensor, every second."),
                ProPoint(symbol: "fan", title: "Fan control", detail: "Hold one speed, or draw a curve that follows the heat."),
                ProPoint(symbol: "dial.medium", title: "Smooth fan changes", detail: "Three paces, so the fan never jumps up and down."),
                ProPoint(symbol: "arrow.up.arrow.down", title: "Network speed", detail: "Download and upload now, and the total since you opened it."),
                ProPoint(symbol: "bolt", title: "Power", detail: "The watts going into the battery or leaving it."),
                ProPoint(symbol: "menubar.rectangle", title: "In the menu bar", detail: "The same figures and controls in the panel, one click away."),
            ]
        case .battery:
            return [
                ProPoint(symbol: "battery.75percent", title: "Charge limit", detail: "Stop anywhere from 20% to 95%, so the battery ages slower."),
                ProPoint(symbol: "arrow.down.to.line", title: "Discharge while plugged in", detail: "Go down to your limit without pulling the cable."),
                ProPoint(symbol: "thermometer.sun", title: "Pause when hot", detail: "Charging waits until the battery has cooled down."),
                ProPoint(symbol: "arrow.triangle.2.circlepath", title: "Calibration", detail: "Full, nearly empty and full again, done for you."),
                ProPoint(symbol: "calendar.badge.clock", title: "Schedule", detail: "A different limit for the days and hours you choose."),
                ProPoint(symbol: "chart.bar", title: "History", detail: "Level, heat and power over a week, and cycles for good."),
            ]
        case .lookBack:
            return [
                ProPoint(symbol: "dial.low", title: "The day as a dial", detail: "Turn it to any minute and see what your Mac was doing."),
                ProPoint(symbol: "square.stack.3d.up", title: "Apps at that moment", detail: "Which ones held the memory, and how much."),
                ProPoint(symbol: "exclamationmark.triangle", title: "Slow moments, marked", detail: "When memory was tight, the processor busy or the Mac hot."),
                ProPoint(symbol: "calendar", title: "Your week", detail: "Time with tight memory, heat, battery use and disk space."),
                ProPoint(symbol: "person.fill.questionmark", title: "The usual suspect", detail: "The app that was biggest when memory ran short."),
                ProPoint(symbol: "lock.shield", title: "Kept on this Mac", detail: "Two weeks of readings. Nothing is sent anywhere."),
            ]
        case .health:
            return [
                ProPoint(symbol: "battery.100percent", title: "Battery wear", detail: "What it still holds, compared with when it was new."),
                ProPoint(symbol: "internaldrive", title: "Drive life", detail: "How much of its rated life is left, and how much was written."),
                ProPoint(symbol: "thermometer.high", title: "Heat", detail: "Whether your Mac is slowing down to cool off."),
                ProPoint(symbol: "bell", title: "An alert when it runs hot", detail: "It names the app that was working hardest."),
                ProPoint(symbol: "xmark.octagon", title: "Crashes", detail: "Every app that crashed in the last 30 days, and how often."),
                ProPoint(symbol: "text.bubble", title: "In plain words", detail: "What went wrong, without reading a crash report."),
            ]
        case .startup:
            return [
                ProPoint(symbol: "list.bullet", title: "Every background program", detail: "Yours, everyone's on this Mac, and the system-wide ones."),
                ProPoint(symbol: "app.badge", title: "Who put it there", detail: "The app each one belongs to, with its icon."),
                ProPoint(symbol: "clock", title: "When it starts", detail: "At login, on a schedule, or kept running all the time."),
                ProPoint(symbol: "switch.2", title: "On and off", detail: "Switch off your own and they stop now. Nothing is deleted."),
                ProPoint(symbol: "questionmark.folder", title: "Leftovers", detail: "Entries that point to a program that is gone."),
                ProPoint(symbol: "folder", title: "Show in Finder", detail: "Go straight to the file behind each one."),
            ]
        case .ports:
            return [
                ProPoint(symbol: "number", title: "Every open port", detail: "With the name and icon of the program behind it."),
                ProPoint(symbol: "wifi", title: "Open to your network", detail: "What other devices on the same Wi-Fi can reach."),
                ProPoint(symbol: "lock.laptopcomputer", title: "Only on this Mac", detail: "What nobody outside can connect to."),
                ProPoint(symbol: "safari", title: "Open in the browser", detail: "Click a port to see what it serves."),
                ProPoint(symbol: "stop.circle", title: "Free a port", detail: "Stop the program that is in the way of your server."),
                ProPoint(symbol: "hammer", title: "Made for developers", detail: "The ports of macOS itself stay out of the list."),
            ]
        case .duplicates:
            return [
                ProPoint(symbol: "doc.text.magnifyingglass", title: "Compares contents", detail: "Two files match by what is in them, not by their names."),
                ProPoint(symbol: "folder.badge.plus", title: "Your folders", detail: "You choose where it looks."),
                ProPoint(symbol: "photo.on.rectangle", title: "Previews", detail: "See each file before you decide."),
                ProPoint(symbol: "checkmark.circle", title: "Extra copies in one click", detail: "It selects them for you. One copy always stays."),
                ProPoint(symbol: "trash", title: "To the Trash", detail: "Nothing is deleted for good, and you can put it back."),
                ProPoint(symbol: "externaldrive", title: "Real space only", detail: "Copies that take no extra room are not counted."),
            ]
        case .docker:
            return [
                ProPoint(symbol: "square.stack", title: "Images", detail: "How many there are, how many are used, and their size."),
                ProPoint(symbol: "shippingbox", title: "Containers", detail: "Running and stopped, and the space they take."),
                ProPoint(symbol: "hammer", title: "Build cache", detail: "Often the biggest part, and safe to build again."),
                ProPoint(symbol: "cylinder.split.1x2", title: "Volumes stay", detail: "Your databases are shown and never cleared."),
                ProPoint(symbol: "checkmark.seal", title: "Docker's own figures", detail: "Unused space as Docker itself measures it."),
                ProPoint(symbol: "exclamationmark.bubble", title: "Asks first", detail: "It says what will be lost before anything is removed."),
            ]
        }
    }
}

struct ProPoint: Equatable {
    var symbol: String
    var title: String
    var detail: String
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
    static func url(of feature: ProFeature, dark: Bool, in folder: URL) -> URL? {
        // Not every screen has a light one.
        (dark ? ["dark"] : ["light", "dark"]).map { folder.appending(path: "ProExamples/\(feature.rawValue)-\($0).jpg") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    static func picture(of feature: ProFeature, dark: Bool) -> NSImage? {
        var folders = [Bundle.main.resourceURL].compactMap { $0 }
        #if DEBUG
        folders.append(URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../Resources").standardizedFileURL)
        #endif
        return folders.lazy.compactMap { url(of: feature, dark: dark, in: $0) }.first.flatMap(NSImage.init(contentsOf:))
    }
}

struct LockedScreen: View {
    let feature: ProFeature
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                HStack(alignment: .center, spacing: 32) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 7) {
                            Image(systemName: "lock.fill").font(.system(size: 10, weight: .bold))
                            Text("Boost Pro").font(.system(size: 11.5, weight: .bold))
                        }
                        .foregroundStyle(.black).padding(.horizontal, 10).frame(height: 24)
                        .background(Color.brandFill, in: Capsule())
                        Text(feature.title).font(.boostDisplay).kerning(-0.6).accessibilityAddTraits(.isHeader)
                        Text(feature.line).font(.system(size: 14)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    example
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 24, alignment: .topLeading), count: 3), alignment: .leading, spacing: 22) {
                    ForEach(feature.points, id: \.title) { point in
                        VStack(alignment: .leading, spacing: 5) {
                            Image(systemName: point.symbol).font(.system(size: 15, weight: .medium)).foregroundStyle(Color.brand)
                                .frame(height: 20).padding(.bottom, 3).accessibilityHidden(true)
                            Text(point.title).font(.system(size: 13.5, weight: .semibold))
                            Text(point.detail).font(.system(size: 12)).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                Divider().opacity(0.5)
                Text("Boost Pro is a separate app and is not on sale yet. Everything else in Boost stays free. You can hide these pages in Settings.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(28)
            .boostSurface(cornerRadius: Radius.large)
            .boostArrive(0)
            .frame(maxWidth: 980)
            .padding(18)
            .frame(maxWidth: .infinity)
        }
    }

    /// The real screen, blurred and marked as an example, so nobody takes it for a reading.
    private var example: some View {
        ZStack {
            if let picture = ProExample.picture(of: feature, dark: scheme == .dark) {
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
        .frame(width: 340, height: 210)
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
