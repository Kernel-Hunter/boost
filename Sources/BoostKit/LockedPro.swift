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

    var points: [String] {
        switch self {
        case .live:       return ["Processor and graphics heat over time", "A fan curve of your own", "Download and upload speed"]
        case .battery:    return ["Health, cycles and the adapter", "Level, heat and power over a week", "Which apps use the most energy"]
        case .lookBack:   return ["Turn a dial to any minute", "See which apps held the memory", "Find what made it slow last night"]
        case .health:     return ["Battery wear and charge cycles", "Drive condition", "Apps that crashed lately"]
        case .startup:    return ["Login items and background helpers", "The app each one belongs to", "Turn off what you do not need"]
        case .ports:      return ["Port numbers with the app's name", "What is open to your network", "Quit the one that is in the way"]
        case .duplicates: return ["Compares contents, not names", "Always keeps one copy", "Extra copies go to the Trash"]
        case .docker:     return ["Images, containers and build cache", "Unused space, measured by Docker", "A warning before anything is removed"]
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

    /// Drawn, blurred, and marked as an example, so nobody takes it for a reading.
    private var example: some View {
        ZStack {
            Group {
                switch feature {
                case .lookBack: dial
                case .health, .live: gauges
                default:        rows
                }
            }
            .blur(radius: 5).opacity(0.85)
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

    private var dial: some View {
        ZStack {
            ForEach(0..<72, id: \.self) { i in
                let tall = 14 + 26 * abs(sin(Double(i) * 0.31) * cos(Double(i) * 0.11))
                Capsule().fill(i % 17 == 0 ? Color.amber1 : Color.brand.opacity(0.4 + tall / 70))
                    .frame(width: 4, height: tall).offset(y: -112 + tall / 2)
                    .rotationEffect(.degrees(Double(i) * 5))
            }
        }
    }

    private var gauges: some View {
        LazyVGrid(columns: [GridItem(), GridItem()], spacing: 18) {
            ForEach(Array([Color.mint1, .sky1, .amber1, .violet1].enumerated()), id: \.offset) { i, color in
                ZStack {
                    Circle().stroke(Color.primary.opacity(0.12), lineWidth: 11)
                    Circle().trim(from: 0, to: [0.91, 0.7, 0.42, 0.6][i]).stroke(color, style: StrokeStyle(lineWidth: 11, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 96, height: 96)
            }
        }
        .padding(24)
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
