import SwiftUI

/// Everything about disk space lives here: one overview, then a place for each
/// kind of thing that fills a disk. These used to be five separate tabs.
public enum DiskSection: String, CaseIterable, Identifiable {
    case overview, caches, projects, largeFiles, aiModels, apps
    public var id: String { rawValue }

    var title: String {
        switch self {
        case .overview:   return "Overview"
        case .caches:     return "Caches"
        case .projects:   return "Projects"
        case .largeFiles: return "Large Files"
        case .aiModels:   return "AI Models"
        case .apps:       return "Apps"
        }
    }

    var symbol: String {
        switch self {
        case .overview:   return "square.grid.2x2"
        case .caches:     return "shippingbox"
        case .projects:   return "hammer"
        case .largeFiles: return "doc"
        case .aiModels:   return "cpu"
        case .apps:       return "app.dashed"
        }
    }

    /// One hue per kind, the same in the map, the bar and the list.
    var color: Color {
        switch self {
        case .overview:   return .secondary
        case .caches:     return .brand
        case .projects:   return Color(red: 0.35, green: 0.56, blue: 0.95)
        case .largeFiles: return Color(red: 0.95, green: 0.65, blue: 0.25)
        case .aiModels:   return Color(red: 0.66, green: 0.48, blue: 0.94)
        case .apps:       return Color(red: 0.93, green: 0.45, blue: 0.56)
        }
    }

    var about: String {
        switch self {
        case .overview:   return ""
        case .caches:     return "Kept by apps and tools to save time"
        case .projects:   return "Build folders in projects you have left alone"
        case .largeFiles: return "The biggest files in your own folders"
        case .aiModels:   return "Downloaded by Ollama, Hugging Face and LM Studio"
        case .apps:       return "Installed apps, and what they leave behind"
        }
    }
}

@MainActor
final class DiskSectionSelection: ObservableObject {
    static let shared = DiskSectionSelection()
    @Published var section: DiskSection {
        didSet {
            UserDefaults.standard.set(section.rawValue, forKey: "diskSection")
            addOn = nil
        }
    }
    /// The add-on section on screen instead, when there is one.
    @Published var addOn: String?
    init() {
        section = DiskSection(rawValue: UserDefaults.standard.string(forKey: "diskSection") ?? "") ?? .overview
    }
}

struct DiskSpaceView: View {
    @ObservedObject private var selection = DiskSectionSelection.shared

    var body: some View {
        VStack(spacing: 0) {
            sections
            Group {
                if let addOn = AddOns.at(.disk).first(where: { $0.id == selection.addOn }) {
                    addOn.content()
                } else {
                    switch selection.section {
                    case .overview:   DiskOverviewView()
                    case .caches:     DiskView(engine: DiskEngine.shared)
                    case .projects:   ProjectView(engine: ProjectEngine.shared)
                    case .largeFiles: LargeFileView(engine: LargeFileEngine.shared)
                    case .aiModels:   ModelView(engine: ModelEngine.shared)
                    case .apps:       UninstallView()
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var sections: some View {
        HStack(spacing: 2) {
            ForEach(DiskSection.allCases) { section in
                SectionButton(title: section.title, symbol: section.symbol,
                              color: section == .overview ? .secondary : section.color,
                              selected: selection.addOn == nil && selection.section == section) {
                    selection.section = section
                }
            }
            ForEach(AddOns.at(.disk)) { addOn in
                SectionButton(title: addOn.title, symbol: addOn.symbol, color: .brand,
                              selected: selection.addOn == addOn.id) { selection.addOn = addOn.id }
                    .help(addOn.help)
            }
        }
        .padding(4)
        .boostGlassCapsule()
        .padding(.top, 14).padding(.bottom, selection.section == .apps ? 12 : 0)
        .boostAnimation(.spring(response: 0.3, dampingFraction: 1.0), value: selection.section)
    }
}

private struct SectionButton: View {
    let title: String
    let symbol: String
    let color: Color
    let selected: Bool
    let action: () -> Void
    @StateObject private var hover = RowHover()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(selected ? color : Color.secondary)
                Text(title).font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected || hover.on ? Color.primary : Color.secondary)
            }
            .fixedSize()
            .padding(.horizontal, AddOns.at(.disk).isEmpty ? 13 : 9).padding(.vertical, 6)
            .background(Color.primary.opacity(selected ? 0.12 : hover.on ? 0.05 : 0), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hover.on = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Overview

struct DiskOverviewView: View {
    @ObservedObject private var engine = Engine.shared
    @ObservedObject private var caches = DiskEngine.shared
    @ObservedObject private var projects = ProjectEngine.shared
    @ObservedObject private var files = LargeFileEngine.shared
    @ObservedObject private var models = ModelEngine.shared
    @ObservedObject private var apps = UninstallEngine.shared
    @ObservedObject private var history = CleanHistory.shared
    /// Large files and models are read only once you ask: macOS may put up a
    /// permission prompt for Downloads and Documents. After that, on opening.
    @AppStorage("diskScanAll") private var scanAll = false

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                header
                if caches.scheduledCleanWaiting { firstScheduled }
                map
                HStack(alignment: .top, spacing: 12) {
                    startHere.frame(maxHeight: .infinity, alignment: .top)
                    removed.frame(maxHeight: .infinity, alignment: .top)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(18)
        }
        .confirmationDialog("Clean \(fmtSize(caches.safeBytes)) of safe caches?",
                            isPresented: $caches.confirmingSafe) {
            Button("Delete and Free the Space") { caches.cleanSafe(toTrash: false) }
            Button("Move to Trash") { caches.cleanSafe(toTrash: true) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(caches.safeTargets.map(\.name).joined(separator: ", ")
                + ". The tools that made these fetch or build them again when needed. "
                + "Anything in use right now is left alone.")
        }
        .onAppear(perform: start)
    }

    private func start() {
        if caches.lastScan == nil { caches.scan() }
        if projects.lastScan == nil { projects.scan() }
        if apps.apps.isEmpty { apps.load() }
        if scanAll {
            if models.lastScan == nil { models.scan() }
            if files.lastScan == nil { files.scan() }
        }
    }

    private func scanEverything() {
        scanAll = true
        caches.scan()
        projects.scan()
        models.scan()
        files.scan()
        apps.load()
    }

    private var scanning: Bool {
        caches.scanning || projects.scanning || files.scanning || models.scanning || apps.loading
    }

    // MARK: Figures

    private func items(_ section: DiskSection) -> [SpaceItem] {
        switch section {
        case .overview:   return []
        case .caches:     return caches.targets.map { SpaceItem(id: $0.id, name: $0.name, bytes: $0.bytes) }
        case .projects:   return projects.items.map { SpaceItem(id: $0.id, name: $0.projectName, bytes: $0.bytes) }
        case .largeFiles: return files.items.filter { file in
                // Counted under Projects already.
                !projects.items.contains { file.id.hasPrefix($0.id + "/") }
            }.map { SpaceItem(id: $0.id, name: $0.name, bytes: $0.bytes) }
        case .aiModels:   return models.items.map { SpaceItem(id: $0.id, name: $0.name, bytes: $0.bytes) }
        case .apps:       
            // Docker's disk image holds databases and files, so it is Docker's
            // own data and not a cache.
            let docker = caches.dockerImage.map { [SpaceItem(id: "docker", name: "Docker data", bytes: $0.bytes)] } ?? []
            return apps.apps.map { SpaceItem(id: $0.id, name: $0.name, bytes: $0.bytes ?? 0) } + docker
        }
    }

    private var groups: [(section: DiskSection, items: [SpaceItem], bytes: UInt64)] {
        DiskSection.allCases
            .map { section in
                let all = items(section)
                // Models share files, which only the whole set can count.
                let bytes = section == .aiModels ? ModelScan.freedBytes(models.items) : all.reduce(0) { $0 + $1.bytes }
                return (section, all, bytes)
            }
            .filter { $0.bytes > 0 }
            .sorted { $0.bytes > $1.bytes }
    }

    // MARK: Header

    private var header: some View {
        let disk = engine.diskSpace ?? (free: 0, total: 0)
        let safe = caches.safeBytes
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(fmtDisk(disk.free)).font(.boostDisplay).monospacedDigit().kerning(-0.6)
                        Text("free of \(fmtDisk(disk.total))")
                            .font(.system(size: 14)).foregroundStyle(.secondary)
                    }
                    Text(scanning ? "Measuring what fills the rest…"
                         : safe > 0 ? "\(fmtSize(safe)) is safe to clean right now." : "Nothing here needs cleaning.")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button { scanEverything() } label: {
                    HStack(spacing: 6) {
                        if scanning { ProgressView().controlSize(.mini) } else { Image(systemName: "arrow.clockwise") }
                        Text(scanAll ? "Scan Again" : "Scan Everything")
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.bordered).controlSize(.large)
                .disabled(scanning)
                .help("Also looks at large files and AI models. macOS may ask to allow your folders.")

                Button { caches.confirmingSafe = true } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "sparkles")
                        Text(caches.cleaning ? "Cleaning…" : "Clean Safe Items").fontWeight(.semibold)
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent).controlSize(.large).tint(Color.brandStrong)
                .disabled(safe == 0 || caches.scanning || caches.cleaning)
            }
            DiskBar(total: disk.total, free: disk.free, parts: groups.map { ($0.section, $0.bytes) })
        }
        .padding(.horizontal, 22).padding(.vertical, 18)
        .boostGlass(cornerRadius: Radius.large)
    }

    // MARK: Map

    @ViewBuilder private var map: some View {
        let groups = groups
        if groups.isEmpty {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Drawing your disk…").font(.system(size: 13)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity).frame(height: 300)
            .boostSurface(cornerRadius: Radius.large)
        } else {
            SpaceMapView(groups: groups.map { ($0.section, $0.items, $0.bytes) }) { section in
                DiskSectionSelection.shared.section = section
            }
            .frame(height: 320)
        }
    }

    // MARK: Cards

    private var startHere: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Where to look").font(.system(size: 13, weight: .semibold)).padding(.bottom, 4)
            ForEach(DiskSection.allCases.filter { $0 != .overview }) { section in
                OverviewRow(section: section, bytes: groups.first { $0.section == section }?.bytes,
                            state: state(section)) {
                    DiskSectionSelection.shared.section = section
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .boostSurface(cornerRadius: Radius.large)
    }

    private func state(_ section: DiskSection) -> String {
        switch section {
        case .largeFiles where files.lastScan == nil, .aiModels where models.lastScan == nil:
            return files.scanning || models.scanning ? "Measuring…" : "Not scanned"
        default:
            return scanning ? "Measuring…" : "Nothing found"
        }
    }

    private var removed: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Removed with Boost").font(.system(size: 13, weight: .semibold))
                Spacer()
                if history.log.total > 0 {
                    Text(fmtSize(history.log.total))
                        .font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit()
                }
            }
            if history.log.entries.isEmpty {
                Text("Nothing yet. Every clean is listed here, with what went and how much it was.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(history.log.entries.prefix(5)) { entry in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(entry.what).font(.system(size: 12, weight: .medium)).lineLimit(1)
                            Text(entry.date.formatted(.relative(presentation: .named))
                                + (entry.trashed ? ", in the Trash" : "") + (entry.scheduled ? ", scheduled" : ""))
                                .font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 6)
                        Text(fmtSize(entry.bytes)).font(.system(size: 12, design: .rounded)).monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .help(entry.what)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .boostSurface(cornerRadius: Radius.large)
    }

    /// The first scheduled clean waits for a look. Later ones run by themselves.
    private var firstScheduled: some View {
        HStack(spacing: 12) {
            Image(systemName: "calendar.badge.clock").font(.system(size: 18)).foregroundStyle(Color.brand)
            VStack(alignment: .leading, spacing: 2) {
                Text("Your first scheduled clean is ready").font(.system(size: 13, weight: .semibold))
                Text("It would move these to the Trash: "
                    + caches.targets.filter { $0.caution == nil }.map(\.name).joined(separator: ", ")
                    + ". After this one, Boost does it by itself.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button("Turn Off") { caches.schedule = .off }.boostButton()
            Button("Looks Right") { caches.approveSchedule() }.boostProminentButton()
        }
        .padding(14)
        .boostSurface(cornerRadius: Radius.large)
    }
}

private struct OverviewRow: View {
    let section: DiskSection
    let bytes: UInt64?
    let state: String
    let action: () -> Void
    @StateObject private var hover = RowHover()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: section.symbol)
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(section.color)
                    .frame(width: 28, height: 28)
                    .background(section.color.opacity(0.15), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(section.title).font(.system(size: 13, weight: .medium))
                    Text(section.about).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 6)
                Text(bytes.map(fmtSize) ?? state)
                    .font(.system(size: 12, weight: bytes == nil ? .regular : .semibold, design: .rounded))
                    .monospacedDigit().foregroundStyle(bytes == nil ? .secondary : .primary)
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 6).padding(.vertical, 5)
            .background(Color.primary.opacity(hover.on ? 0.06 : 0),
                        in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.on = $0 }
    }
}

/// The whole disk on one line, so the map below has its context.
private struct DiskBar: View {
    let total: UInt64
    let free: UInt64
    let parts: [(DiskSection, UInt64)]

    var body: some View {
        let used = total > free ? total - free : 0
        let known = parts.reduce(0) { $0 + $1.1 }
        let other = used > known ? used - known : 0
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                let width = geo.size.width - CGFloat(parts.count + 1) * 2
                let unit = total == 0 ? 0 : width / CGFloat(max(total, known + free))
                HStack(spacing: 2) {
                    ForEach(parts, id: \.0) { part in
                        Rectangle().fill(part.0.color.gradient).frame(width: max(2, CGFloat(part.1) * unit))
                    }
                    Rectangle().fill(Color.primary.opacity(0.28)).frame(width: max(0, CGFloat(other) * unit))
                    Rectangle().fill(Color.primary.opacity(0.08))
                }
            }
            .frame(height: 12)
            .clipShape(Capsule())
            HStack(spacing: 14) {
                ForEach(parts, id: \.0) { legend($0.0.title, $0.0.color, $0.1) }
                legend("macOS and other", Color.primary.opacity(0.28), other)
                Spacer(minLength: 0)
            }
            .lineLimit(1).minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .combine)
    }

    private func legend(_ name: String, _ color: Color, _ bytes: UInt64) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(name).foregroundStyle(.secondary)
            Text(fmtDisk(bytes)).fontWeight(.medium).monospacedDigit()
        }
        .font(.system(size: 11))
    }
}

// MARK: - Space map

/// Your disk as a mosaic. Each block is a kind of thing, each tile in it a
/// real one, and every tile is as large as what it takes.
struct SpaceMapView: View {
    let groups: [(section: DiskSection, items: [SpaceItem], bytes: UInt64)]
    let open: (DiskSection) -> Void

    var body: some View {
        GeometryReader { geo in
            let blocks = SpaceMap.layout(groups.map { Self.weight($0.bytes, among: groups.map(\.bytes)) },
                                         in: CGRect(origin: .zero, size: geo.size))
            ZStack(alignment: .topLeading) {
                ForEach(Array(groups.enumerated()), id: \.element.section) { i, group in
                    let rect = blocks[i].insetBy(dx: 4, dy: 4)
                    if rect.width > 8, rect.height > 8 {
                        SpaceBlock(section: group.section, items: group.items, bytes: group.bytes,
                                   size: rect.size) { open(group.section) }
                            .frame(width: rect.width, height: rect.height)
                            .offset(x: rect.minX, y: rect.minY)
                    }
                }
            }
        }
        .padding(-4)
    }

    /// The blocks are sized by what they hold, but none smaller than a
    /// twelfth, so a small kind can still be read and clicked.
    static func weight(_ bytes: UInt64, among all: [UInt64]) -> Double {
        max(Double(bytes), Double(all.reduce(0, +)) / 12)
    }
}

private struct SpaceBlock: View {
    let section: DiskSection
    let items: [SpaceItem]
    let bytes: UInt64
    let size: CGSize
    let action: () -> Void
    @StateObject private var hover = RowHover()

    private let title: CGFloat = 26

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.medium, style: .continuous)
        let area = CGRect(x: 6, y: title, width: max(0, size.width - 12), height: max(0, size.height - title - 6))
        // As many tiles as there is room to read.
        let shown = SpaceMap.gather(items, keep: max(1, min(9, Int(area.width * area.height / 7000))))
        let tiles = SpaceMap.layout(shown.map { Double($0.bytes) }, in: area)

        Button(action: action) {
            ZStack(alignment: .topLeading) {
                shape.fill(section.color.opacity(hover.on ? 0.24 : 0.15))
                HStack(spacing: 6) {
                    Image(systemName: section.symbol).font(.system(size: 10, weight: .bold))
                        .foregroundStyle(section.color)
                    Text(section.title).font(.system(size: 12, weight: .semibold))
                    Spacer(minLength: 4)
                    if size.width > 165 {
                        Text(fmtSize(bytes)).font(.system(size: 12, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    }
                }
                .lineLimit(1)
                .padding(.horizontal, 10).frame(width: size.width, height: title)

                ForEach(Array(shown.enumerated()), id: \.element.id) { i, item in
                    let rect = tiles[i].insetBy(dx: 1.5, dy: 1.5)
                    if rect.width > 3, rect.height > 3 {
                        tile(item, rect.size, strength: 1 - Double(i) / Double(shown.count + 3))
                            .frame(width: rect.width, height: rect.height)
                            .offset(x: rect.minX, y: rect.minY)
                    }
                }
            }
            .overlay(shape.strokeBorder(section.color.opacity(hover.on ? 0.7 : 0.28), lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hover.on = $0 }
        .animation(.easeOut(duration: 0.14), value: hover.on)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(section.title), \(fmtSize(bytes))")
    }

    private func fits(_ size: CGSize) -> Bool { size.width > 62 && size.height > 26 }

    private func tile(_ item: SpaceItem, _ size: CGSize, strength: Double) -> some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(section.color.opacity(0.18 + 0.36 * strength))
            .overlay {
                // Too small to write in: an app can still show its icon.
                if section == .apps, item.id.hasPrefix("/"), !fits(size), min(size.width, size.height) > 18 {
                    Image(nsImage: AppIconCache.icon(forPath: item.id)).resizable()
                        .frame(width: 22, height: 22)
                }
            }
            .overlay(alignment: .topLeading) {
                if fits(size) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.name).font(.system(size: 11, weight: .semibold))
                            .lineLimit(size.height > 58 ? 2 : 1)
                        if size.height > 38 {
                            Text(fmtSize(item.bytes)).font(.system(size: 11, design: .rounded)).monospacedDigit()
                                .opacity(0.8).lineLimit(1)
                        }
                    }
                    .padding(6)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .help("\(item.name), \(fmtSize(item.bytes))")
    }
}
