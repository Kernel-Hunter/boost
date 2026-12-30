import SwiftUI

/// A page of the menu bar panel. Boost has one page and no strip to choose
/// from. An app that adds pages gets the strip, and Disk and Settings with it.
public struct PanelPage: Identifiable {
    public let id: String
    public let title: String
    public let symbol: String
    public let content: @MainActor () -> AnyView

    public init<V: View>(id: String, title: String, symbol: String, @ViewBuilder content: @escaping @MainActor () -> V) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.content = { AnyView(content()) }
    }
}

@MainActor
public final class MenuPanel: ObservableObject {
    public static let shared = MenuPanel()
    /// Set before the first window opens.
    public static var pages: [PanelPage] = []
    /// Figures shown on the first page, under Free Memory.
    public static var glance: (@MainActor () -> AnyView)?
    /// More about the drive, on the Disk page.
    public static var disk: (@MainActor () -> AnyView)?

    @Published public var page = "memory"

    static var all: [PanelPage] {
        guard !pages.isEmpty else { return [] }
        return [PanelPage(id: "memory", title: "Memory", symbol: "memorychip") { EmptyView() }] + pages + [
            PanelPage(id: "disk", title: "Disk", symbol: "internaldrive") { PanelDisk() },
            PanelPage(id: "settings", title: "Settings", symbol: "slider.horizontal.3") { PanelSettings() },
        ]
    }
}

struct PanelStrip: View {
    let pages: [PanelPage]
    @ObservedObject private var panel = MenuPanel.shared

    var body: some View {
        HStack(spacing: 2) {
            ForEach(pages) { page in
                let on = panel.page == page.id
                Button { panel.page = page.id } label: {
                    VStack(spacing: 3) {
                        Image(systemName: page.symbol).font(.system(size: 13, weight: .medium)).frame(height: 15)
                        Text(page.title).font(.system(size: 10, weight: on ? .semibold : .medium))
                    }
                    .foregroundStyle(on ? AnyShapeStyle(Color.primary) : AnyShapeStyle(.secondary))
                    .frame(maxWidth: .infinity).frame(height: 42)
                    .background(Color.primary.opacity(on ? 0.12 : 0), in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .boostSurface()
    }
}

// MARK: - Disk

private struct PanelDisk: View {
    @ObservedObject private var drive = DiskSpaceWatch.shared
    @ObservedObject private var disk = DiskEngine.shared
    @StateObject private var asking = Flag()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let space = drive.space {
                HStack(alignment: .firstTextBaseline) {
                    Text(fmtDisk(space.used)).font(.boostValue).monospacedDigit()
                    Text("used of \(fmtDisk(space.total)), \(fmtDisk(space.free)) free").font(.system(size: 12)).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.1))
                        Capsule().fill(Color.sky1).frame(width: max(8, geo.size.width * CGFloat(space.share)))
                    }
                }
                .frame(height: 8).accessibilityHidden(true)
                if let note = space.note {
                    Text("\(note) by itself").font(.system(size: 11)).foregroundStyle(.secondary).help(space.explained)
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(disk.lastScan == nil ? "Looking for caches…" : "\(fmtSize(disk.safeBytes)) safe to clean now").font(.system(size: 13, weight: .semibold))
                        Text(disk.safeHeld > 0 ? "\(fmtSize(disk.safeHeld)) more is in use by open apps." : "Caches that come back by themselves when needed.").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 6)
                    if disk.scanning || disk.cleaning { ProgressView().controlSize(.small) }
                }
                if asking.on {
                    Text("Delete \(disk.safeTargets.map(\.name).joined(separator: ", "))?").font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Button("Delete") { asking.on = false; disk.cleanSafe(toTrash: false) }.boostProminentButton()
                        Button("Move to Trash") { asking.on = false; disk.cleanSafe(toTrash: true) }.boostButton()
                        Button("Cancel") { asking.on = false }.boostButton()
                    }
                } else {
                    HStack(spacing: 6) {
                        Button("Clean Safe Items…") { asking.on = true }.boostProminentButton()
                            .disabled(disk.safeBytes == 0 || disk.scanning || disk.cleaning)
                        Button("Scan Again") { DiskSpaceScan.run() }.boostButton().disabled(disk.scanning || disk.cleaning)
                    }
                }
                if let report = disk.report { Text(report).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading).boostSurface()
            if let more = MenuPanel.disk { more() }
            Button("Open Disk Space") { AppWindows.showMain(tab: .disk) }.boostButton()
        }
        .onAppear { if disk.lastScan == nil, !RenderMode.offscreen { disk.scan() } }
    }
}

// MARK: - Settings

private struct PanelSettings: View {
    @ObservedObject private var engine = Engine.shared
    @ObservedObject private var look = Look.shared
    @ObservedObject private var login = LoginItemModel.shared
    @AppStorage(AppWindows.windowAtLoginKey) private var windowAtLogin = false

    var body: some View {
        VStack(spacing: 12) {
            group("Menu bar shows") {
                toggle("Memory, always", $engine.menuBarAlways)
                toggle("Processor", $engine.menuBarProcessor)
                toggle("Temperature", $engine.menuBarHeat)
            }
            group("Look") {
                HStack {
                    Text("Appearance").font(.system(size: 12.5))
                    Spacer()
                    Picker("Appearance", selection: $look.appearance) { ForEach(Appearance.allCases) { Text($0.title).tag($0) } }
                        .pickerStyle(.segmented).labelsHidden().frame(width: 240)
                }
                HStack { Text("Material").font(.system(size: 12.5)); Spacer(); FinishPicker().frame(width: 160) }
                HStack { Text("Theme").font(.system(size: 12.5)); Spacer()
                    Picker("Theme", selection: Binding(get: { look.theme }, set: { look.choose($0) })) { ForEach(Theme.allCases) { Text($0.title).tag($0) } }.labelsHidden().fixedSize() }
                HStack { Text("Color").font(.system(size: 12.5)); Spacer(); AccentPicker() }
            }
            group("Behavior") {
                toggle("Start at login", Binding(get: { login.enabled }, set: { login.set($0) }))
                if login.enabled { toggle("Open the window at login", $windowAtLogin) }
                toggle("Free memory harder", $engine.aggressiveReclaim)
                if let problem = login.problem { Text(problem).font(.system(size: 11)).foregroundStyle(.orange) }
            }
            HStack(spacing: 6) {
                Button("All Settings…") { AppWindows.showSettings() }.boostButton()
                Button("Report a Problem…") { AppWindows.showMain(); Feedback.shared.show() }.boostButton()
                Spacer(minLength: 0)
            }
        }
    }

    private func group<V: View>(_ title: String, @ViewBuilder _ content: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            content()
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).boostSurface()
    }

    private func toggle(_ title: String, _ on: Binding<Bool>) -> some View {
        HStack {
            Text(title).font(.system(size: 12.5))
            Spacer()
            Toggle(title, isOn: on).toggleStyle(.switch).controlSize(.mini).labelsHidden()
        }
    }
}
