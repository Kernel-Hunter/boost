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

    /// The same in the map, the bar and the list.
    var color: Color {
        switch self {
        case .overview:   return .secondary
        case .caches:     return .mint1
        case .projects:   return .violet1
        case .largeFiles: return .coral1
        case .aiModels:   return .amber1
        case .apps:       return .sky1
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
    @Published var addOn: String? { willSet { Arrival.opened = Date() } }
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
                SectionButton(title: addOn.title, symbol: addOn.locked ? "lock.fill" : addOn.symbol, color: addOn.locked ? .secondary : .brand,
                              selected: selection.addOn == addOn.id) { selection.addOn = addOn.id }
                    .help(addOn.help)
            }
        }
        .padding(4)
        .boostGlassCapsule()
        .padding(.top, 14)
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
                if !Look.simple {
                    Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(selected ? Color.paper : color)
                }
                Text(title).font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Color.paper : hover.on ? Color.primary : Color.secondary)
            }
            .fixedSize()
            .padding(.horizontal, AddOns.at(.disk).isEmpty ? 13 : 9).padding(.vertical, 6)
            .background(selected ? Color.ink : Color.primary.opacity(hover.on ? 0.08 : 0), in: Key(radius: 6))
            .contentShape(Key(radius: 6))
        }
        .buttonStyle(.plain)
        .onHover { hover.on = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Scanning

/// What every Scan button on Disk Space and in the menu bar does. They used to
/// measure only the page they were on, so the others kept old figures.
@MainActor
enum DiskSpaceScan {
    nonisolated static func parts(busy: Set<DiskSection>) -> [DiskSection] {
        DiskOverviewView.measured(filesAllowed: true).filter { !busy.contains($0) }
    }

    static func run() {
        let caches = DiskEngine.shared, projects = ProjectEngine.shared, files = LargeFileEngine.shared, models = ModelEngine.shared
        var busy: Set<DiskSection> = []
        if caches.cleaning { busy.insert(.caches) }
        if projects.trashing { busy.insert(.projects) }
        if files.trashing { busy.insert(.largeFiles) }
        if models.trashing { busy.insert(.aiModels) }
        if UninstallEngine.shared.trashing { busy.insert(.apps) }
        for part in parts(busy: busy) {
            switch part {
            case .overview:   break
            case .caches:     caches.scan(keepingTicks: true)
            case .projects:   projects.scan(keepingTicks: true)
            case .largeFiles: files.scan(keepingTicks: true)
            case .aiModels:   models.scan(keepingTicks: true)
            case .apps:       UninstallEngine.shared.load()
            }
        }
    }
}

// MARK: - Overview

struct DiskOverviewView: View {
    @ObservedObject private var drive = DiskSpaceWatch.shared
    @ObservedObject private var choice = DiskChoice.shared
    @ObservedObject private var caches = DiskEngine.shared
    @ObservedObject private var projects = ProjectEngine.shared
    @ObservedObject private var files = LargeFileEngine.shared
    @ObservedObject private var models = ModelEngine.shared
    @ObservedObject private var apps = UninstallEngine.shared
    @ObservedObject private var history = CleanHistory.shared
    /// Large files are read only once you ask: macOS may put up a permission
    /// prompt for Downloads and Documents. After that, on opening.
    @AppStorage(LargeFileEngine.askedKey) private var scanAll = false

    /// What is measured on opening the overview.
    nonisolated static func measured(filesAllowed: Bool) -> [DiskSection] {
        DiskSection.allCases.filter { $0 != .overview && ($0 != .largeFiles || filesAllowed) }
    }

    /// Whether to say that large files are missing from the picture.
    nonisolated static func offersFiles(measured: Bool, scanning: Bool) -> Bool { !measured && !scanning }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                header
                if caches.scheduledCleanWaiting { firstScheduled }
                if Self.offersFiles(measured: files.hasScanned, scanning: files.scanning) { offerFiles }
                DiskChoiceCard()
                if Look.simple {
                    startHere
                } else {
                    map
                    HStack(alignment: .top, spacing: 12) {
                        startHere.frame(maxHeight: .infinity, alignment: .top)
                        removed.frame(maxHeight: .infinity, alignment: .top)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(18)
        }
        .confirmationDialog(caches.safeBytes > 0 ? "Clean \(fmtSize(caches.safeBytes)) of safe caches?" : "The safe caches are in use",
                            isPresented: $caches.confirmingSafe) {
            Button("Delete and Free the Space") { caches.cleanSafe(toTrash: false) }
            Button("Move to Trash") { caches.cleanSafe(toTrash: true) }
            if caches.safeInUse >= 10_000_000 {
                Button("Move \(fmtSize(caches.safeBytes + caches.safeInUse)) to Trash, Tools in Use Too") { caches.cleanSafe(toTrash: true, inUse: true) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(DiskEngine.list(caches.safeRows)
                + "\n\nEverything here is fetched or built again when needed. Your browser and apps can stay open."
                + (caches.safeInUse >= 10_000_000 ? " What a program runs from right now stays, unless you choose \"Tools in Use Too\". That program may then need a restart." : ""))
        }
        .onAppear(perform: start)
    }

    private func start() {
        choice.watch()
        for section in Self.measured(filesAllowed: scanAll) {
            switch section {
            case .overview:   break
            case .caches:     if caches.lastScan == nil { caches.scan() }
            case .projects:   if projects.lastScan == nil { projects.scan() }
            case .largeFiles: if files.lastScan == nil { files.scan() }
            case .aiModels:   if models.lastScan == nil { models.scan() }
            case .apps:       if apps.apps.isEmpty { apps.load() }
            }
        }
    }


    private var scanning: Bool {
        caches.scanning || projects.scanning || files.scanning || models.scanning || apps.loading
    }

    // MARK: Figures

    private func items(_ section: DiskSection) -> [SpaceItem] {
        switch section {
        case .overview:   return []
        case .caches:     return caches.targets.filter { !$0.isEmpty }.map { SpaceItem(id: $0.id, name: $0.name, bytes: $0.bytes) }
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
        let disk = choice.room(with: drive.space ?? DiskRoom())
        let safe = caches.safeBytes, held = caches.safeHeld
        let groups = groups
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Disk Space").font(.boostDisplay).kerning(-0.6)
                    Text(scanning ? "Measuring what fills it…" : Look.simple && safe > 0 ? "\(fmtSize(safe)) is safe to clean." : "What fills your disk, and what can go.")
                        .font(.system(size: 13)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button { DiskSpaceScan.run() } label: {
                    HStack(spacing: 6) {
                        if scanning { ProgressView().controlSize(.mini) } else { Image(systemName: "arrow.clockwise") }
                        Text(scanAll ? "Scan Again" : "Scan Everything")
                    }
                }
                .boostButton().controlSize(.large)
                .disabled(scanning)
                .help("Measures everything again, large files too. macOS may ask to allow your folders.")
                Button { caches.confirmingSafe = true } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "sparkles")
                        Text(caches.cleaning ? "Cleaning…" : "Clean Safe Items")
                    }
                }
                .boostProminentButton().controlSize(.large)
                .disabled((safe == 0 && caches.safeInUse == 0) || caches.scanning || caches.cleaning)
            }
            .padding(.horizontal, 4).padding(.bottom, 2)

            if Look.simple { simpleRoom(disk) } else {
            HStack(spacing: 12) {
                StatCard(style: .ink, symbol: "internaldrive", title: "Used", value: fmtDisk(disk.used), about: "of \(fmtDisk(disk.total))" + (disk.clears ? ", \(fmtDisk(disk.free)) free" : ""),
                         detail: disk.note ?? "\(fmtDisk(disk.free)) free") {
                    DotGrid(share: disk.share, color: .paper)
                }
                .help(disk.explained)
                .boostArrive(0)
                StatCard(style: .accent, symbol: "sparkles", title: "Safe to clean", value: caches.scanning && safe + held == 0 ? "…" : fmtSize(safe + held),
                         about: held > 0 ? "\(fmtSize(safe)) now" : nil,
                         detail: held > 0 ? "\(fmtSize(held)) in use" : "Comes back when needed") { EmptyView() }.boostArrive(1)
                StatCard(symbol: groups.first?.section.symbol ?? "square.grid.2x2", title: "Largest", value: scanning ? "…" : groups.first.map { fmtDisk($0.bytes) } ?? "None",
                         detail: scanning ? "Measuring" : groups.first?.section.title ?? "Nothing found") { EmptyView() }.boostArrive(2)
                StatCard(symbol: "trash", title: "Removed so far", value: history.log.total == 0 ? "None" : fmtSize(history.log.total),
                         detail: "With \(Edition.name)") { EmptyView() }.boostArrive(3)
            }

            DiskBar(total: disk.total, free: disk.free, parts: groups.map { ($0.section, $0.bytes) })
                .padding(16)
                .boostSurface(cornerRadius: Radius.large).boostArrive(4)
            }
        }
    }

    /// Used and free, on one line. What it is made of is in the list below.
    private func simpleRoom(_ disk: DiskRoom) -> some View {
        SimpleFigure(value: fmtDisk(disk.used), about: "used of \(fmtDisk(disk.total)), \(fmtDisk(disk.free)) free", share: disk.share, color: .brand)
            .help(disk.explained)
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
            if !Look.simple { Text("Where to look").font(.system(size: 13, weight: .semibold)).padding(.bottom, 4) }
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
            return (section == .largeFiles ? files.scanning : models.scanning) ? "Measuring…" : "Not measured"
        default:
            return scanning ? "Measuring…" : "Nothing found"
        }
    }

    private var removed: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Removed with \(Edition.name)").font(.system(size: 13, weight: .semibold))
                Spacer()
                if history.log.total > 0 {
                    Text(fmtSize(history.log.total))
                        .font(.system(size: 13, weight: .semibold)).monospacedDigit()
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
                            Text(Self.when(entry))
                                .font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 6)
                        Text(fmtSize(entry.bytes)).font(.system(size: 12)).monospacedDigit()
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

    private static func when(_ entry: CleanLog.Entry) -> String {
        var text: String = entry.date.formatted(.relative(presentation: .named))
        if entry.trashed { text += ", moved to the Trash" }
        if entry.scheduled { text += ", scheduled" }
        return text
    }

    private var offerFiles: some View {
        HStack(spacing: 12) {
            Image(systemName: DiskSection.largeFiles.symbol).font(.system(size: 14, weight: .semibold))
                .foregroundStyle(DiskSection.largeFiles.color)
                .frame(width: 32, height: 32)
                .background(DiskSection.largeFiles.color.opacity(0.15), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("Large files are not measured yet").font(.system(size: 13, weight: .semibold))
                Text("They are in your own folders, so macOS may ask you to allow Boost to look.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button("Scan Everything") { DiskSpaceScan.run() }.boostButton()
        }
        .padding(12)
        .boostSurface(cornerRadius: Radius.large)
    }

    /// The first scheduled clean waits for a look. Later ones run by themselves.
    private var firstScheduled: some View {
        HStack(spacing: 12) {
            Image(systemName: "calendar.badge.clock").font(.system(size: 18)).foregroundStyle(Color.brand)
            VStack(alignment: .leading, spacing: 2) {
                Text("Look at your scheduled clean once").font(.system(size: 13, weight: .semibold))
                Text("It would move these to the Trash: "
                    + caches.safeTargets.map(\.name).joined(separator: ", ")
                    + ". After that, Boost does it by itself.")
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
                    if !Look.simple { Text(section.about).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 6)
                Text(bytes.map(fmtSize) ?? state)
                    .font(.system(size: 12, weight: bytes == nil ? .regular : .semibold))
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
                        Rectangle().fill(part.0.color).frame(width: max(2, CGFloat(part.1) * unit))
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
                legend("Free", Color.primary.opacity(0.12), free)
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
                shape.fill(section.color.opacity(hover.on ? 0.2 : 0.1)).background(Color.paper.opacity(0.6), in: shape)
                HStack(spacing: 6) {
                    Image(systemName: section.symbol).font(.system(size: 10, weight: .bold))
                        .foregroundStyle(section.color)
                    if size.width > 92 { Text(section.title).font(.system(size: 12, weight: .semibold)) }
                    Spacer(minLength: 4)
                    if size.width > 165 {
                        Text(fmtSize(bytes)).font(.system(size: 12, weight: .semibold))
                            .monospacedDigit()
                    }
                }
                .lineLimit(1)
                .padding(.horizontal, 10).frame(width: size.width, height: title)

                ForEach(Array(shown.enumerated()), id: \.element.id) { i, item in
                    let rect = tiles[i].insetBy(dx: 1.5, dy: 1.5)
                    if rect.width > 3, rect.height > 3 {
                        tile(item, rect.size, first: i == 0, strength: 1 - Double(i) / Double(shown.count + 3))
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

    private func tile(_ item: SpaceItem, _ size: CGSize, first: Bool, strength: Double) -> some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(section.color.opacity(first ? 0.95 : 0.16 + 0.3 * strength))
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
                            Text(fmtSize(item.bytes)).font(.system(size: 11)).monospacedDigit()
                                .opacity(0.8).lineLimit(1)
                        }
                    }
                    .foregroundStyle(first ? Color.black : Color.primary)
                    .padding(7)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .help("\(item.name), \(fmtSize(item.bytes))")
    }
}
