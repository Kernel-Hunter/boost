import SwiftUI

struct ProjectView: View {
    @ObservedObject var engine: ProjectEngine

    var body: some View {
        content
            .boostBottomBar {
                if !engine.items.isEmpty {
                    BoardBar(chosen: engine.selection.isEmpty ? nil : "\(engine.selectedItems.count) chosen, \(fmtSize(engine.selectedBytes))",
                             hint: "Click what you want to move", action: engine.trashing ? "Moving…" : "Move to Trash",
                             busy: engine.trashing, go: { engine.confirming = true }) {
                        let all = engine.selection.count == engine.items.count
                        Button(all ? "Choose None" : "Choose All") { engine.setAll(!all) }.boostButton()
                    }
                }
            }
        .boostBackdrop()
        .overlay(alignment: .bottom) {
            if let report = engine.report {
                Toast(text: report).padding(.bottom, 56)
            }
        }
        .animation(.spring(duration: 0.3, bounce: 0), value: engine.report)
        .confirmationDialog(
            "Move \(engine.selectedItems.count) folder\(engine.selectedItems.count == 1 ? "" : "s") to the Trash?",
            isPresented: $engine.confirming
        ) {
            Button("Move to Trash") { engine.moveToTrash() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(fmtSize(engine.selectedBytes)) in total. Nothing is deleted: use Put Back in the "
                 + "Trash to undo it. Each folder is checked again just before it moves. If you "
                 + "edited files inside one by hand, those edits go with it.")
        }
        .onAppear { if engine.lastScan == nil { engine.scan() } }
    }

    // MARK: - Board

    private var items: [BoardItem] {
        engine.items.map { item in
            let days: String = item.idleDays == 1 ? "1 day" : "\(item.idleDays) days"
            let place: String = (item.projectURL.path as NSString).abbreviatingWithTildeInPath
            return BoardItem(id: item.id, name: item.projectName,
                      detail: "\(item.kind.label), untouched for \(days). \(place)",
                      bytes: item.bytes, picture: .symbol("hammer"),
                      caution: item.kind == .python ? "Only if its packages are listed" : nil, path: item.url.path)
        }
    }

    private var subtitle: String {
        var s = "Build folders in projects you have left alone. Your code stays, and the next build makes them again."
        if engine.skippedRecent > 0 { s += " \(engine.skippedRecent) left out, changed in the last day." }
        if engine.capped { s += " These folders are very large, so the list may be incomplete." }
        return s
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Picker("Untouched for", selection: $engine.cutoffDays) {
                ForEach(ProjectEngine.cutoffChoices, id: \.self) { Text("\($0) days").tag($0) }
            }
            .fixedSize()
            Menu {
                Button("Add Folder…") { engine.addFolder() }
                ForEach(engine.extraRoots, id: \.self) { path in
                    Button("Stop Looking in \((path as NSString).abbreviatingWithTildeInPath)") { engine.removeFolder(path) }
                }
            } label: { Image(systemName: "folder.badge.plus") }
                .fixedSize().help("Look in more folders").accessibilityLabel("Folders to look in")
            RescanButton(busy: engine.scanning || engine.trashing) { DiskSpaceScan.run() }
        }
    }

    @ViewBuilder private var content: some View {
        if engine.scanning && engine.items.isEmpty {
            BoardWaiting(text: "Looking for old build folders…")
        } else if engine.items.isEmpty {
            EmptyStateView(symbol: "hammer", title: engine.scannedRoots.isEmpty ? "No project folders found" : "Nothing to move",
                           detail: engine.scannedRoots.isEmpty
                               ? "Boost looks in ~/Developer, ~/Projects, ~/code and a few similar places."
                               : "Nothing here has been left alone for \(engine.cutoffDays) days.") { controls }
        } else {
            Board(title: "\(fmtSize(engine.totalBytes)) in old builds", subtitle: subtitle, items: items, selection: engine.selection,
                  color: DiskSection.projects.color, click: { id in engine.items.first { $0.id == id }.map(engine.toggle) }) { controls }
        }
    }
}
