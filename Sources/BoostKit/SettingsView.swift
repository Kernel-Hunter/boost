import SwiftUI
import AppKit

/// The app's real Settings window (⌘,), rather than configuration buried in
/// a footer overflow menu. Everything here was already a setting before —
/// this just gives it a place a person would actually expect to find it.
public struct BoostSettingsView: View {
    @ObservedObject var engine: Engine = .shared
    @ObservedObject private var rules = Rules.shared
    @ObservedObject private var autoPause = AutoPause.shared
    @StateObject private var login = LoginItemModel()
    @ObservedObject private var updates = Updates.shared

    public init() {}

    public var body: some View {
        // The form lays itself out at full height and an outer ScrollView does the
        // scrolling. A grouped Form scrolling on its own did not, inside this window.
        ScrollView { form.scrollDisabled(true) }
            // The window is as tall as the content wants, but never taller than the
            // screen. Past that the form scrolls. It used to be fixed to the content
            // height, so on a short screen the bottom was cut off with no way to reach it.
            .frame(width: 460, height: Self.idealHeight)
    }

    private var form: some View {
        Form {
            Section("General") {
                Toggle("Start Boost at login", isOn: Binding(
                    get: { login.enabled },
                    set: { login.set($0) }
                ))
                if let problem = login.problem {
                    Text(problem).font(.caption).foregroundStyle(.orange)
                }
                Toggle("Always show the percentage in the menu bar", isOn: $engine.menuBarAlways)
                    .help("Otherwise the number appears only when memory is getting busy.")
                Toggle("Close button quits the app", isOn: $engine.autoQuitOnClose)
                Toggle("Global shortcut (⌥⌘B)", isOn: $engine.globalHotkey)
                    .help("Opens Boost and closes what is ticked, from any app.")
                Toggle("Resume everything when Boost quits", isOn: $engine.resumeOnQuit)
                    .help("Nothing is ever left frozen because Boost went away.")
            }

            if updates.isAvailable {
                Section("Updates") {
                    Toggle("Check for updates automatically", isOn: $updates.automaticallyChecks)
                        .help("When Boost opens and about once an hour, it asks GitHub whether a "
                            + "newer version exists.")
                    Toggle("Install updates automatically", isOn: $updates.automaticallyInstalls)
                        .disabled(!updates.automaticallyChecks)
                        .help("Off by default. When on, a new version downloads and installs "
                            + "in the background without asking.")
                    HStack {
                        Text(updateStatus)
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button("Check Now") { updates.checkForUpdates() }
                            .disabled(!updates.canCheck)
                    }
                }
            }

            Section("About") {
                HStack {
                    Text("Boost is free software.").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button(StarText.star) { StarLinks.open() }
                        .help(StarText.settingsHelp)
                }
            }

            Section("Sleeping apps") {
                Toggle("Pause apps I leave alone", isOn: $autoPause.enabled)
                    .help("Freezes the apps listed below after they have been in the "
                        + "background for a while, and wakes each one the moment you "
                        + "switch to it. Nothing is closed.")

                if autoPause.enabled {
                    Picker("After", selection: $autoPause.idleMinutes) {
                        ForEach(AutoPause.idleChoices, id: \.self) { Text("\($0) minutes").tag($0) }
                    }
                }

                if autoPause.listed.isEmpty {
                    Text("No apps listed. In the Memory tab, right-click an app and choose "
                        + "Auto-pause when idle. Leave out anything that plays audio or "
                        + "syncs in the background.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    ForEach(autoPause.listed.sorted(by: { $0.value < $1.value }), id: \.key) { id, name in
                        HStack {
                            Text(name)
                            Spacer()
                            Button("Remove") { autoPause.remove(id) }
                                .buttonStyle(.borderless)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section("Free Memory") {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Reclaim more aggressively", isOn: $engine.aggressiveReclaim)
                    Text("Pushes memory_pressure to `critical` instead of `warn`. It "
                        + "can reclaim more, and it can also be the reason the kernel "
                        + "decides to kill something on its own, with no dialog from "
                        + "Boost and no warning first. The instant-stop on swap growth "
                        + "still runs; it just isn't guaranteed to catch this in time. "
                        + "Off is the setting for almost everyone.")
                        .font(.caption)
                        .foregroundStyle(engine.aggressiveReclaim ? .orange : .secondary)
                }
                Toggle("Also purge disk cache", isOn: $engine.purgeOnBoost)
                    .help("Asks for your admin password and drops macOS's disk "
                        + "cache. Makes free memory look higher and the Mac "
                        + "briefly slower. Rarely worth it, so it is off by default.")
            }

            Section("Alerts") {
                Toggle("Warn me when swap climbs", isOn: Binding(
                    get: { rules.enabled },
                    set: { on in
                        rules.enabled = on
                        if on { rules.requestPermission() }
                    }
                ))
                .help("Swap is the number that means your Mac has actually run out, "
                    + "rather than merely being busy.")

                if rules.enabled {
                    Picker("Past", selection: $rules.swapThresholdGB) {
                        Text("1 GB of swap").tag(1.0)
                        Text("2 GB of swap").tag(2.0)
                        Text("4 GB of swap").tag(4.0)
                    }
                    Picker("Then", selection: $rules.action) {
                        ForEach(RuleAction.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }

                Toggle("Warn me when memory stays tight", isOn: Binding(
                    get: { rules.sustainedEnabled },
                    set: { on in
                        rules.sustainedEnabled = on
                        if on { rules.requestPermission() }
                    }
                ))
                .help("Tells you once pressure has stayed high for a minute, and which "
                    + "app is using the most. A spike that passes on its own is ignored.")
            }
        }
        .formStyle(.grouped)
    }

    /// Room left on the screen once the menu bar, Dock and title bar are out.
    private static var idealHeight: CGFloat {
        windowHeight(forScreenHeight: NSScreen.main?.visibleFrame.height ?? 800)
    }

    /// As tall as the content likes (about 820 points), but never taller than the
    /// screen has room for, and never so short the form is unusable. The form
    /// scrolls inside whatever this returns.
    nonisolated static func windowHeight(forScreenHeight screen: CGFloat) -> CGFloat {
        min(max(screen - 80, 360), 820)
    }

    private var updateStatus: String {
        if let new = updates.availableVersion { return "Boost \(new) is available" }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        guard let last = updates.lastChecked else { return "Boost \(version)" }
        return "Boost \(version), last checked \(last.formatted(.relative(presentation: .named)))"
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
