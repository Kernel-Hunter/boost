import SwiftUI
import AppKit

// MARK: - Helpers

/// Main-actor confined for the same reason as `IconCache` in Views.swift.
@MainActor
enum AppIconCache {
    private static var store: [String: NSImage] = [:]
    static func icon(forPath path: String) -> NSImage {
        if let hit = store[path] { return hit }
        let image = NSWorkspace.shared.icon(forFile: path)
        store[path] = image
        return image
    }
}

@MainActor
private enum UninstallText {
    private static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .full
        return f
    }()

    static func lastUsed(_ date: Date?) -> String {
        guard let date else { return "Last used unknown" }
        return "Used " + relative.localizedString(for: date, relativeTo: Date())
    }

    static func tilde(_ path: String) -> String {
        (path as NSString).abbreviatingWithTildeInPath
    }
}

// MARK: - Root

struct UninstallView: View {
    @ObservedObject private var engine = UninstallEngine.shared

    var body: some View {
        Group {
            if engine.result != nil || engine.selected != nil {
                VStack(spacing: 0) {
                    HStack {
                        Button { engine.dismissResult(); engine.clearSelection() } label: { Label("All Apps", systemImage: "chevron.left") }
                            .boostButton().keyboardShortcut(.cancelAction)
                        Spacer()
                    }
                    .padding(.horizontal, 22).padding(.top, 12)
                    DetailPane(engine: engine)
                }
            } else {
                AllApps(engine: engine)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay {
            // Dropping works on the whole window, so there is no wrong place
            // to let go.
            if engine.dropTargeted {
                RoundedRectangle(cornerRadius: Radius.large)
                    .strokeBorder(Color.brand, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                    .background(Color.brand.opacity(0.07), in: RoundedRectangle(cornerRadius: Radius.large))
                    .padding(14).allowsHitTesting(false).transition(.opacity)
            }
        }
        .animation(.spring(duration: 0.25, bounce: 0), value: engine.dropTargeted)
        .dropDestination(for: URL.self) { urls, _ in
            engine.select(dropped: urls)
        } isTargeted: { targeted in
            Task { @MainActor in engine.dropTargeted = targeted }
        }
        .boostBackdrop()
        .overlay(alignment: .bottom) {
            if let notice = engine.notice { Toast(text: notice).padding(.bottom, 56) }
        }
        .animation(.spring(duration: 0.3, bounce: 0), value: engine.notice)
        .confirmationDialog(
            "Move \(engine.chosenCount) \(engine.chosenCount == 1 ? "item" : "items") to the Trash?",
            isPresented: $engine.confirming
        ) {
            Button("Move to Trash") { engine.trash() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(fmtSize(engine.chosenBytes)) in total. Nothing is deleted. "
                 + "You can put it all back from the Trash, or press Undo straight after.")
        }
        .onAppear { if engine.apps.isEmpty && !engine.loading { engine.load() } }
    }
}

// MARK: - All apps

private struct AllApps: View {
    @ObservedObject var engine: UninstallEngine

    private var items: [BoardItem] {
        engine.visibleApps.map { app in
            BoardItem(id: app.id, name: app.name, detail: UninstallText.lastUsed(app.lastUsed), bytes: app.bytes ?? 0,
                      picture: .file(app.url.path), path: app.url.path, measuring: app.bytes == nil)
        }
    }

    private var search: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(.secondary)
            TextField("Search apps", text: $engine.search).textFieldStyle(.plain).font(.system(size: 12.5)).frame(width: 130)
            if !engine.search.isEmpty {
                Button { engine.search = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(.secondary) }
                    .buttonStyle(.plain).accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .boostGlassCapsule()
    }

    var body: some View {
        if engine.apps.isEmpty {
            BoardWaiting(text: "Finding apps…")
        } else {
            Board(title: engine.search.isEmpty ? "\(engine.apps.count) apps" : "\(items.count) of \(engine.apps.count) apps",
                  subtitle: "Click one to see what it leaves behind before you uninstall it. You can also drop an app here.",
                  items: items, color: DiskSection.apps.color, opens: true,
                  click: { id in engine.apps.first { $0.id == id }.map(engine.select) }) {
                HStack(spacing: 8) {
                    search
                    Picker("Sort by", selection: $engine.sort) { ForEach(AppSort.allCases) { Text($0.title).tag($0) } }
                        .labelsHidden().fixedSize().help("Order of the list")
                    Button { engine.load() } label: { Image(systemName: "arrow.clockwise") }
                        .boostButton().disabled(engine.loading).help("Look for apps again").accessibilityLabel("Look for apps again")
                }
            } notice: {
                // Counted under Apps on the overview, so it is shown here too.
                if let docker = DiskEngine.shared.dockerImage { DockerInfoRow(image: docker) }
            }
        }
    }
}

private struct DetailPane: View {
    @ObservedObject var engine: UninstallEngine

    var body: some View {
        if let result = engine.result {
            ResultCard(engine: engine, result: result)
        } else if let app = engine.selected {
            SelectedApp(engine: engine, app: app)
        }
    }
}

// MARK: - A chosen app

private struct SelectedApp: View {
    @ObservedObject var engine: UninstallEngine
    let app: InstalledApp

    var body: some View {
        VStack(spacing: 0) {
            header
            if let why = engine.refusal {
                refusalCard(why)
                Spacer(minLength: 0)
            } else {
                items
            }
        }
        .boostBottomBar { footer }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 18) {
            Image(nsImage: AppIconCache.icon(forPath: app.url.path))
                .resizable().frame(width: 64, height: 64)
                .shadow(color: .black.opacity(0.25), radius: 6, y: 3)

            VStack(alignment: .leading, spacing: 5) {
                Text(app.name)
                    .font(.boostValue)
                    .lineLimit(1)
                Text(app.bundleID ?? "No bundle identifier")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary).lineLimit(1).textSelection(.enabled)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }

            Spacer(minLength: 0)

            VStack(alignment: .trailing, spacing: 8) {
                Button {
                    engine.confirming = true
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "trash")
                        Text(engine.trashing ? "Moving…" : "Move to Trash").fontWeight(.semibold)
                    }
                    .frame(minWidth: 128)
                    .padding(.vertical, 6)
                }
                .boostProminentButton()
                .controlSize(.large)
                .disabled(!engine.canTrash)

                Button {
                    engine.revealSelected()
                } label: {
                    Label("Show in Finder", systemImage: "magnifyingglass").font(.caption)
                }
                .buttonStyle(QuietButtonStyle())
            }
        }
        .padding(.horizontal, 22).padding(.vertical, 18)
        .boostHeaderCard()
    }

    private var subtitle: String {
        var parts: [String] = []
        if let v = app.version { parts.append("Version \(v)") }
        parts.append(UninstallText.lastUsed(app.lastUsed))
        return parts.joined(separator: " · ")
    }

    // MARK: Refusal

    private func refusalCard(_ why: Refusal) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: why == .running ? "play.circle.fill" : "lock.fill")
                .font(.system(size: 18)).foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 8) {
                Text(why.message(for: app.name))
                    .font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
                if why == .running {
                    Button("Check again") { engine.recheck() }.boostButton().controlSize(.small)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Radius.medium, style: .continuous).strokeBorder(Color.orange.opacity(0.3), lineWidth: 1) }
        .padding(.horizontal, 22).padding(.vertical, 8)
    }

    // MARK: Items

    private var items: some View {
        List {
            Section {
                TickRow(engine: engine, id: app.id, icon: AppIconCache.icon(forPath: app.url.path),
                        title: "\(app.name).app", subtitle: UninstallText.tilde(app.url.path),
                        kind: "App", bytes: app.bytes)
                    .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)

                if engine.scanningLeftovers {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Looking for leftovers…").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 36).padding(.vertical, 10)
                    .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
                } else {
                    ForEach(engine.leftovers) { item in
                        TickRow(engine: engine, id: item.id, icon: nil,
                                title: item.name, subtitle: UninstallText.tilde(item.url.deletingLastPathComponent().path),
                                kind: item.kind, bytes: item.bytes)
                            .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
                    }
                    if engine.leftovers.isEmpty {
                        Text("No leftovers found in your Library. Only exact matches on the app's bundle id or name are checked.")
                            .font(.caption).foregroundStyle(.secondary)
                            .padding(.horizontal, 36).padding(.vertical, 10)
                            .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
                    }
                    if engine.ignoredCount > 0 {
                        Text(engine.ignoredCount == 1 ? "1 matching link left alone, because it points somewhere else."
                             : "\(engine.ignoredCount) matching links left alone, because they point somewhere else.")
                            .font(.caption).foregroundStyle(.orange)
                            .padding(.horizontal, 36).padding(.vertical, 6)
                            .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
                    }
                }
            } header: {
                HStack {
                    Text("WILL BE MOVED TO THE TRASH")
                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary).kerning(0.5)
                    Spacer()
                }
                .padding(.horizontal, 22).padding(.vertical, 7)
                .background(.bar)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 1)
    }

    // MARK: Footer

    private var footer: some View {
        FloatingBar {
            if engine.refusal == nil {
                let everything = engine.ticked.count == 1 + engine.leftovers.count
                Button(everything ? "Untick all" : "Tick all") {
                    engine.ticked = everything ? [] : Set([app.id] + engine.leftovers.map(\.id))
                }
                .boostButton()
                .disabled(engine.scanningLeftovers)

                InfoPill {
                    Text("\(engine.chosenCount) ticked · \(fmtSize(engine.chosenBytes))")
                        .font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            Spacer()
            InfoPill {
                Text("Moved to the Trash, never deleted. System-wide files in /Library are not handled.")
                    .font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}

// MARK: - A tickable line

private struct TickRow: View {
    @ObservedObject var engine: UninstallEngine
    let id: String
    let icon: NSImage?
    let title: String
    let subtitle: String
    let kind: String
    let bytes: UInt64?
    @StateObject private var hover = RowHover()

    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(
                get: { engine.ticked.contains(id) },
                set: { _ in engine.toggle(id) }
            ))
            .labelsHidden().toggleStyle(.checkbox)
            .accessibilityLabel("Select \(title)")
            .accessibilityValue(bytes.map(fmtSize) ?? "")

            if let icon {
                Image(nsImage: icon).resizable().frame(width: 22, height: 22)
            } else {
                Image(systemName: "folder.fill")
                    .font(.system(size: 14)).foregroundStyle(Color.brand.opacity(0.75))
                    .frame(width: 22, height: 22)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                    Tag(kind, .secondary)
                }
                Text(subtitle).font(.system(size: 10)).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
            }

            Spacer(minLength: 12)

            Text(bytes.map(fmtSize) ?? "…")
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 78, alignment: .trailing)
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .boostRow(hovered: hover.on)
        .padding(.horizontal, 22).padding(.vertical, 3)
        .contentShape(Rectangle())
        .onHover { hover.on = $0 }
        .onTapGesture { engine.toggle(id) }
    }
}

// MARK: - After removal

private struct ResultCard: View {
    @ObservedObject var engine: UninstallEngine
    let result: UninstallResult

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Image(systemName: result.moved.isEmpty ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(result.moved.isEmpty ? Color.orange : Color.brand)
                    .padding(.top, 40)

                Text(headline).font(.boostTitle)

                if !result.moved.isEmpty {
                    Text("\(fmtSize(result.bytes)) comes back when you empty the Trash. Nothing was deleted.")
                        .font(.callout).foregroundStyle(.secondary)
                }

                HStack(spacing: 10) {
                    if !result.moved.isEmpty {
                        Button("Undo") { engine.undo() }
                            .boostProminentButton()
                        Button("Show in Trash") { engine.revealInTrash() }
                            .boostButton()
                    }
                    Button("Done") { engine.dismissResult() }
                        .boostButton()
                }
                .controlSize(.large)
                .padding(.top, 4)

                if !result.skipped.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("NOT MOVED (\(result.skipped.count))")
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(.orange).kerning(0.5)
                        ForEach(result.skipped, id: \.path) { skipped in
                            VStack(alignment: .leading, spacing: 1) {
                                Text(UninstallText.tilde(skipped.path))
                                    .font(.system(size: 11, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                                Text(skipped.reason).font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .frame(maxWidth: 460, alignment: .leading)
                    .padding(14)
                    .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                    .padding(.top, 10)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 22).padding(.bottom, 30)
        }
    }

    private var headline: String {
        let n = result.moved.count
        if n == 0 { return "Nothing was moved." }
        return "Moved \(n) \(n == 1 ? "item" : "items") to the Trash."
    }
}
