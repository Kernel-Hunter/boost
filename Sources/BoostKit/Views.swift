import SwiftUI
import AppKit

// MARK: - Brand

extension Color {
    /// Boost's own accent, not the generic system blue every other utility
    /// defaults to. A controlled teal — reads as performance/clarity rather
    /// than borrowing whatever the OS's accent color happens to be, so the
    /// app has a visual identity of its own regardless of what someone set
    /// in System Settings. Used for anything that should read as "this is
    /// Boost speaking": primary actions, the gauge, the sparkline, the
    /// sidebar's selected state.
    public static let brand = Color(red: 0.10, green: 0.78, blue: 0.64)
}

// MARK: - Icons

/// Main-actor confined rather than `nonisolated(unsafe)`: it is a plain mutable
/// dictionary with no locking, and every caller is a view, which is already on
/// the main actor. Stating that is free and lets the compiler hold us to it.
@MainActor
enum IconCache {
    private static var store: [String: NSImage] = [:]
    /// App icons carry a megabyte of artwork at 1024 pixels. Rows show 28 points.
    private static func small(_ image: NSImage) -> NSImage {
        let side = 64
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0) else { return image }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()
        let out = NSImage(size: NSSize(width: side / 2, height: side / 2))
        out.addRepresentation(rep)
        return out
    }

    static func icon(for item: Item) -> NSImage? {
        let key = item.bundlePath ?? item.id
        if let hit = store[key] { return hit }
        var image: NSImage?
        if let pid = item.runningAppPID, let app = NSRunningApplication(processIdentifier: pid) {
            image = app.icon
        }
        if image == nil, let path = item.bundlePath, FileManager.default.fileExists(atPath: path) {
            image = NSWorkspace.shared.icon(forFile: path)
        }
        if let image { store[key] = small(image) }
        return store[key]
    }
}

// MARK: - Root

public enum Tab: String, CaseIterable, Identifiable {
    case memory, strays, disk
    public var id: String { rawValue }

    var title: String {
        switch self {
        case .memory:    return "Memory"
        case .strays:    return "Stray Processes"
        case .disk:      return "Disk Space"
        }
    }

    var symbol: String {
        switch self {
        case .memory:    return "memorychip"
        case .strays:    return "moon.zzz"
        case .disk:      return "internaldrive"
        }
    }

    var help: String {
        switch self {
        case .memory:    return "Running apps and memory"
        case .strays:    return "Developer processes left running after their terminal or app closed"
        case .disk:      return "What fills your disk, and what can go"
        }
    }
}

/// Which tab is showing, remembered across launches — reopening the app on
/// the tab you left it on is the behaviour people expect and notice when it
/// is missing.
///
/// A tiny ObservableObject rather than @State because @State is macro-backed
/// in this SDK and SwiftUIMacros ships with Xcode, not with Command Line
/// Tools — see CONTRIBUTING. Same reason as RowHover below.
@MainActor
final class TabSelection: ObservableObject {
    static let shared = TabSelection()
    @Published var tab: Tab {
        didSet {
            UserDefaults.standard.set(tab.rawValue, forKey: "selectedTab")
            addOn = nil
        }
    }
    /// The add-on on screen instead of a tab, when there is one.
    @Published var addOn: String?
    init() {
        let saved = UserDefaults.standard.string(forKey: "selectedTab") ?? ""
        tab = Tab(rawValue: saved) ?? (saved.isEmpty ? .memory : .disk)   // tabs that moved into Disk Space
    }
}

public struct ContentView: View {
    @ObservedObject private var engine = Engine.shared
    @ObservedObject private var disk = DiskEngine.shared
    @ObservedObject private var tabs = TabSelection.shared
    @Environment(\.openWindow) private var openWindow
    @StateObject private var firstRun = FirstRun()

    public init() {}

    public var body: some View {
        HStack(spacing: 0) {
            Sidebar(tabs: tabs, engine: engine)
            Divider().opacity(0.5)
            Group {
                if let addOn = AddOns.at(.sidebar).first(where: { $0.id == tabs.addOn }) {
                    addOn.content()
                } else {
                    switch tabs.tab {
                    case .memory: memoryTab
                    case .disk:   DiskSpaceView()
                    case .strays: StrayView(engine: StrayEngine.shared)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 960, minHeight: 600)
        .onAppear { AppWindows.openMainWindow = { openWindow(id: AppWindows.mainID) } }
        // A flat system background is what made this read as "yet another
        // SwiftUI utility" regardless of what sat on top of it. A wash with a
        // hint of the brand colour gives the window a source of light, which
        // is also what lets the glass above it have something to refract.
        .boostBackdrop(center: UnitPoint(x: 0.28, y: 0.05), strength: 0.10)
        .overlay(alignment: .bottom) {
            if let report = disk.report, tabs.tab == .disk {
                Toast(text: report).padding(.bottom, 76)
            }
        }
        .animation(.spring(duration: 0.3, bounce: 0), value: disk.report)
    }

    private var memoryTab: some View {
        VStack(spacing: 0) {
            MemoryHeader(engine: engine)
            HStack(alignment: .top, spacing: 12) {
                DiagnosisCard(engine: engine).frame(maxHeight: .infinity)
                HistoryCard(history: engine.longHistory).frame(maxHeight: .infinity)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 18).padding(.bottom, 4)
            FilterBar(engine: engine)
            if engine.needsAccessibility { AccessibilityBanner(engine: engine) }
            if !firstRun.dismissed { FirstRunCard(firstRun: firstRun) }
            processList
        }
        .overlay(alignment: .bottom) {
            if let report = engine.lastReport { Toast(text: report).padding(.bottom, 76) }
        }
        .animation(.spring(duration: 0.35, bounce: 0), value: engine.lastReport)
        .animation(.spring(duration: 0.3, bounce: 0), value: engine.pausedItems.count)
        .confirmationDialog("Force quit without saving?", isPresented: $engine.confirmForce) {
            Button("Force Quit", role: .destructive) { engine.quitSelected(force: true) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("These apps will be killed immediately. Anything unsaved is lost.")
        }
    }

    private var processList: some View {
        // Worked out once here. Each row used to look for the largest itself,
        // walking the whole list once per row on every refresh.
        let largest = engine.visibleItems.map(\.rssBytes).max() ?? 0
        return List {
            ForEach(Category.allCases) { category in
                let rows = engine.items(in: category)
                if !rows.isEmpty {
                    SectionHeader(engine: engine, category: category, items: rows)
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    if engine.isExpanded(category) {
                        ForEach(rows) { item in
                            ItemRow(engine: engine, item: item, largest: largest,
                                    selected: engine.isSelected(item), kept: engine.isKept(item),
                                    sleeps: AutoPause.shared.isListed(item), growth: engine.growthOf(item))
                                .equatable()
                                .listRowInsets(EdgeInsets())
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                        }
                    }
                }
            }
            if engine.visibleItems.isEmpty {
                emptyState.listRowSeparator(.hidden).listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 1)
        .boostBottomBar { FooterBar(engine: engine) }
    }

    /// An empty list here nearly always means a filter is on, not that nothing
    /// is running — so it says which, and offers the way out.
    @ViewBuilder private var emptyState: some View {
        if !engine.search.isEmpty {
            EmptyStateView(symbol: "magnifyingglass", title: "No matches for “\(engine.search)”") {
                Button("Clear the filter") { engine.search = "" }
                    .boostButton().controlSize(.small)
            }
            .padding(.vertical, 50)
        } else if !engine.showSystem {
            EmptyStateView(
                symbol: "checkmark.circle", title: "Nothing of yours is running.",
                detail: "macOS's own processes are hidden. Choose Show system processes in the sort menu to see them.")
                .padding(.vertical, 50)
        } else {
            EmptyStateView(symbol: "checkmark.circle", title: "Nothing running to show.")
                .padding(.vertical, 50)
        }
    }
}

// MARK: - Sidebar

/// A real sidebar rather than a thin top strip: this is the one navigation
/// decision that most changes how the app reads at a glance — a sidebar
/// reads as a considered app with a place for things to grow, the way
/// Mail, Notes, and most of the utilities in Boost's own category (iStat
/// Menus, DaisyDisk) are laid out. It carries a persistent, always-visible
/// pressure readout at its foot, so the number that matters most is never
/// lost just because you switched to the Disk tab.
struct Sidebar: View {
    @ObservedObject var tabs: TabSelection
    @ObservedObject var engine: Engine

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color.brand)
                Text(Edition.name)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
            }
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .padding(.bottom, 24)

            BoostGlassContainer(spacing: 6) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Tab.allCases) { t in
                        SidebarItem(title: t.title, symbol: t.symbol, help: t.help,
                                    selected: tabs.addOn == nil && tabs.tab == t) { tabs.tab = t }
                    }
                    if !AddOns.at(.sidebar).isEmpty {
                        Text("Pro").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                            .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 2)
                        ForEach(AddOns.at(.sidebar)) { a in
                            SidebarItem(title: a.title, symbol: a.symbol, help: a.help,
                                        selected: tabs.addOn == a.id) { tabs.addOn = a.id }
                        }
                    }
                }
            }

            Spacer(minLength: 0)

            memoryCard
        }
        .frame(width: 176)
        .frame(maxHeight: .infinity)
        .background(.bar)
        .boostAnimation(.spring(response: 0.3, dampingFraction: 1.0), value: tabs.addOn ?? tabs.tab.rawValue)
    }

    /// The pressure readout that stays put whichever tab is open.
    private var memoryCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("Memory").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(engine.mem.pressure * 100))%")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
            Capsule().fill(Color.primary.opacity(0.1)).frame(height: 5)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Capsule().fill(engine.mem.level.color.gradient)
                            .frame(width: geo.size.width * min(1, max(0, engine.mem.pressure)))
                    }
                }
                .frame(height: 5)
        }
        .padding(12)
        .boostGlass(cornerRadius: Radius.medium)
        .padding(.horizontal, 10)
        .padding(.bottom, 12)
        .boostAnimation(.spring(response: 0.4, dampingFraction: 1.0), value: Int(engine.mem.pressure * 100))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Memory in use")
        .accessibilityValue("\(Int(engine.mem.pressure * 100)) percent")
    }
}

private struct SidebarItem: View {
    let title: String
    let symbol: String
    let help: String
    let selected: Bool
    let action: () -> Void
    @StateObject private var hover = RowHover()
    @Environment(\.controlActiveState) private var activeState

    /// Glass tints desaturate in a window that is not frontmost, and white text
    /// on that grey is unreadable, so the label follows the window's state.
    private var selectedText: Color {
        if #available(macOS 26, *), activeState == .inactive { return .primary }
        return .white
    }

    var body: some View {
        Button(action: action) {
            pill(label)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
        .onHover { hover.on = $0 }
        .help(help)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private var label: some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 18)
            Text(title).font(.system(size: 12.5, weight: .medium))
            Spacer(minLength: 0)
        }
        .foregroundStyle(selected ? selectedText : hover.on ? Color.primary : Color.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .contentShape(Rectangle())
    }

    /// Selected: a brand-tinted glass pill on macOS 26 (the glass is the label's
    /// own surface, so the text sits above it), the solid brand fill before
    /// that. Hovered: a faint fill, so the rest feel clickable.
    @ViewBuilder private func pill<Label: View>(_ label: Label) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
        if selected {
            if #available(macOS 26, *), !RenderMode.offscreen {
                label.boostGlass(cornerRadius: Radius.small, tint: Color.brandStrong, interactive: true)
            } else {
                label.background(shape.fill(Color.brandStrong.gradient))
            }
        } else {
            label.background(shape.fill(Color.primary.opacity(hover.on ? 0.06 : 0)))
        }
    }
}

// MARK: - Header

struct MemoryHeader: View {
    @ObservedObject var engine: Engine
    @StateObject private var info = Flag()

    private var statusColor: Color { engine.mem.level.color }

    var body: some View {
        HStack(alignment: .center, spacing: 26) {
            ZStack {
                RadialGauge(progress: engine.mem.pressure, tint: statusColor)
                    .frame(width: 78, height: 78)
                VStack(spacing: 0) {
                    // Never rolls: each roll leaves hundreds of glyph pictures in memory
                    // that macOS does not let go, and this changes all day.
                    Text("\(Int(engine.mem.pressure * 100))")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("%")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .boostAnimation(.spring(response: 0.5, dampingFraction: 1.0), value: Int(engine.mem.pressure * 100))
            .accessibilityElement()
            .accessibilityLabel("Memory in use")
            .accessibilityValue("\(Int(engine.mem.pressure * 100)) percent")

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(fmtBytes(engine.mem.used))
                        .font(.boostDisplay)
                        .monospacedDigit()
                        .kerning(-0.6)
                        .contentTransition(.numericText())
                    Text("of \(fmtBytes(engine.mem.total))")
                        .font(.system(size: 14)).foregroundStyle(.secondary)
                }
                // Rolls when Free Memory finishes, which is worth watching. Rolling on
                // every reading kept the processor busy for a digit nobody follows.
                .boostAnimation(.spring(response: 0.4, dampingFraction: 1.0), value: engine.lastReport)

                HStack(spacing: 14) {
                    Label(engine.mem.statusText, systemImage: "circle.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(statusColor)
                        .labelStyle(DotLabel())
                    Text(engine.mem.swapUsed == 0
                         ? "no swap"
                         : "\(fmtBytes(engine.mem.swapUsed)) swap")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .monospacedDigit()

                if engine.history.count >= 2, let trend = engine.history.trend() {
                    Text(trend)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)

            VStack(alignment: .trailing, spacing: 10) {
                // A solid prominent button, not a glass one: it sits on a glass
                // card, and glass does not go on glass.
                Button {
                    engine.freeMemory()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "memorychip.fill")
                            .boostPulse(active: engine.busy != nil)
                        Text(engine.busy ?? "Free Memory").fontWeight(.semibold)
                    }
                    .frame(minWidth: 168)
                    .padding(.vertical, 7)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.brandStrong)
                .controlSize(.large)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(engine.busy != nil)
                .accessibilityLabel("Free memory without closing anything")
                .help("Reclaims idle memory without closing apps or asking for a password. "
                    + "Stops on its own if your Mac starts paging to disk.")

                HStack(spacing: 6) {
                    // Only true while the opt-in purge is off: that is the one
                    // thing Free Memory does that asks for a password.
                    if engine.purgeOnBoost {
                        Label("Also purges disk cache (asks for your password)", systemImage: "exclamationmark.circle.fill")
                            .foregroundStyle(.orange)
                    } else {
                        Label("No app closing, no admin password", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                    Button {
                        info.on.toggle()
                    } label: {
                        Image(systemName: "questionmark.circle")
                    }
                    .buttonStyle(QuietButtonStyle())
                    .help("How Free Memory works")
                    .popover(isPresented: $info.on, arrowEdge: .bottom) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("How Free Memory actually works").font(.system(size: 12, weight: .semibold))
                            Text("It briefly asks macOS for memory so the system releases idle pages, then gives that request back. Apps stay open, swap is watched, and it stops before paging becomes the cost.")
                                .font(.system(size: 11)).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(14).frame(width: 280)
                    }
                }
                .font(.system(size: 10, weight: .medium))
            }
        }
        .padding(.horizontal, 22).padding(.top, 16)
        .padding(.bottom, 4)
        .safeAreaInset(edge: .bottom, spacing: 8) {
            MemoryBar(mem: engine.mem)
                .padding(.horizontal, 22).padding(.bottom, 14)
        }
        .boostHeaderCard()
    }
}

/// A ring for the headline figure. Round caps and a gradient stroke keep it
/// from looking like a stock progress indicator, and a soft light in the
/// pressure colour says how it is going before the number is read. The light is
/// a gradient: a blurred shadow had to be drawn again for every frame.
struct RadialGauge: View {
    let progress: Double   // 0...1
    let tint: Color
    var lineWidth: CGFloat = 9

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.08), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(progress, 1)))
                .stroke(tint.gradient, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .background {
            GeometryReader { geo in
                Circle().fill(RadialGradient(colors: [tint.opacity(0.22), .clear], center: .center,
                                             startRadius: geo.size.width * 0.28, endRadius: geo.size.width * 0.66))
                    .scaleEffect(1.32)
            }
        }
        .padding(lineWidth / 2)
    }
}

struct DotLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.font(.system(size: 7))
            configuration.title
        }
    }
}

// MARK: - Filter bar

struct FilterBar: View {
    @ObservedObject var engine: Engine

    var body: some View {
        BoostGlassContainer(spacing: 10) {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.tertiary).font(.system(size: 12))
                    TextField("Filter", text: $engine.search)
                        .textFieldStyle(.plain)
                        .frame(width: 170)
                    if !engine.search.isEmpty {
                        Button { engine.search = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear the filter")
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
                .boostGlassCapsule()

                Spacer()

                if !engine.pausedItems.isEmpty {
                    Label("\(engine.pausedItems.count) paused", systemImage: "pause.circle.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 11).padding(.vertical, 6)
                        .boostGlassCapsule(tint: Color.orange.opacity(0.3))
                }

                if engine.autoQuitOnClose && !engine.needsAccessibility {
                    Label("Close = quit", systemImage: "xmark.circle.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.blue)
                        .padding(.horizontal, 11).padding(.vertical, 6)
                        .boostGlassCapsule(tint: Color.blue.opacity(0.3))
                        .help("Apps quit when you close their last window")
                }

                SortControl(engine: engine)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 8)
    }
}

/// Name / Memory / CPU, with a direction flip. There was no way to change
/// how the list was ordered before this — buildItems() fixed it at
/// size-descending and nothing in the UI could ask for anything else.
struct SortControl: View {
    @ObservedObject var engine: Engine

    var body: some View {
        HStack(spacing: 2) {
            Menu {
                ForEach(SortOption.allCases) { option in
                    Button {
                        engine.sortOption = option
                    } label: {
                        if engine.sortOption == option { Label(option.title, systemImage: "checkmark") }
                        else { Text(option.title) }
                    }
                }
                Divider()
                Toggle("Show system processes", isOn: $engine.showSystem)
                    .help("macOS internals. Protected ones can be seen but never closed or paused.")
            } label: {
                Label(engine.sortOption.title, systemImage: engine.sortOption.symbol)
                    .font(.caption)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Sort the list, or show macOS's own processes")

            Button {
                engine.sortAscending.toggle()
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 10, weight: .semibold))
                    .rotationEffect(.degrees(engine.sortAscending ? 0 : 180))
            }
            .buttonStyle(QuietButtonStyle())
            .boostAnimation(.spring(response: 0.3, dampingFraction: 1.0), value: engine.sortAscending)
            .help(engine.sortAscending ? "Ascending — click for descending" : "Descending — click for ascending")
            .accessibilityLabel(engine.sortAscending ? "Ascending" : "Descending")
        }
        .padding(.horizontal, 10).padding(.vertical, 4)
        .boostGlassCapsule()
    }
}

// MARK: - Section header

struct SectionHeader: View {
    @ObservedObject var engine: Engine
    let category: Category
    let items: [Item]

    private var actionable: [Item] { items.filter { !$0.isProtected && !engine.isKept($0) } }
    private var allOn: Bool { !actionable.isEmpty && actionable.allSatisfy { engine.isSelected($0) } }
    private var totalBytes: UInt64 { items.reduce(0) { $0 + $1.rssBytes } }

    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(
                get: { allOn },
                set: { engine.setSelection($0, for: category) }
            ))
            .labelsHidden().toggleStyle(.checkbox)
            .disabled(actionable.isEmpty)

            Button { engine.toggleExpanded(category) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(engine.isExpanded(category) ? 90 : 0))

                    Image(systemName: category.symbol)
                        .font(.system(size: 12)).foregroundStyle(.secondary).frame(width: 18)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(category.title).font(.system(size: 13, weight: .semibold))
                        Text(category.blurb).font(.system(size: 11)).foregroundStyle(.secondary)
                    }

                    Spacer()

                    Text("\(items.count) · \(fmtBytes(totalBytes))")
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .boostAnimation(.spring(duration: 0.28, bounce: 0), value: engine.isExpanded(category))
        .padding(.horizontal, 36)
        .padding(.top, 10).padding(.bottom, 3)
    }
}

// MARK: - Row

/// Scoped to a single row so hovering repaints that row alone.
final class RowHover: ObservableObject { @Published var on = false }

/// Takes plain values and is compared by them, so a refresh redraws only the
/// rows whose figures changed.
struct ItemRow: View, Equatable {
    let engine: Engine
    let item: Item
    let largest: UInt64
    let selected: Bool
    let kept: Bool
    let sleeps: Bool
    let growth: UInt64?
    @StateObject private var hover = RowHover()

    private var locked: Bool { item.isProtected }

    nonisolated static func == (a: ItemRow, b: ItemRow) -> Bool {
        // The buttons act on these processes, so a replaced one must redraw.
        a.item.id == b.item.id && a.item.pids == b.item.pids
            && a.item.runningAppPID == b.item.runningAppPID && a.item.name == b.item.name
            && fmtBytes(a.item.rssBytes) == fmtBytes(b.item.rssBytes)
            && Int(a.item.cpu) == Int(b.item.cpu) && a.item.isPaused == b.item.isPaused
            && a.largest == b.largest && a.selected == b.selected && a.kept == b.kept
            && a.sleeps == b.sleeps && a.growth == b.growth
    }

    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(
                get: { selected },
                set: { _ in engine.toggle(item) }
            ))
            .labelsHidden().toggleStyle(.checkbox)
            .disabled(locked || kept)
            .accessibilityLabel("Select \(item.name)")

            iconView

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                    if item.isPaused { Tag("Paused", .orange) }
                    if sleeps {
                        Tag("Sleeps", .teal)
                            .help("Boost pauses this after \(AutoPause.shared.idleMinutes) minutes in the "
                                + "background, and wakes it when you switch to it.")
                    }
                    if locked { Tag("Protected", .secondary) }
                    else if kept { Tag("Kept", .blue) }
                    // Big is not a problem — a browser is supposed to be big.
                    // A floor that keeps rising is, and it is invisible in a
                    // single reading.
                    if let grown = growth {
                        Tag("+\(fmtBytes(grown))", .purple)
                            .help("Its lowest memory use has risen by \(fmtBytes(grown)) "
                                + "since Boost started watching — it is not giving back "
                                + "what it takes.")
                    }
                }
                if item.processCount > 1 {
                    Text("\(item.processCount) processes")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 8)

            if hover.on { rowActions.transition(.opacity) }

            // Below 10% an integer reads as "0%" for almost everything, so
            // fmtCPU says "<1%" instead.
            Text(item.cpu < 1 ? "" : "\(fmtCPU(item.cpu)) CPU")
                .font(.system(size: 11)).monospacedDigit()
                .foregroundStyle(item.cpu > 80 ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                .frame(width: 72, alignment: .trailing)

            memoryMeter

            Text(item.rssKnown ? fmtBytes(item.rssBytes) : "-")
                .font(.system(size: 13, weight: .medium, design: .rounded)).monospacedDigit()
                .foregroundStyle(item.rssKnown ? .primary : .tertiary)
                .help(item.rssKnown ? "" : "Owned by root, so macOS will not report its memory to us")
                .frame(width: 74, alignment: .trailing)
        }
        .padding(.horizontal, 14).padding(.vertical, 7)
        .opacity(item.isPaused ? 0.62 : 1)
        .background(Color.primary.opacity(hover.on ? 0.07 : 0),
                    in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
        .padding(.horizontal, 22).padding(.vertical, 1)
        .contentShape(Rectangle())
        .onHover { hover.on = $0 }
        .contextMenu {
            Button(kept ? "Stop protecting" : "Never close this") { engine.toggleKeep(item) }
                .disabled(locked)
            Divider()
            Button(item.isPaused ? "Resume" : "Pause") {
                item.isPaused ? engine.resume(item) : engine.pause(item)
            }.disabled(locked)
            Button("Close") { engine.quit(item) }.disabled(locked)
            Divider()
            Button(sleeps ? "Stop auto-pausing" : "Auto-pause when idle") {
                AutoPause.shared.toggle(item)
            }.disabled(locked)
            if let path = item.bundlePath {
                Divider()
                Button("Reveal in Finder") {
                    NSWorkspace.shared.selectFile(path, inFileViewerRootedAtPath: "")
                }
            }
        }
    }

    @ViewBuilder private var iconView: some View {
        if let icon = IconCache.icon(for: item) {
            Image(nsImage: icon).resizable().frame(width: 28, height: 28)
        } else {
            // No real app icon to show — a category symbol on its own reads
            // as an empty slot next to rows that have real icons. A soft
            // rounded container gives it the same visual weight instead.
            Image(systemName: item.category.symbol)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
        }
    }

    private var rowActions: some View {
        BoostGlassContainer(spacing: 4) {
            HStack(spacing: 4) {
                Button {
                    item.isPaused ? engine.resume(item) : engine.pause(item)
                    engine.refresh()
                } label: {
                    Image(systemName: item.isPaused ? "play.fill" : "pause.fill").font(.system(size: 10))
                        .boostIconButtonLabel()
                }
                .buttonStyle(.plain).disabled(locked)
                .help(item.isPaused ? "Resume" : "Pause: freezes it at zero CPU and keeps its state")
                .accessibilityLabel(item.isPaused ? "Resume \(item.name)" : "Pause \(item.name)")

                Button { engine.quit(item); engine.refresh() } label: {
                    Image(systemName: "xmark").font(.system(size: 10))
                        .boostIconButtonLabel()
                }
                .buttonStyle(.plain).disabled(locked)
                .help("Close")
                .accessibilityLabel("Close \(item.name)")

                Button { engine.toggleKeep(item) } label: {
                    Image(systemName: kept ? "pin.fill" : "pin").font(.system(size: 10))
                        .boostIconButtonLabel()
                }
                .buttonStyle(.plain).disabled(locked)
                .help(kept ? "Stop protecting" : "Never close this")
                .accessibilityLabel(kept ? "Stop protecting \(item.name)" : "Never close \(item.name)")
            }
        }
        .foregroundStyle(.secondary)
    }

    /// Memory against the largest in the list, so the bars compare rows.
    private var memoryMeter: some View {
        let share = largest == 0 ? 0 : Double(item.rssBytes) / Double(largest)
        return Capsule().fill(Color.primary.opacity(0.07))
            .frame(width: 96, height: 5)
            .overlay(alignment: .leading) {
                Capsule().fill(Color.brand.gradient)
                    .frame(width: item.rssBytes == 0 ? 0 : max(5, 96 * share), height: 5)
            }
            .accessibilityHidden(true)
    }
}

// MARK: - Footer

struct FooterBar: View {
    @ObservedObject var engine: Engine

    var body: some View {
        FloatingBar {
            InfoPill {
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(engine.selectedItems.count) selected · \(fmtBytes(engine.selectedBytes))")
                        .font(.system(size: 12, weight: .medium)).monospacedDigit()
                    Text("Pausing is reversible. Closing is not.")
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }

            Spacer()

            if !engine.pausedItems.isEmpty {
                Button {
                    engine.resumeEverything()
                } label: {
                    Label("Resume All (\(engine.pausedItems.count))", systemImage: "play.fill")
                }
                .boostButton()
                .controlSize(.large)
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .tint(.orange)
            }

            Button {
                engine.pauseSelected()
            } label: { Label("Pause", systemImage: "pause.fill") }
                .boostButton()
                .controlSize(.large)
                .disabled(engine.selectedItems.isEmpty)
                .help("Freeze at zero CPU without losing anything")

            Button {
                engine.quitSelected()
            } label: { Label("Close", systemImage: "xmark") }
                .boostButton()
                .controlSize(.large)
                // Closing and Free Memory share one `busy` flag on Engine, so
                // starting Close while a Free Memory run is still in flight
                // (or the reverse) lets one overwrite the other's status text
                // and clear it early. The menu bar's Close button already
                // guards this; this one didn't.
                .disabled(engine.selectedItems.isEmpty || engine.busy != nil)

            Menu {
                Button("Force Quit Selected…") { engine.confirmForce = true }
                    .disabled(engine.selectedItems.isEmpty)
                Button("Refresh Now") { engine.refresh() }
                    .keyboardShortcut("r", modifiers: .command)
                Divider()
                Button("Settings…") { AppWindows.showSettings() }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton).fixedSize().controlSize(.large)
            .accessibilityLabel("More actions")
        }
    }
}

/// Shown only while "close = quit" is on but Accessibility access is missing,
/// because without it the watcher cannot see any app's windows.
struct AccessibilityBanner: View {
    @ObservedObject var engine: Engine

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.shield").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 1) {
                Text("Boost needs Accessibility access")
                    .font(.system(size: 12, weight: .semibold))
                Text("It's how Boost sees whether an app still has windows open. Nothing else uses it.")
                    .font(.system(size: 10)).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Open Settings") { WindowWatcher.openAccessibilitySettings() }
                .boostButton().controlSize(.small)
            Button("Turn Off") { engine.autoQuitOnClose = false }
                .boostButton().controlSize(.small)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.medium, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.25), lineWidth: 1)
        }
        .padding(.horizontal, 18).padding(.vertical, 6)
    }
}

struct Toast: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 16).padding(.vertical, 10)
            .boostGlassCapsule()
            .shadow(color: .black.opacity(0.14), radius: 12, y: 4)
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

// MARK: - History

/// Pressure over the last while, drawn as a filled line.
///
/// Hand-rolled with Path rather than Swift Charts: this is one series with no
/// axes, no legend and no interaction, which is a few lines here and a
/// framework dependency there. It also keeps the app building with Command
/// Line Tools alone, which a macro-using dependency would end.
struct Sparkline: View {
    let values: [Double]
    let tint: Color
    /// Draws a dot on the newest reading, so the eye lands on "now".
    var showsMarker = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            // Needs two points to be a line. One reading is not a shape.
            if values.count >= 2 {
                let step = w / CGFloat(values.count - 1)
                let points = values.enumerated().map { i, v in
                    CGPoint(x: CGFloat(i) * step, y: h - (CGFloat(max(0, min(1, v))) * h))
                }

                // Fill first, line over it, so the stroke stays crisp.
                // addLines starts a new subpath, so the fill is built point by
                // point; otherwise it closes as a diagonal wedge.
                Path { p in
                    p.move(to: CGPoint(x: 0, y: h))
                    for point in points { p.addLine(to: point) }
                    p.addLine(to: CGPoint(x: w, y: h))
                    p.closeSubpath()
                }
                .fill(LinearGradient(colors: [tint.opacity(0.28), tint.opacity(0.02)],
                                     startPoint: .top, endPoint: .bottom))

                Path { p in p.addLines(points) }
                    .stroke(tint.opacity(0.9), style: StrokeStyle(lineWidth: 1.75,
                                                                  lineCap: .round,
                                                                  lineJoin: .round))

                if showsMarker, let last = points.last {
                    Circle().fill(tint.opacity(0.25)).frame(width: 16, height: 16)
                        .position(last)
                    Circle().fill(tint).frame(width: 7, height: 7)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 1.5))
                        .position(last)
                }
            }
        }
        .accessibilityHidden(true)      // the trend sentence beside it says this in words
    }
}


// MARK: - First run

/// Shown once, above the list, the first time Boost is opened.
///
/// Not a modal tour. The only thing a new user genuinely needs before touching
/// anything is that one of the two buttons is reversible and the other is not,
/// and that the big number is usually fine — everything else is discoverable by
/// reading the window. A wall of slides in front of a utility is a tax on
/// people who already understood it from the first screen.
final class FirstRun: ObservableObject {
    @Published var dismissed: Bool {
        didSet { UserDefaults.standard.set(dismissed, forKey: "firstRunDismissed") }
    }
    init() { dismissed = UserDefaults.standard.bool(forKey: "firstRunDismissed") }
}

struct FirstRunCard: View {
    @ObservedObject var firstRun: FirstRun

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "hand.wave")
                .font(.system(size: 15))
                .foregroundStyle(.tint)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 6) {
                Text("Two things worth knowing")
                    .font(.system(size: 12, weight: .semibold))

                // Markdown, and therefore written as single literals. SwiftUI
                // only parses it from a literal: build the same string with `+`
                // and it becomes a runtime String, which renders the asterisks
                // instead of the bold. That mistake is invisible in code review
                // and obvious in a screenshot.
                VStack(alignment: .leading, spacing: 3) {
                    Text("**Free Memory** is the main action. It asks macOS to reclaim idle pages, then gives the request back. It does not close apps.")
                    Text("**Pause** and **Close** are optional process tools. Pause is reversible; Close quits apps. **Swap** is the number that tells you when memory pressure is real.")
                }
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Button("Got it") {
                withAnimation(.spring(duration: 0.3, bounce: 0)) { firstRun.dismissed = true }
            }
            .boostButton().controlSize(.small)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(Color.brand.opacity(0.08), in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.medium, style: .continuous)
                .strokeBorder(Color.brand.opacity(0.2), lineWidth: 1)
        }
        .padding(.horizontal, 18).padding(.vertical, 6)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}
