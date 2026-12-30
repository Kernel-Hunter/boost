import SwiftUI
import AppKit

/// The menu bar popover: the surface people see every day.
///
/// It opens at the moment the Mac already feels slow, so it leads with the one
/// button that helps, then says what the cause is and offers the fix for it.
public struct MenuBarContent: View {
    @ObservedObject var engine: Engine
    @ObservedObject private var panel = MenuPanel.shared
    @ObservedObject private var look = Look.shared
    @StateObject private var copied = Flag()
    private let close: () -> Void

    public init(engine: Engine = .shared, close: @escaping () -> Void = {}) {
        self.engine = engine
        self.close = close
    }

    public var body: some View {
        let pages = MenuPanel.all
        VStack(spacing: 14) {
            // Drawn again for a new look, except the page it is chosen on.
            if !pages.isEmpty { PanelStrip(pages: pages).id(look.stamp) }
            UpdateRow().id(look.stamp)
            if let page = pages.first(where: { $0.id == panel.page }), page.id != "memory" {
                PanelScroll { page.content().id(page.id == "settings" ? "" : look.stamp) }
            } else {
                PanelScroll { VStack(spacing: 14) { memory }.id(look.stamp) }
            }
            footer.id(look.stamp)
        }
        .padding(16)
        .frame(width: pages.isEmpty ? 360 : 390)
        .boostBackdrop(soft: true)
    }

    @ViewBuilder private var memory: some View {
            summary
            if !Look.simple { MemoryBar(mem: engine.mem, height: 8) }
            freeButton
            if !Look.simple, let glance = MenuPanel.glance { glance() }
            if let finding = engine.findings.first(where: { $0.fix != nil && $0.fix != .freeMemory }) {
                cause(finding)
            }
            if !engine.pausedItems.isEmpty { paused }
            if !topItems.isEmpty { hogs }
    }

    // MARK: - Pieces

    private var summary: some View {
        HStack(spacing: 14) {
            ZStack {
                RadialGauge(progress: engine.mem.pressure, tint: engine.mem.level.color, lineWidth: 7)
                    .frame(width: 64, height: 64)
                Text("\(percent(engine.mem.pressure))%")
                    .font(.system(size: 16, weight: .bold))
                    .monospacedDigit()
            }
            .boostAnimation(.spring(response: 0.5, dampingFraction: 1.0), value: percent(engine.mem.pressure))
            .accessibilityElement()
            .accessibilityLabel("Memory in use")
            .accessibilityValue("\(percent(engine.mem.pressure)) percent")

            VStack(alignment: .leading, spacing: 3) {
                Text(engine.mem.statusText)
                    .font(.boostTitle)
                    .foregroundStyle(engine.mem.level == .easy ? Color.primary : engine.mem.level.color)
                Text("\(fmtBytes(engine.mem.used)) of \(fmtBytes(engine.mem.total))"
                    + (engine.mem.swapUsed == 0 ? "" : ", \(fmtBytes(engine.mem.swapUsed)) swap"))
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer(minLength: 0)
        }
    }

    private var freeButton: some View {
        VStack(spacing: 8) {
            Button {
                engine.freeMemory()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "bolt.fill")
                        .boostPulse(active: engine.busy != nil)
                    Text(engine.busy ?? "Free Memory").fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(HeroButtonStyle(busy: engine.busy != nil, height: 42))
            .allowsHitTesting(engine.busy == nil)

            if let report = engine.lastReport {
                Text(report)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The likeliest cause, with its fix.
    private func cause(_ finding: Diagnosis.Finding) -> some View {
        HStack(spacing: 10) {
            Image(systemName: finding.symbol)
                .font(.system(size: 13))
                .foregroundStyle(finding.serious ? Color.orange : Color.secondary)
                .frame(width: 22)
                .accessibilityHidden(true)
            Text(finding.title)
                .font(.system(size: 12, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
                .help(finding.detail)
            Spacer(minLength: 6)
            if let fix = finding.fix {
                Button(fix.label) {
                    engine.apply(fix)
                    if fix == .strays || fix == .disk { close() }
                }
                .boostButton().controlSize(.small)
                .lineLimit(1).fixedSize()
                .help(fix.help)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .boostSurface()
    }

    private var topItems: [Item] { Array(biggest(paused: false).prefix(MenuPanel.glance == nil && !Look.simple ? 5 : 3)) }

    private func biggest(paused: Bool) -> [Item] {
        // Real apps first: a command-line tool with no bundle, such as an npm
        // process, is not something you recognise or want to act on from here.
        engine.items
            .filter { !$0.isProtected && $0.category != .system && (paused || !$0.isPaused)
                && $0.bundlePath?.hasSuffix(".app") == true }
            .sorted { $0.rssBytes > $1.rssBytes }
    }

    private var hogs: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Using the most memory")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.bottom, 4)
            ForEach(topItems) { PopoverRow(engine: engine, item: $0) }
        }
        .padding(.horizontal, -6)
    }

    private var paused: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label("Paused", systemImage: "pause.circle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.orange)
                Spacer()
                Button("Resume All") { engine.resumeEverything() }
                    .boostButton().controlSize(.small)
            }
            ForEach(engine.pausedItems) { PopoverRow(engine: engine, item: $0) }
        }
        .padding(10)
        .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Button("Open \(Edition.name)") { close(); AppWindows.showMain() }
                .boostButton().fixedSize()
                .keyboardShortcut("o", modifiers: .command)
            if let disk = engine.diskSpace {
                Text("\(fmtDisk(disk.free)) free")
                    .help(disk.explained)
                    .font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit()
                    .lineLimit(1).fixedSize()
                    .padding(.leading, 4)
            }
            Spacer(minLength: 0)
            if !Look.simple { glyph(copied.on ? "checkmark" : "doc.on.doc", "Copy Report",
                  help: "Copies memory figures and app names as plain text, for a bug report. Nothing is sent anywhere.") {
                copyReport()
            } }
            glyph("gearshape", "Settings", help: "Settings") { close(); AppWindows.showSettings() }
            glyph("power", "Quit \(Edition.name)", help: "Quit \(Edition.name)") { close(); quit() }
        }
        .controlSize(.regular)
    }

    private func glyph(_ symbol: String, _ label: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 16, height: 16)
        }
        .boostButton()
        .help(help)
        .accessibilityLabel(label)
    }

    // MARK: - Actions

    /// After the popover has gone: quitting from inside its own click leaves
    /// AppKit to close a window that is still handling the event.
    private func quit() {
        DispatchQueue.main.async { NSApp.terminate(nil) }
    }

    private func copyReport() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        let report = MemoryReport.text(
            version: version, machine: MemoryReport.currentMachine(), mem: engine.mem,
            apps: biggest(paused: true).prefix(5).map { MemoryReport.App(name: $0.name, bytes: $0.rssBytes) },
            pausedCount: engine.pausedItems.count, history: engine.longHistory)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
        copied.on = true
        let flag = copied
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            flag.on = false
        }
    }
}

// MARK: - Row

/// One app in the popover. Pausing and quitting take the place of the size
/// while you point at the row, in space that is always reserved for them, so
/// nothing moves under the pointer.
struct PopoverRow: View {
    let engine: Engine
    let item: Item
    @StateObject private var hover = RowHover()

    var body: some View {
        HStack(spacing: 10) {
            if let icon = IconCache.icon(for: item) {
                Image(nsImage: icon).resizable().frame(width: 24, height: 24)
            } else {
                Image(systemName: "app").frame(width: 24, height: 24).foregroundStyle(.tertiary)
            }
            Text(item.name).font(.system(size: 13)).lineLimit(1)
            Spacer(minLength: 6)

            ZStack(alignment: .trailing) {
                Text(fmtBytes(item.rssBytes))
                    .font(.system(size: 12)).monospacedDigit()
                    .foregroundStyle(.secondary)
                    .opacity(hover.on ? 0 : 1)
                HStack(spacing: 4) {
                    if item.isPaused {
                        iconButton("play.fill", "Resume \(item.name)") { engine.resume(item); engine.refresh() }
                    } else {
                        iconButton("pause.fill", "Pause \(item.name)") { engine.pause(item); engine.refresh() }
                        iconButton("xmark", "Quit \(item.name)") { engine.quit(item); engine.refresh() }
                    }
                }
                .opacity(hover.on ? 1 : 0)
                .allowsHitTesting(hover.on)
            }
            .frame(width: 76, alignment: .trailing)
        }
        .padding(.horizontal, 6)
        .frame(height: 34)
        .background(Color.primary.opacity(hover.on ? 0.07 : 0),
                    in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
        .contentShape(Rectangle())
        .onHover { hover.on = $0 }
    }

    private func iconButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 30, height: 26)
                .background(Color.primary.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

// MARK: - Disk

/// Free space on the startup volume. "Important usage" is the figure Finder
/// shows: it counts purgeable space as available, which is what you can
/// actually use rather than the raw number.
enum StartupVolume {
    static func space() -> DiskRoom? {
        let url = URL(fileURLWithPath: "/")
        guard let values = try? url.resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey, .volumeTotalCapacityKey,
        ]), let free = values.volumeAvailableCapacityForImportantUsage,
            let total = values.volumeTotalCapacity, total > 0 else { return nil }
        let plain = UInt64(max(0, values.volumeAvailableCapacity ?? 0)), all = max(plain, UInt64(max(0, free)))
        return DiskRoom(free: all, total: UInt64(total), clearable: plain == 0 ? 0 : all - plain)
    }
}

/// As tall as its content, up to what the screen has room for. Beyond that it
/// scrolls, so the tabs above and the buttons below always stay in reach.
struct PanelScroll<Content: View>: View {
    var limit: CGFloat = room(on: NSScreen.screens.map(\.visibleFrame.height).min() ?? 800)
    @ViewBuilder var content: () -> Content

    /// The tabs, the footer, the spacing and the arrow take about 170 points.
    nonisolated static func room(on screen: CGFloat) -> CGFloat { max(240, screen - 170) }

    var body: some View {
        Capped(limit: limit + 8) {
            ScrollView {
                // The cards' shadows reach past their edges.
                content().padding(.horizontal, 16).padding(.vertical, 4)
            }
            .scrollIndicators(.automatic)
        }
        .padding(.horizontal, -16).padding(.vertical, -4)
    }

    private struct Capped: Layout {
        let limit: CGFloat
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            guard let view = subviews.first else { return .zero }
            let ideal = view.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
            return CGSize(width: ideal.width, height: min(ideal.height, limit))
        }
        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        }
    }
}
