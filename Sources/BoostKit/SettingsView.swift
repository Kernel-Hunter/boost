import SwiftUI
import AppKit

/// The parts of Settings, in the order people look for them.
enum SettingsPane: String, CaseIterable, Identifiable {
    case general, look, memory, disk, alerts, sleeping, updates
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general:  return "General"
        case .look:     return "Look"
        case .memory:   return "Free Memory"
        case .disk:     return "Disk Cleaning"
        case .alerts:   return "Alerts"
        case .sleeping: return "Sleeping Apps"
        case .updates:  return "Updates"
        }
    }

    var symbol: String {
        switch self {
        case .general:  return "gearshape"
        case .look:     return "paintpalette"
        case .memory:   return "memorychip"
        case .disk:     return "internaldrive"
        case .alerts:   return "bell"
        case .sleeping: return "moon.zzz"
        case .updates:  return "arrow.triangle.2.circlepath"
        }
    }
}

/// Which subject is open. Shared, so leaving Settings and coming back, or
/// choosing another theme there, does not start at the top again.
@MainActor
final class SettingsSelection: ObservableObject {
    static let shared = SettingsSelection()
    @Published var id: String
    init(_ id: String = SettingsPane.general.rawValue) { self.id = id }
}

/// One line of the list beside the settings.
struct SettingsEntry: Identifiable, Equatable {
    let id: String
    let title: String
    let symbol: String
    var added = false

    /// Boost's own subjects, then what another build adds, and Updates last.
    static func all(adding pages: [SettingsEntry]) -> [SettingsEntry] {
        let own = SettingsPane.allCases.map { SettingsEntry(id: $0.rawValue, title: $0.title, symbol: $0.symbol) }
        return own.dropLast() + pages + own.suffix(1)
    }
}

/// A switch or picker with its explanation under it, in view. These used to be
/// tooltips, which nobody finds.
public struct Explained: View {
    let title: String
    let detail: String

    public init(_ title: String, _ detail: String) { self.title = title; self.detail = detail }

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(detail).font(.system(size: 11)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The Settings section of the main window, one subject at a time.
public struct BoostSettingsView: View {
    @ObservedObject var engine: Engine = .shared
    @ObservedObject private var rules = Rules.shared
    @ObservedObject private var autoPause = AutoPause.shared
    @ObservedObject private var login = LoginItemModel.shared
    @AppStorage(AppWindows.windowAtLoginKey) private var windowAtLogin = false
    @ObservedObject private var updates = Updates.shared
    @ObservedObject private var cleaner = DiskEngine.shared
    @ObservedObject private var history = CleanHistory.shared
    @ObservedObject private var look = Look.shared
    @AppStorage("hidePro") private var hidePro = false
    @ObservedObject private var selection: SettingsSelection

    public init() { self.init(selection: .shared) }
    init(selection: SettingsSelection) { self.selection = selection }

    private var entries: [SettingsEntry] {
        SettingsEntry.all(adding: AddOns.settings.map { .init(id: $0.id, title: $0.title, symbol: $0.symbol, added: true) })
    }
    private var entry: SettingsEntry { entries.first { $0.id == selection.id } ?? entries[0] }

    public var body: some View {
        HStack(alignment: .top, spacing: 0) {
            list
            VStack(alignment: .leading, spacing: 0) {
                Text(entry.title)
                    .font(.boostTitle)
                    .padding(.horizontal, 20).padding(.top, 18)
                    .accessibilityAddTraits(.isHeader)
                if let page = AddOns.settings.first(where: { $0.id == entry.id }) {
                    page.content().frame(maxWidth: 760, alignment: .topLeading)
                } else {
                // The form lays itself out in full and this scrolls it. A grouped
                // Form left to scroll by itself did not, inside this window.
                ScrollView {
                    Form { content }.formStyle(.grouped).scrollDisabled(true)
                        .scrollContentBackground(.hidden)
                        .frame(maxWidth: 760, alignment: .leading)
                }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .modifier(Frost(cornerRadius: Radius.large))
            .padding([.vertical, .trailing], 10)
        }
        .boostBackdrop(soft: true)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(entries) { entry in
                PaneButton(entry: entry, selected: self.entry == entry) { selection.id = entry.id }
            }
            Spacer(minLength: 0)
            Text("\(Edition.name) \(version)")
                .font(.system(size: 11)).foregroundStyle(.secondary)
                .padding(.horizontal, 10)
        }
        .padding(12)
        .frame(width: 196)
        .frame(maxHeight: .infinity)
        .modifier(Frost(cornerRadius: Radius.large))
        .padding(10)
    }

    @ViewBuilder private var content: some View {
        switch SettingsPane(rawValue: entry.id) ?? .general {
        case .general:  general
        case .look:     looks
        case .memory:   memory
        case .disk:     disk
        case .alerts:   alerts
        case .sleeping: sleeping
        case .updates:  about
        }
    }

    // MARK: - Panes

    @ViewBuilder private var looks: some View {
        Section {
            Picker("Appearance", selection: $look.appearance) { ForEach(Appearance.allCases) { Text($0.title).tag($0) } }
            LabeledContent { DetailPicker().frame(width: 200) } label: {
                Explained("View", "Simple shows one figure and your apps, and leaves out the charts, counts and extra buttons. Everything still works.")
            }
            LabeledContent { FinishPicker().frame(width: 200) } label: {
                Explained("Material", "Matte has solid surfaces and quieter colors, with no glass and no glow. The screens stay the same.")
            }
            LabeledContent("Theme") { ThemePicker() }
            LabeledContent("Accent color") { AccentPicker() }
        }
        Section {
            LabeledContent { IconPicker() } label: {
                Explained("App icon", "For the Dock and this app while it is open. In the Applications folder macOS puts a background behind every icon.")
            }
        }
    }

    @ViewBuilder private var general: some View {
        Section {
            Toggle(isOn: Binding(get: { login.enabled }, set: { login.set($0) })) {
                Explained("Start at login", "\(Edition.name) can only record history while it is open.")
            }
            if login.enabled {
                Picker(selection: $windowAtLogin) {
                    Text("Only the menu bar").tag(false)
                    Text("The full window").tag(true)
                } label: {
                    Explained("At login, show", "\(Edition.name) runs either way. Click its menu bar item to open the window.")
                }
            }
            if let problem = login.problem {
                Text(problem).font(.caption).foregroundStyle(.orange)
            }
            Toggle(isOn: $engine.menuBarAlways) {
                Explained("Always show the percentage in the menu bar",
                          "Otherwise it appears only when memory is getting tight.")
            }
        }
        Section {
            Toggle(isOn: $engine.autoQuitOnClose) {
                Explained("Closing the last window quits the app",
                          "Works like Windows. Needs Accessibility access, to see when windows close.")
            }
            Toggle(isOn: $engine.globalHotkey) {
                Explained("Shortcut: ⌥⌘B", "Opens \(Edition.name) and closes the apps you ticked, from anywhere.")
            }
            Toggle(isOn: $engine.resumeOnQuit) {
                Explained("Resume paused apps when \(Edition.name) quits", "So nothing is left frozen.")
            }
        }
        // The simple view leaves them out anyway.
        if AddOns.all.isEmpty, !Look.simple {
            Section {
                Toggle(isOn: Binding(get: { !hidePro }, set: {
                    hidePro = !$0
                    // One of them may be open there.
                    if !$0 { DiskSectionSelection.shared.addOn = nil }
                })) {
                    Explained("Show what Boost Pro adds", "Its screens appear in the sidebar with a lock.")
                }
            }
        }
    }

    @ViewBuilder private var memory: some View {
        Section {
            Toggle(isOn: $engine.aggressiveReclaim) {
                Explained("Reclaim more",
                          "Asks macOS harder, so more comes back. macOS may also end idle background "
                          + "helpers, as it does when memory runs out. Turn this off for the gentler way.")
            }
            Toggle(isOn: $engine.purgeOnBoost) {
                Explained("Also clear the disk cache",
                          "Asks for your password. Free memory looks higher, but apps open slower "
                          + "for a while, so it is rarely worth it.")
            }
        } footer: {
            Text("Free Memory never closes your apps, and stops as soon as swap starts to grow.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var disk: some View {
        Section {
            Picker(selection: $cleaner.schedule) {
                ForEach(CleanSchedule.allCases) { Text($0.title).tag($0) }
            } label: {
                Explained("Clean safe caches by itself",
                          "Moves only what is marked Safe to the Trash, and skips anything in use. "
                          + "The first time, \(Edition.name) shows you the list and waits.")
            }
        }
        OtherDisksSection()
        Section {
            HStack {
                Explained("History", history.log.entries.isEmpty ? "Nothing removed yet."
                          : "\(fmtSize(history.log.total)) removed so far. Kept on this Mac only.")
                Spacer()
                Button("Clear") { history.clear() }.disabled(history.log.entries.isEmpty)
            }
        }
    }

    @ViewBuilder private var alerts: some View {
        if rules.enabled || rules.sustainedEnabled { NoticesHint(on: true) }
        Section {
            Toggle(isOn: Binding(
                get: { rules.sustainedEnabled },
                set: { rules.sustainedEnabled = $0; if $0 { rules.requestPermission() } }
            )) {
                Explained("When memory stays tight",
                          "After a minute of it, with the app using the most. Short spikes are ignored.")
            }
        }
        Section {
            Toggle(isOn: Binding(
                get: { rules.enabled },
                set: { rules.enabled = $0; if $0 { rules.requestPermission() } }
            )) {
                Explained("When swap climbs", "Swap is memory macOS had to move to the disk.")
            }
            if rules.enabled {
                Picker("Above", selection: $rules.swapThresholdGB) {
                    Text("1 GB").tag(1.0)
                    Text("2 GB").tag(2.0)
                    Text("4 GB").tag(4.0)
                }
                Picker("Then", selection: $rules.action) {
                    ForEach(RuleAction.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
        }
    }

    @ViewBuilder private var sleeping: some View {
        Section {
            Toggle(isOn: $autoPause.enabled) {
                Explained("Pause apps I leave alone",
                          "Freezes the apps below once they have been in the background for a while, "
                          + "and wakes each one when you switch to it. Nothing is closed.")
            }
            if autoPause.enabled {
                Picker("After", selection: $autoPause.idleMinutes) {
                    ForEach(AutoPause.idleChoices, id: \.self) { Text("\($0) minutes").tag($0) }
                }
            }
        }
        Section("Apps") {
            if autoPause.listed.isEmpty {
                Text("None yet. In \(Edition.name)'s app list, right-click an app and choose Auto-pause when idle. "
                    + "Leave out anything that plays audio or syncs in the background.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            } else {
                ForEach(autoPause.listed.sorted(by: { $0.value < $1.value }), id: \.key) { id, name in
                    HStack {
                        Text(name)
                        Spacer()
                        Button("Remove") { autoPause.remove(id) }
                            .buttonStyle(.borderless).foregroundStyle(.secondary)
                            .accessibilityLabel("Remove \(name)")
                    }
                }
            }
        }
    }

    @ViewBuilder private var about: some View {
        // A copy without a feed says so. Left out, it looked like a missing feature.
        if updates.isAvailable || !AddOns.all.isEmpty {
            Section {
                Toggle(isOn: $updates.automaticallyChecks) {
                    Explained("Check for updates", "When \(Edition.name) opens and every five minutes.")
                }
                Toggle(isOn: $updates.automaticallyInstalls) {
                    Explained("Install updates by itself", "Installs new versions while you are not using \(Edition.name). It restarts in the menu bar.")
                }
                .disabled(!updates.automaticallyChecks)
                HStack {
                    if updates.isAvailable {
                        Text(updateStatus).foregroundStyle(.secondary)
                    } else {
                        Explained("This is a test copy", "It cannot update itself: there is no version for sale yet to look for. "
                                  + "What you choose here is kept for the first one.")
                    }
                    Spacer()
                    if updates.readyVersion != nil {
                        Button("Restart and Update") { updates.restartNow() }
                    } else {
                        Button("Check Now") { updates.checkForUpdates() }.disabled(!updates.canCheck)
                    }
                }
            }
        }
        if Reports.shared.address != nil { ReportsSetting() }
        Section {
            HStack {
                Text(Edition.name == "Boost" ? "Boost is free software." : "Tell a friend about the free Boost.").foregroundStyle(.secondary)
                Spacer()
                ShareLink(item: ShareAsk.link, message: Text(ShareAsk.message)) { Text("Share Boost") }.help("Tell a friend about Boost")
                Button(StarText.star) { StarLinks.open() }.help(StarText.settingsHelp)
            }
        }
    }

    // MARK: - Status

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    private var updateStatus: String {
        if let ready = updates.readyVersion { return "\(Edition.name) \(ready) is ready to install" }
        if let new = updates.availableVersion { return "\(Edition.name) \(new) is available" }
        guard let last = updates.lastChecked else { return "Not checked yet" }
        let checked = "Last checked \(last.formatted(.relative(presentation: .named)))"
        guard let updated = updates.lastUpdated else { return checked }
        return "Updated \(updated.formatted(.relative(presentation: .named))). \(checked)"
    }
}

private struct PaneButton: View {
    let entry: SettingsEntry
    let selected: Bool
    let action: () -> Void
    @ObservedObject private var look = Look.shared
    @StateObject private var hover = RowHover()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: entry.symbol)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(selected ? Color.brand : Color.secondary)
                    .frame(width: 20)
                Text(entry.title).font(.system(size: 13, weight: selected ? .semibold : .regular))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(selected ? Color.brand.opacity(0.16) : Color.primary.opacity(hover.on ? 0.06 : 0),
                        in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.on = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The menu command. Its own view so it can follow `canCheck`: a Commands
/// builder cannot observe an object by itself.
public struct CheckForUpdatesButton: View {
    @ObservedObject private var updates = Updates.shared

    public init() {}

    public var body: some View {
        if updates.isAvailable {
            Button("Check for Updates…") { updates.checkForUpdates() }
                .disabled(!updates.canCheck)
        }
    }
}
