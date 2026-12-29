import SwiftUI
import AppKit

struct LargeFileView: View {
    @ObservedObject var engine: LargeFileEngine

    var body: some View {
        content
            .boostBottomBar {
                if !engine.items.isEmpty {
                    BoardBar(chosen: engine.selection.isEmpty ? nil : "\(engine.selectedItems.count) chosen, \(fmtSize(engine.selectedBytes))",
                             hint: "Click what you want to move", action: engine.trashing ? "Moving…" : "Move to Trash",
                             busy: engine.trashing || engine.scanning, go: { engine.confirming = true }) {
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
            "Move \(engine.selectedItems.count) file\(engine.selectedItems.count == 1 ? "" : "s") to the Trash?",
            isPresented: $engine.confirming
        ) {
            Button("Move to Trash") { engine.moveToTrash() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(fmtSize(engine.selectedBytes)) in total. They go to the Trash, so you can "
                 + "put them back from there. Each file is checked again just before it moves.")
        }
        // No .onAppear scan. Reading Downloads, Desktop and Documents can raise
        // macOS permission prompts, so the user starts it.
    }

    // MARK: - Board

    private var items: [BoardItem] {
        engine.sortedItems.map { item in
            BoardItem(id: item.id, name: item.name,
                      detail: "\(LargeFileScan.ageText(for: item)). \((item.folder.path as NSString).abbreviatingWithTildeInPath)",
                      bytes: item.bytes, picture: .file(item.url.path), path: item.url.path)
        }
    }

    private var subtitle: String {
        var s = "The biggest files in your own folders. Only you know which ones matter."
        if engine.matches > engine.items.count { s += " Showing the \(engine.items.count) largest of \(engine.matches)." }
        if engine.capped {
            s += " \(engine.cappedFolders.isEmpty ? "These folders hold" : engine.cappedFolders.joined(separator: ", ") + " hold") too much to read in full."
        }
        return s
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Picker("At least", selection: $engine.minMB) {
                ForEach(LargeFileEngine.sizeChoices, id: \.self) { Text(LargeFileEngine.label(forMB: $0)).tag($0) }
            }
            .fixedSize().disabled(engine.trashing)
            Picker("Sort by", selection: $engine.sort) { ForEach(LargeFileSort.allCases) { Text($0.title).tag($0) } }
                .labelsHidden().fixedSize().help("Order of the list")
            RescanButton(busy: engine.scanning || engine.trashing) { DiskSpaceScan.run() }
        }
    }

    @ViewBuilder private var content: some View {
        if !engine.hasScanned && !engine.scanning {
            intro
        } else if engine.scanning && engine.items.isEmpty {
            BoardWaiting(text: "Looking for large files…")
        } else if engine.items.isEmpty {
            EmptyStateView(symbol: "doc.text.magnifyingglass", title: "No large files",
                           detail: "Nothing is \(LargeFileEngine.label(forMB: engine.minMB)) or larger.") { controls }
        } else {
            Board(title: "\(fmtSize(engine.totalBytes)) in large files", subtitle: subtitle, items: items, selection: engine.selection,
                  color: DiskSection.largeFiles.color, click: { id in engine.items.first { $0.id == id }.map(engine.toggle) }) { controls }
        }
    }

    /// What the tab shows until the user starts a scan.
    private var intro: some View {
        EmptyStateView(
            symbol: "doc.text.magnifyingglass",
            title: "Find your largest files",
            detail: "Boost looks inside Downloads, Desktop, Documents, Movies, Music and Pictures. "
                + "macOS may ask permission for some of them. Nothing leaves your Mac."
        ) {
            Text("Nothing is moved until you pick files and confirm. Moved files go to the Trash.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)

            HStack(spacing: 10) {
                Text("Files of at least")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                Picker("", selection: $engine.minMB) {
                    ForEach(LargeFileEngine.sizeChoices, id: \.self) {
                        Text(LargeFileEngine.label(forMB: $0)).tag($0)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 240)
                .accessibilityLabel("Minimum file size")
            }
            .padding(.top, 6)

            Button {
                DiskSpaceScan.run()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass")
                    Text("Scan").fontWeight(.semibold)
                }
                .frame(minWidth: 120)
                .padding(.vertical, 5)
            }
            .boostProminentButton()
            .controlSize(.large)
            .padding(.top, 4)
        }
    }
}
