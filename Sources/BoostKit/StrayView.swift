import SwiftUI
import AppKit

/// Developer processes that lost their parent and are still holding memory.
struct StrayView: View {
    @ObservedObject var engine: StrayEngine

    var body: some View {
        VStack(spacing: 0) {
            if !engine.survivors.isEmpty { survivorBar }
            content
        }
        .boostBottomBar {
            if !engine.items.isEmpty {
                BoardBar(chosen: engine.selection.isEmpty ? nil : "\(engine.selectedItems.count) chosen, \(fmtBytes(engine.selectedBytes))",
                         hint: "Click what you want to quit", action: engine.quitting ? "Quitting…" : "Quit", symbol: "xmark.circle",
                         busy: engine.quitting, go: { engine.confirming = true }) {
                    let all = engine.selection.count == engine.items.count
                    Button(all ? "Choose None" : "Choose All") { engine.setAll(!all) }.boostButton()
                }
            }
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

    /// The project it belongs to says more than "node index.js".
    private var items: [BoardItem] {
        engine.items.map { item in
            let project = item.folder.map { ($0 as NSString).lastPathComponent }
            let home = item.folder == NSHomeDirectory()
            var name: String = item.name
            if let project, !home { name = "\(item.kind.title) for \(project)" }
            let count: String = item.pids.count > 1 ? ", \(item.pids.count) processes" : ""
            return BoardItem(id: String(item.id), name: name,
                             detail: "\(item.name), running for \(Self.age(item.started))\(count)",
                             bytes: item.bytes, picture: .symbol(item.kind.symbol), path: item.folder)
        }
    }

    private static func age(_ date: Date) -> String {
        let f = DateComponentsFormatter()
        f.unitsStyle = .full
        f.maximumUnitCount = 1
        f.allowedUnits = [.day, .hour, .minute]
        return f.string(from: date, to: Date()) ?? "a while"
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
                symbol: "checkmark.seal", title: "Nothing left running",
                detail: "When you close a terminal or an app and something it started keeps going, "
                    + "it shows up here with the memory it still holds."
            ) { EmptyView() }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Board(title: "\(fmtBytes(engine.totalBytes)) still held",
                  subtitle: "What started these is closed, but they kept running. Quit the ones you do not need.",
                  items: items, selection: Set(engine.selection.map(String.init)), color: DiskSection.projects.color, amount: fmtBytes,
                  click: { id in engine.items.first { String($0.id) == id }.map(engine.toggle) }) { EmptyView() }
        }
    }
}
