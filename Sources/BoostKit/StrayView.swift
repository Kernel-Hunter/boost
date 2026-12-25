import SwiftUI
import AppKit

/// Developer processes that lost their parent and are still holding memory.
struct StrayView: View {
    @ObservedObject var engine: StrayEngine

    var body: some View {
        VStack(spacing: 0) {
            header
            if !engine.survivors.isEmpty { survivorBar }
            content
                .boostBottomBar { if !engine.items.isEmpty { footer } }
        }
        .boostBackdrop()
        .confirmationDialog(
            "Quit \(engine.selectedItems.count) process\(engine.selectedItems.count == 1 ? "" : "es")?",
            isPresented: $engine.confirming
        ) {
            Button("Quit", role: .destructive) { Task { await engine.quitSelected() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(engine.selectedItems.map(\.name).joined(separator: ", ")
                 + ". Each one is asked to stop, along with what it started. "
                 + "Unsaved work in them is lost.")
        }
        // Cheap enough to keep current while the tab is open: one process
        // table and one launchctl call.
        .task {
            while !Task.isCancelled {
                await engine.scan()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    private var header: some View {
        ReclaimHeader(
            symbol: "moon.zzz",
            value: engine.hasScanned ? fmtBytes(engine.totalBytes) : "-",
            unit: "held by stray processes",
            subtitle: subtitle, busy: engine.quitting
        ) {
            Button {
                Task { await engine.scan() }
            } label: {
                Label("Rescan", systemImage: "arrow.clockwise").font(.caption)
            }
            .buttonStyle(QuietButtonStyle())
            .disabled(engine.quitting)
        }
    }

    private var subtitle: String {
        if engine.checkFailed { return "Couldn't check just now. Trying again." }
        if !engine.hasScanned { return "Looking…" }
        if engine.items.isEmpty { return "Everything running still has a parent." }
        return engine.selection.isEmpty
            ? "What started them is gone. Some may be meant to run, so nothing is ticked."
            : "\(engine.selectedItems.count) selected · \(fmtBytes(engine.selectedBytes))"
    }

    private var survivorBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
            Text("\(engine.survivors.count) did not stop when asked.")
                .font(.system(size: 11))
            Spacer()
            Button("Force Quit") { Task { await engine.forceQuitSurvivors() } }
                .controlSize(.small)
                .help(engine.survivors.map(\.name).joined(separator: ", "))
        }
        .padding(.horizontal, 24).padding(.vertical, 8)
    }

    @ViewBuilder private var content: some View {
        if !engine.hasScanned && !engine.checkFailed {
            // Not "no strays" yet: the first scan has not come back.
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if engine.checkFailed && engine.items.isEmpty {
            EmptyStateView(
                symbol: "exclamationmark.triangle", title: "Couldn't check",
                detail: "Boost could not read the list of background services, so it will not "
                    + "call anything stray."
            ) { Button("Try again") { Task { await engine.scan() } }.boostButton() }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if engine.items.isEmpty {
            EmptyStateView(
                symbol: "checkmark.seal", title: "No stray processes",
                detail: "When an AI agent, MCP server or dev server outlives the terminal or app "
                    + "that started it, it shows up here with the memory it is still holding."
            ) { EmptyView() }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List {
                ForEach(engine.items) { item in
                    StrayRow(engine: engine, item: item,
                             share: Double(item.bytes) / Double(max(engine.items.first?.bytes ?? 1, 1)))
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 1)
        }
    }

    private var footer: some View {
        FloatingBar {
            Button(engine.selection.count == engine.items.count ? "Select none" : "Select all") {
                engine.setAll(engine.selection.count != engine.items.count)
            }
            .boostButton()

            InfoPill {
                Text("Services you set up with launchd or Homebrew are never listed.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                engine.confirming = true
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "xmark.circle.fill")
                    Text(engine.quitting ? "Quitting…" : "Quit").fontWeight(.semibold)
                }
                .frame(minWidth: 110)
            }
            .boostProminentButton()
            .controlSize(.large)
            .disabled(engine.selection.isEmpty || engine.quitting)
        }
    }
}

/// One line on the Memory tab, shown only while there is something to review.
struct StrayNotice: View {
    @ObservedObject var engine: StrayEngine
    let review: () -> Void

    var body: some View {
        // A stack, not a Group: with nothing to show a Group has no view to
        // hang the task on, and the first scan would never run.
        VStack(spacing: 0) {
            if !engine.items.isEmpty {
                Button(action: review) {
                    HStack(spacing: 8) {
                        Image(systemName: "moon.zzz").foregroundStyle(Color.brand)
                        Text("\(engine.items.count) stray process\(engine.items.count == 1 ? "" : "es") "
                             + "holding \(fmtBytes(engine.totalBytes))")
                        Spacer()
                        Text("Review").foregroundStyle(Color.brand)
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.tertiary)
                    }
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 18).padding(.vertical, 9)
                    .boostSurface()
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 18).padding(.bottom, 6)
            }
        }
        .task {
            while !Task.isCancelled {
                await engine.scan()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }
}

private struct StrayRow: View {
    @ObservedObject var engine: StrayEngine
    let item: Stray
    /// Memory relative to the largest row, for the bar under the figure.
    let share: Double
    @StateObject private var hover = RowHover()

    private var age: String {
        let f = DateComponentsFormatter()
        f.unitsStyle = .abbreviated
        f.maximumUnitCount = 1
        f.allowedUnits = [.day, .hour, .minute]
        return "running " + (f.string(from: item.started, to: Date()) ?? "")
    }

    private var processes: String {
        item.pids.count == 1 ? "pid \(item.id)" : "\(item.pids.count) processes"
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Toggle("", isOn: Binding(
                get: { engine.selection.contains(item.id) },
                set: { _ in engine.toggle(item) }
            ))
            .labelsHidden().toggleStyle(.checkbox)
            .accessibilityLabel("Select \(item.name)")
            .accessibilityValue(fmtBytes(item.bytes))

            Image(systemName: item.kind.symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Color.brand)
                .frame(width: 34, height: 34)
                .background(Color.brand.opacity(0.13), in: RoundedRectangle(cornerRadius: Radius.small))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1).truncationMode(.middle)
                    Tag(item.kind.title, Color.brand)
                }
                Text([item.folder.map { ($0 as NSString).abbreviatingWithTildeInPath },
                      age, processes].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
                Text(Strays.shortCommand(item.command))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
            }

            Spacer(minLength: 12)

            VStack(alignment: .trailing, spacing: 5) {
                Text(fmtBytes(item.bytes))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Capsule().fill(Color.primary.opacity(0.07))
                    .frame(width: 90, height: 4)
                    .overlay(alignment: .leading) {
                        Capsule().fill(Color.brand.gradient)
                            .frame(width: max(4, 90 * share), height: 4)
                    }
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .boostRow(hovered: hover.on)
        .padding(.horizontal, 22).padding(.vertical, 4)
        .contentShape(Rectangle())
        .onHover { hover.on = $0 }
        .onTapGesture { engine.toggle(item) }
        .contextMenu {
            Button(engine.selection.contains(item.id) ? "Untick" : "Tick") { engine.toggle(item) }
            Button("Copy Command") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(item.command, forType: .string)
            }
            if let folder = item.folder {
                Button("Show Folder in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: folder)])
                }
            }
        }
        .help(item.command)
    }
}
